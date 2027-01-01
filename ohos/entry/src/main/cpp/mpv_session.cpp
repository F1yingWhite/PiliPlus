// libmpv owns decoding, audio/video clocks, seeking, buffering and rendering.
// This native session dispatches controls, observes the core and closes its
// resources away from the ArkTS thread.
#include "mpv_session.h"
#include <hilog/log.h>
#include <native_window/external_window.h>
#include <window_manager/oh_display_manager.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <cstring>
#include <stdexcept>
#include <utility>

namespace bilimpv {
namespace {

void CheckMpv(int result)
{
    if (result < 0) {
        // Never include mpv/FFmpeg diagnostic strings: these can contain URLs.
        throw std::runtime_error("播放器内核操作失败 (" + std::to_string(result) + ")");
    }
}

struct MediaFailure {
    const char *category = nullptr;
    int status = 0;
};

MediaFailure ClassifyMediaFailure(const char *message)
{
    if (!message) return {};
    std::string text(message);
    for (char &c : text) if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
    // Parse status only after an explicit HTTP diagnostic marker. Never copy
    // any substring of the underlying message (signed URLs/headers can occur).
    for (const char *marker : {"http error ", "server returned ", "http status ", "http/1.1 ", "http/2 "}) {
        const size_t found = text.find(marker);
        if (found == std::string::npos) continue;
        size_t start = found + std::strlen(marker);
        while (start < text.size() && (text[start] == ' ' || text[start] == '\t')) ++start;
        if (start + 3 > text.size() || text[start] < '4' || text[start] > '5' ||
            text[start + 1] < '0' || text[start + 1] > '9' || text[start + 2] < '0' || text[start + 2] > '9') continue;
        return {"http", (text[start] - '0') * 100 + (text[start + 1] - '0') * 10 + text[start + 2] - '0'};
    }
    for (const char *marker : {"certificate verify failed", "certificate verification failed", "certificate has expired",
                               "tls handshake", "ssl handshake", "unable to get local issuer"})
        if (text.find(marker) != std::string::npos) return {"tls", 0};
    for (const char *marker : {"failed to resolve", "name or service not known", "failure in name resolution",
                               "no address associated", "getaddrinfo failed"})
        if (text.find(marker) != std::string::npos) return {"dns", 0};
    for (const char *marker : {"connection refused", "connection timed out", "connection reset",
                               "network is unreachable", "no route to host"})
        if (text.find(marker) != std::string::npos) return {"connect", 0};
    for (const char *marker : {"protocol not found", "unsupported protocol", "protocol not on whitelist"})
        if (text.find(marker) != std::string::npos) return {"unsupported-protocol", 0};
    for (const char *marker : {"invalid data found", "moov atom not found", "failed to recognize file format",
                               "not a media file", "could not find codec parameters"})
        if (text.find(marker) != std::string::npos) return {"invalid-media", 0};
    if (text.find("invalid argument") != std::string::npos) return {"invalid-input", 0};
    if (text.find("failed to open") != std::string::npos || text.find("could not open") != std::string::npos)
        return {"open-failed", 0};
    return {};
}

void NotifySession(Session &s)
{
    if (s.closing.load(std::memory_order_acquire) || !s.onNotify) return;
    if (!s.notifyPending.exchange(true, std::memory_order_acq_rel)) {
        s.onNotify(s.nativeId);
    }
}

void PushEvent(Session &s, Event event)
{
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        if (s.events.size() >= 256) {
            s.events.clear();
            s.events.push_back({"error", -1, s.state.position, MPV_ERROR_EVENT_QUEUE_FULL});
        }
        if (event.position < 0) {
            event.position = s.state.audioPts >= 0 ? s.state.audioPts : s.state.position;
        }
        s.events.push_back(std::move(event));
    }
    NotifySession(s);
}

double QueryDisplayFps()
{
    uint32_t fps = 0;
    // This value is Hz, not millihertz. Do not guess 60 Hz when unavailable.
    if (OH_NativeDisplayManager_GetDefaultDisplayRefreshRate(&fps) != DISPLAY_MANAGER_OK ||
        fps < 20 || fps > 360) return 0;
    return static_cast<double>(fps);
}

void MarkVideoSurface(uint64_t surface)
{
    OHNativeWindow *window = nullptr;
    const int32_t createResult = OH_NativeWindow_CreateNativeWindowFromSurfaceId(surface, &window);
    int32_t oldType = -1;
    int32_t currentType = -1;
    int32_t oldResult = -1;
    int32_t setResult = -1;
    int32_t readResult = -1;
    if (createResult == 0 && window) {
        oldResult = OH_NativeWindow_NativeWindowHandleOpt(window, GET_SOURCE_TYPE, &oldType);
        // Describe the real playback content. This is not a claim that the
        // system supports or has enabled AI HDR for this surface.
        setResult = OH_NativeWindow_NativeWindowHandleOpt(window, SET_SOURCE_TYPE, OH_SURFACE_SOURCE_VIDEO);
        readResult = OH_NativeWindow_NativeWindowHandleOpt(window, GET_SOURCE_TYPE, &currentType);
    }
    OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
        "surface.videoSource create=%{public}d window=%{public}d oldResult=%{public}d old=%{public}d "
        "set=%{public}d read=%{public}d current=%{public}d",
        createResult, window != nullptr, oldResult, oldType, setResult, readResult, currentType);
    if (window) OH_NativeWindow_DestroyNativeWindow(window);
}

void RefreshDisplayTiming(Session &s, bool force = false)
{
    const auto now = std::chrono::steady_clock::now();
    if (force) {
        // Keep at least a 1s guard even on forced refreshes (e.g. rapid resize drags).
        if (s.nextDisplayRefresh != std::chrono::steady_clock::time_point{} &&
            now + std::chrono::seconds(9) < s.nextDisplayRefresh) return;
    } else if (now < s.nextDisplayRefresh) {
        return;
    }
    s.nextDisplayRefresh = now + std::chrono::seconds(10);
    const double fps = QueryDisplayFps();
    if (s.diagnostics) {
        // This pinned core does not notify display-sync-active on TICK or mode
        // changes. Read the real flag even though we always request audio timing.
        int active = 0;
        const bool observed = mpv_get_property(s.handle, "display-sync-active", MPV_FORMAT_FLAG, &active) >= 0 && active != 0;
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.displaySyncActive = observed;
    }
    if (fps == s.configuredDisplayFps) return;
    double value = fps;
    // The OHOS VO has no display-rate callback. Keep its actual refresh rate
    // available without changing the audio clock, surface, or playback mode.
    if (mpv_set_property(s.handle, "display-fps-override", MPV_FORMAT_DOUBLE, &value) >= 0) {
        s.configuredDisplayFps = fps;
        return;
    }
    // Clear a stale override when an update fails. If clearing also fails,
    // retain unknown state so even a subsequent unavailable query retries.
    value = 0;
    s.configuredDisplayFps = fps > 0 &&
        mpv_set_property(s.handle, "display-fps-override", MPV_FORMAT_DOUBLE, &value) >= 0 ? 0 : -1;
}

enum class PropertyId : uint64_t {
    Unknown = 0,
    TimePos,
    Duration,
    AudioPts,
    BiliAudioState,
    TrackList,
    Seekable,
    VideoWidth,
    VideoHeight,
    Pause,
    PausedForCache,
    EofReached,
    Speed,
    SourceTransfer,
    TargetTransfer,
    Volume,
    HwdecCurrent,
    DemuxerCacheDuration,
    CacheSpeed,
    SourcePrimaries,
    SourceFormat,
    TargetPrimaries,
    CurrentVo,
    AvSync,
    FrameDropCount,
    DecoderFrameDropCount,
    DisplayFps,
    EstimatedDisplayFps,
    ContainerFps,
    EstimatedVfFps,
    DisplaySyncActive,
    VoDelayedFrameCount,
    MistimedFrameCount,
};

struct ObservedProperty {
    PropertyId id;
    const char *name;
    mpv_format format;
};

constexpr ObservedProperty kCoreProperties[] = {
    {PropertyId::TimePos, "time-pos", MPV_FORMAT_DOUBLE},
    {PropertyId::Duration, "duration", MPV_FORMAT_DOUBLE},
    {PropertyId::AudioPts, "audio-pts", MPV_FORMAT_DOUBLE},
    {PropertyId::TrackList, "track-list", MPV_FORMAT_NODE},
    {PropertyId::Seekable, "seekable", MPV_FORMAT_FLAG},
    {PropertyId::VideoWidth, "dwidth", MPV_FORMAT_INT64},
    {PropertyId::VideoHeight, "dheight", MPV_FORMAT_INT64},
    {PropertyId::Pause, "pause", MPV_FORMAT_FLAG},
    {PropertyId::PausedForCache, "paused-for-cache", MPV_FORMAT_FLAG},
    {PropertyId::EofReached, "eof-reached", MPV_FORMAT_FLAG},
    {PropertyId::Speed, "speed", MPV_FORMAT_DOUBLE},
    {PropertyId::HwdecCurrent, "hwdec-current", MPV_FORMAT_STRING},
    {PropertyId::DemuxerCacheDuration, "demuxer-cache-duration", MPV_FORMAT_DOUBLE},
    {PropertyId::ContainerFps, "container-fps", MPV_FORMAT_DOUBLE},
};

constexpr ObservedProperty kDiagnosticProperties[] = {
    {PropertyId::BiliAudioState, "bili-audio-state", MPV_FORMAT_NODE},
    {PropertyId::Volume, "volume", MPV_FORMAT_DOUBLE},
    {PropertyId::CacheSpeed, "cache-speed", MPV_FORMAT_INT64},
    {PropertyId::SourcePrimaries, "video-params/primaries", MPV_FORMAT_STRING},
    {PropertyId::SourceTransfer, "video-params/gamma", MPV_FORMAT_STRING},
    {PropertyId::SourceFormat, "video-params/pixelformat", MPV_FORMAT_STRING},
    {PropertyId::TargetPrimaries, "video-target-params/primaries", MPV_FORMAT_STRING},
    {PropertyId::TargetTransfer, "video-target-params/gamma", MPV_FORMAT_STRING},
    {PropertyId::CurrentVo, "current-vo", MPV_FORMAT_STRING},
    {PropertyId::AvSync, "avsync", MPV_FORMAT_DOUBLE},
    {PropertyId::FrameDropCount, "frame-drop-count", MPV_FORMAT_INT64},
    {PropertyId::DecoderFrameDropCount, "decoder-frame-drop-count", MPV_FORMAT_INT64},
    {PropertyId::DisplayFps, "display-fps", MPV_FORMAT_DOUBLE},
    {PropertyId::EstimatedDisplayFps, "estimated-display-fps", MPV_FORMAT_DOUBLE},
    {PropertyId::EstimatedVfFps, "estimated-vf-fps", MPV_FORMAT_DOUBLE},
    {PropertyId::DisplaySyncActive, "display-sync-active", MPV_FORMAT_FLAG},
    {PropertyId::VoDelayedFrameCount, "vo-delayed-frame-count", MPV_FORMAT_INT64},
    {PropertyId::MistimedFrameCount, "mistimed-frame-count", MPV_FORMAT_INT64},
};

PropertyId ResolvePropertyId(const char *name)
{
    if (!name) return PropertyId::Unknown;
    for (const auto &entry : kCoreProperties) {
        if (std::strcmp(name, entry.name) == 0) return entry.id;
    }
    for (const auto &entry : kDiagnosticProperties) {
        if (std::strcmp(name, entry.name) == 0) return entry.id;
    }
    return PropertyId::Unknown;
}

void UpdateAudioState(Session &s, const mpv_node *node);
void RefreshAudioState(Session &s);
void HandleTrackListChange(Session &s, const mpv_node *trackNode);
void ValidateRequiredExternalAudio(Session &s);

void ProcessProperty(Session &s, const mpv_event_property &property, uint64_t cookie = 0)
{
    const PropertyId id = cookie != 0 ? static_cast<PropertyId>(cookie) : ResolvePropertyId(property.name);
    if (id == PropertyId::Unknown) return;
    if (id == PropertyId::TrackList) {
        HandleTrackListChange(s, property.data && property.format == MPV_FORMAT_NODE ?
            static_cast<const mpv_node *>(property.data) : nullptr);
        return;
    }
    if (id == PropertyId::Seekable) {
        if (property.data && property.format == MPV_FORMAT_FLAG) {
            s.seekable = *static_cast<int *>(property.data) != 0;
        }
        return;
    }
    if (id == PropertyId::BiliAudioState) {
        UpdateAudioState(s, property.data && property.format == MPV_FORMAT_NODE ?
            static_cast<const mpv_node *>(property.data) : nullptr);
        return;
    }
    // keep-open can mark EOF without END_FILE. Capture the final audio tuple
    // before active playback sampling stops and ArkTS classifies completion.
    if (id == PropertyId::EofReached && property.data &&
        property.format == MPV_FORMAT_FLAG && *static_cast<int *>(property.data)) RefreshAudioState(s);
    bool shouldNotify = false;
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        auto setStringOrUnknown = [&](std::string &target) {
            const char *value = property.data && property.format == MPV_FORMAT_STRING ?
                *static_cast<char **>(property.data) : nullptr;
            target = value && value[0] ? value : "unknown";
        };
        auto setRateOrUnavailable = [&](double &target) {
            const double value = property.data && property.format == MPV_FORMAT_DOUBLE ?
                *static_cast<double *>(property.data) : -1;
            target = std::isfinite(value) && value > 0 ? value : -1;
        };
        switch (id) {
        case PropertyId::SourcePrimaries: setStringOrUnknown(s.state.sourcePrimaries); break;
        case PropertyId::SourceTransfer: setStringOrUnknown(s.state.sourceTransfer); break;
        case PropertyId::SourceFormat: setStringOrUnknown(s.state.sourceFormat); break;
        case PropertyId::TargetPrimaries: setStringOrUnknown(s.state.targetPrimaries); break;
        case PropertyId::TargetTransfer: setStringOrUnknown(s.state.targetTransfer); break;
        case PropertyId::CurrentVo: setStringOrUnknown(s.state.vo); break;
        case PropertyId::AudioPts:
            if (!property.data || property.format == MPV_FORMAT_NONE) {
                s.state.audioPts = -1;
            } else if (property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) {
                    s.state.audioPts = value;
                    s.lastAudioPtsUpdate = std::chrono::steady_clock::now();
                }
            }
            break;
        case PropertyId::DisplayFps: setRateOrUnavailable(s.state.displayFps); break;
        case PropertyId::EstimatedDisplayFps: setRateOrUnavailable(s.state.estimatedDisplayFps); break;
        case PropertyId::ContainerFps: setRateOrUnavailable(s.state.videoFps); break;
        case PropertyId::EstimatedVfFps: setRateOrUnavailable(s.state.estimatedVideoFps); break;
        case PropertyId::DisplaySyncActive:
            s.state.displaySyncActive = property.data && property.format == MPV_FORMAT_FLAG &&
                *static_cast<int *>(property.data) != 0;
            break;
        case PropertyId::VoDelayedFrameCount:
            s.state.voDelayedFrames = property.data && property.format == MPV_FORMAT_INT64 ?
                std::max<int64_t>(-1, *static_cast<int64_t *>(property.data)) : -1;
            break;
        case PropertyId::MistimedFrameCount:
            s.state.mistimedFrames = property.data && property.format == MPV_FORMAT_INT64 ?
                std::max<int64_t>(-1, *static_cast<int64_t *>(property.data)) : -1;
            break;
        case PropertyId::TimePos:
            if (property.data && property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) s.state.position = std::max(0.0, value);
            }
            break;
        case PropertyId::Duration: {
            const double oldDur = s.state.duration;
            double newDur = oldDur;
            if (!property.data || property.format == MPV_FORMAT_NONE) {
                newDur = 0;
            } else if (property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) newDur = std::max(0.0, value);
            }
            s.state.duration = newDur;
            if ((oldDur <= 0 && newDur > 0) || std::fabs(newDur - oldDur) > 0.1) {
                shouldNotify = true;
            }
            break;
        }
        case PropertyId::Speed:
            if (property.data && property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) {
                    const double oldSpeed = s.state.speed;
                    s.state.speed = value;
                    if (std::fabs(value - oldSpeed) > 1e-4) {
                        shouldNotify = true;
                    }
                }
            }
            break;
        case PropertyId::Volume:
            if (property.data && property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) s.state.volume = value / 100.0;
            }
            break;
        case PropertyId::AvSync:
            if (property.data && property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) s.state.avSync = value;
            }
            break;
        case PropertyId::DemuxerCacheDuration:
            if (property.data && property.format == MPV_FORMAT_DOUBLE) {
                const double value = *static_cast<double *>(property.data);
                if (std::isfinite(value)) s.state.cacheDuration = std::max(0.0, value);
            }
            break;
        case PropertyId::Pause:
            if (property.data && property.format == MPV_FORMAT_FLAG) {
                const bool next = *static_cast<int *>(property.data) != 0;
                if (next != s.state.paused) {
                    s.state.paused = next;
                    shouldNotify = true;
                }
            }
            break;
        case PropertyId::PausedForCache:
            if (property.data && property.format == MPV_FORMAT_FLAG) {
                const bool next = *static_cast<int *>(property.data) != 0;
                if (next != s.state.buffering) {
                    s.state.buffering = next;
                    shouldNotify = true;
                }
            }
            break;
        case PropertyId::EofReached:
            if (property.data && property.format == MPV_FORMAT_FLAG) {
                const bool next = *static_cast<int *>(property.data) != 0;
                if (next != s.state.eof) {
                    s.state.eof = next;
                    shouldNotify = true;
                }
            }
            break;
        case PropertyId::VideoWidth:
            if (property.data && property.format == MPV_FORMAT_INT64) {
                const int64_t next = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
                if (next != s.state.width) {
                    s.state.width = next;
                    if (next > 0) shouldNotify = true;
                }
            }
            break;
        case PropertyId::VideoHeight:
            if (property.data && property.format == MPV_FORMAT_INT64) {
                const int64_t next = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
                if (next != s.state.height) {
                    s.state.height = next;
                    if (next > 0) shouldNotify = true;
                }
            }
            break;
        case PropertyId::FrameDropCount:
            if (property.data && property.format == MPV_FORMAT_INT64) s.state.droppedFrames = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
            break;
        case PropertyId::DecoderFrameDropCount:
            if (property.data && property.format == MPV_FORMAT_INT64) s.state.decoderDroppedFrames = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
            break;
        case PropertyId::CacheSpeed:
            if (property.data && property.format == MPV_FORMAT_INT64) s.state.cacheSpeed = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
            break;
        case PropertyId::HwdecCurrent:
            if (!property.data || property.format == MPV_FORMAT_NONE) {
                if (!s.state.hwdec.empty()) {
                    s.state.hwdec.clear();
                    shouldNotify = true;
                }
            } else if (property.format == MPV_FORMAT_STRING) {
                const char *value = *static_cast<char **>(property.data);
                const std::string next = value ? value : "";
                if (next != s.state.hwdec) {
                    s.state.hwdec = next;
                    shouldNotify = true;
                }
            }
            break;
        case PropertyId::Unknown:
        case PropertyId::TrackList:
        case PropertyId::Seekable:
        case PropertyId::BiliAudioState:
            break;
        }
    }
    if (shouldNotify) {
        NotifySession(s);
    }
}

const mpv_node *MapValue(const mpv_node &node, const char *key)
{
    if (node.format != MPV_FORMAT_NODE_MAP || !node.u.list || !node.u.list->keys || !node.u.list->values) return nullptr;
    for (int i = 0; i < node.u.list->num; ++i) {
        if (node.u.list->keys[i] && std::strcmp(node.u.list->keys[i], key) == 0) return &node.u.list->values[i];
    }
    return nullptr;
}

void UpdateAudioState(Session &s, const mpv_node *node)
{
    const auto value = [node](const char *key) -> const mpv_node * {
        return node ? MapValue(*node, key) : nullptr;
    };
    const auto number = [&value](const char *key) {
        const mpv_node *item = value(key);
        return item && item->format == MPV_FORMAT_DOUBLE && std::isfinite(item->u.double_) ? item->u.double_ : -1.0;
    };
    const auto flag = [&value](const char *key) {
        const mpv_node *item = value(key);
        return item && item->format == MPV_FORMAT_FLAG && item->u.flag != 0;
    };
    const mpv_node *status = value("status");
    std::lock_guard<std::mutex> lock(s.stateMutex);
    s.state.audioStatus = status && status->format == MPV_FORMAT_STRING && status->u.string ? status->u.string : "unknown";
    s.state.audioSelected = flag("selected");
    s.state.audioExternal = flag("external");
    s.state.audioDuration = number("duration");
    s.state.audioStartTime = number("start-time");
    s.state.audioEndPts = number("end-pts");
    s.state.audioWrittenPts = number("written-pts");
    const mpv_node *videoStatus = value("video-status");
    s.state.videoStatus = videoStatus && videoStatus->format == MPV_FORMAT_STRING && videoStatus->u.string ?
        videoStatus->u.string : "unknown";
    s.state.videoSelected = flag("video-selected");
    s.state.videoDuration = number("video-duration");
    s.state.videoStartTime = number("video-start-time");
    s.state.videoEndPts = number("video-end-pts");
    s.state.videoDisplayedPts = number("video-pts");
    if (node) {
        s.state.audioPts = number("pts");
        s.lastAudioPtsUpdate = std::chrono::steady_clock::now();
    }
}

void RefreshAudioState(Session &s)
{
    if (s.diagnostics) {
        mpv_node node{};
        if (mpv_get_property(s.handle, "bili-audio-state", MPV_FORMAT_NODE, &node) >= 0) {
            UpdateAudioState(s, &node);
            mpv_free_node_contents(&node);
            return;
        }
        mpv_free_node_contents(&node);
    }
    // Fast path when diagnostics are disabled (and fallback for older cores):
    // query only audio-pts without allocating/freeing the 15-field map.
    double pts = -1;
    if (mpv_get_property(s.handle, "audio-pts", MPV_FORMAT_DOUBLE, &pts) < 0 || !std::isfinite(pts) || pts < 0) pts = -1;
    if (pts >= 0) s.lastAudioPtsUpdate = std::chrono::steady_clock::now();
    std::lock_guard<std::mutex> lock(s.stateMutex);
    s.state.audioPts = pts;
}

struct SelectedTracks {
    bool available = false;
    bool video = false;
    bool hasVideo = false;
    bool audio = false;
    bool externalAudio = false;
    int64_t videoId = -1;
};

SelectedTracks ParseSelectedTracks(const mpv_node &tracks)
{
    SelectedTracks selected;
    if (tracks.format == MPV_FORMAT_NODE_ARRAY && tracks.u.list &&
        tracks.u.list->num >= 0 && (tracks.u.list->num == 0 || tracks.u.list->values)) {
        selected.available = true;
        for (int i = 0; i < tracks.u.list->num; ++i) {
            const mpv_node &track = tracks.u.list->values[i];
            const mpv_node *type = MapValue(track, "type");
            const mpv_node *external = MapValue(track, "external");
            const mpv_node *active = MapValue(track, "selected");
            if (!type || type->format != MPV_FORMAT_STRING || !type->u.string) continue;
            const bool video = std::strcmp(type->u.string, "video") == 0;
            if (video) selected.hasVideo = true;
            if (!active || active->format != MPV_FORMAT_FLAG || !active->u.flag) continue;
            if (video) {
                selected.video = true;
                const mpv_node *id = MapValue(track, "id");
                if (id && id->format == MPV_FORMAT_INT64) selected.videoId = id->u.int64;
            }
            if (std::strcmp(type->u.string, "audio") == 0) selected.audio = true;
            if (std::strcmp(type->u.string, "audio") == 0 &&
                external && external->format == MPV_FORMAT_FLAG && external->u.flag) selected.externalAudio = true;
        }
    }
    return selected;
}

SelectedTracks GetSelectedTracks(mpv_handle *handle)
{
    mpv_node tracks{};
    SelectedTracks selected;
    const int result = mpv_get_property(handle, "track-list", MPV_FORMAT_NODE, &tracks);
    if (result >= 0) {
        selected = ParseSelectedTracks(tracks);
    }
    mpv_free_node_contents(&tracks);
    return selected;
}

void EmitFatalAudioError(Session &s)
{
    s.fileLoaded = false;
    int httpStatus = 0;
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.loaded = false;
        s.state.buffering = false;
        httpStatus = s.lastHttpStatus;
        s.lastHttpStatus = 0;
    }
    s.autoPlay.store(false);
    s.userPaused.store(true);
    int paused = 1;
    mpv_set_property_async(s.handle, 0, "pause", MPV_FORMAT_FLAG, &paused);
    PushEvent(s, {"audio-error", httpStatus > 0 ? static_cast<double>(httpStatus) : -1, -1, MPV_ERROR_LOADING_FAILED});
}

void HandleTrackListChange(Session &s, const mpv_node *trackNode)
{
    if (!s.fileLoaded || s.closing.load()) return;
    const SelectedTracks tracks = trackNode ? ParseSelectedTracks(*trackNode) : GetSelectedTracks(s.handle);
    if (tracks.available) {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.videoSelected = tracks.video;
        s.state.audioSelected = tracks.audio;
        s.state.audioExternal = tracks.externalAudio;
        s.state.hasAudio = tracks.audio;
    }
    if (!s.requiresExternalAudio.load() || s.activeSeek >= 0) return;
    if (!tracks.available || tracks.externalAudio) return;
    EmitFatalAudioError(s);
}

void ValidateRequiredExternalAudio(Session &s)
{
    if (!s.fileLoaded || !s.requiresExternalAudio.load() || s.activeSeek >= 0 || s.closing.load()) return;
    const SelectedTracks tracks = GetSelectedTracks(s.handle);
    if (tracks.available) {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.videoSelected = tracks.video;
        s.state.audioSelected = tracks.audio;
        s.state.audioExternal = tracks.externalAudio;
        s.state.hasAudio = tracks.audio;
    }
    // A decoder/output failure can deselect audio without ending the surviving
    // video. An unavailable property or audio clock does not establish failure.
    if (!tracks.available || tracks.externalAudio) return;
    EmitFatalAudioError(s);
}

bool HasGpuVideoOutput(mpv_handle *handle)
{
    char *output = nullptr;
    const int result = mpv_get_property(handle, "current-vo", MPV_FORMAT_STRING, &output);
    const bool ready = result >= 0 && output && std::strcmp(output, "gpu") == 0;
    mpv_free(output);
    return ready;
}

bool QueryVideoDimensions(mpv_handle *handle, int64_t &width, int64_t &height)
{
    int64_t w = 0, h = 0;
    if (mpv_get_property(handle, "dwidth", MPV_FORMAT_INT64, &w) >= 0 &&
        mpv_get_property(handle, "dheight", MPV_FORMAT_INT64, &h) >= 0 &&
        w > 0 && h > 0) {
        width = w;
        height = h;
        return true;
    }
    w = 0;
    h = 0;
    if (mpv_get_property(handle, "video-params/w", MPV_FORMAT_INT64, &w) >= 0 &&
        mpv_get_property(handle, "video-params/h", MPV_FORMAT_INT64, &h) >= 0 &&
        w > 0 && h > 0) {
        width = w;
        height = h;
        return true;
    }
    return false;
}

// Runs on the native event thread. Switching only vid keeps the selected audio
// decoder/output and its clock alive; never reload or seek to enter background.
int ApplyAudioOnly(Session &s)
{
    if (!s.fileLoaded) return 0;
    bool audioOnlyRequested = false;
    int64_t surfaceWidth = 0;
    int64_t surfaceHeight = 0;
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        audioOnlyRequested = s.audioOnlyRequested;
        surfaceWidth = s.lastSurfaceWidth;
        surfaceHeight = s.lastSurfaceHeight;
    }
    const SelectedTracks tracks = GetSelectedTracks(s.handle);
    // A video without audio has no audio-only timeline. Keep its video selected
    // rather than disabling every track and spuriously reporting end-of-file.
    if (audioOnlyRequested && !tracks.audio) {
        if (s.audioOnlyActive) {
            s.audioOnlyActive = false;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.audioOnly = false;
        }
        PushEvent(s, {"audio-mode", 0.0});
        return 0;
    }
    // Pure-audio media has no video track to restore when exiting audio-only.
    if (!audioOnlyRequested && !tracks.hasVideo) {
        if (s.audioOnlyActive) {
            s.audioOnlyActive = false;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.audioOnly = false;
        }
        PushEvent(s, {"audio-mode", 0.0});
        return 0;
    }
    const bool enable = audioOnlyRequested && tracks.audio;
    if (enable == s.audioOnlyActive) return 0;
    if (enable) s.videoTrackBeforeAudioOnly = tracks.videoId;
    const std::string selection = enable ? "no" : s.videoTrackBeforeAudioOnly > 0 ?
        std::to_string(s.videoTrackBeforeAudioOnly) : "auto";
    char *value = const_cast<char *>(selection.c_str());
    const int result = mpv_set_property(s.handle, "vid", MPV_FORMAT_STRING, &value);
    if (result < 0) return result;
    const SelectedTracks selected = GetSelectedTracks(s.handle);
    // When exiting audio-only (!enable), libmpv re-initializes the GPU VO
    // asynchronously; do not fail the session synchronously on HasGpuVideoOutput.
    if (enable ? (selected.video || !selected.audio) : !selected.video)
        return MPV_ERROR_VO_INIT_FAILED;
    s.audioOnlyActive = enable;
    if (!enable) {
        // Re-apply the last known EGL surface size to the newly re-initialized VO.
        if (surfaceWidth > 0 && surfaceHeight > 0) {
            const std::string size =
                std::to_string(surfaceWidth) + "x" + std::to_string(surfaceHeight);
            char *sizeVal = const_cast<char *>(size.c_str());
            mpv_set_property_async(s.handle, 0, "ohos-surface-size", MPV_FORMAT_STRING, &sizeVal);
        }
        // On DASH streams with a separate external audio demuxer (`audio-files`),
        // switching vid no -> 1 leaves the video demuxer parked at the old PTS
        // while external audio advanced. Seek video+audio to current audio PTS
        // so video resumes decoding immediately in sync.
        bool atEof = false;
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            atEof = s.state.eof;
        }
        if (s.requiresExternalAudio.load() && s.seekable && s.activeSeek < 0 && !atEof) {
            double targetPos = -1;
            if (mpv_get_property(s.handle, "audio-pts", MPV_FORMAT_DOUBLE, &targetPos) < 0 ||
                !std::isfinite(targetPos) || targetPos < 0) {
                if (mpv_get_property(s.handle, "time-pos", MPV_FORMAT_DOUBLE, &targetPos) < 0 ||
                    !std::isfinite(targetPos) || targetPos < 0) {
                    targetPos = -1;
                }
            }
            if (targetPos >= 0) {
                const std::string posStr = std::to_string(targetPos);
                const char *args[] = {"seek", posStr.c_str(), "absolute+exact", nullptr};
                mpv_command_async(s.handle, 0, args);
            }
        }
    }
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.audioOnly = enable;
        s.state.videoSelected = selected.video;
        s.state.audioSelected = selected.audio;
        s.state.hasAudio = selected.audio;
    }
    PushEvent(s, {"audio-mode", enable ? 1.0 : 0.0});
    return 0;
}

void ProcessEvent(Session &s, const mpv_event &event)
{
    // loadfile returns the new playlist entry before the old reader has stopped.
    // Retire all old media notifications until this exact replacement starts,
    // while still honoring session-scoped pause/speed/volume updates.
    if (s.pendingEntryId >= 0) {
        const auto *start = event.event_id == MPV_EVENT_START_FILE ?
            static_cast<mpv_event_start_file *>(event.data) : nullptr;
        if (start && start->playlist_entry_id == s.pendingEntryId) s.pendingEntryId = -1;
        else if (event.event_id == MPV_EVENT_PROPERTY_CHANGE && event.data) {
            const auto propId = event.reply_userdata != 0
                ? static_cast<PropertyId>(event.reply_userdata)
                : ResolvePropertyId(static_cast<mpv_event_property *>(event.data)->name);
            if (propId != PropertyId::Pause && propId != PropertyId::Speed && propId != PropertyId::Volume) {
                return;
            }
        } else if (event.event_id != MPV_EVENT_SHUTDOWN && event.event_id != MPV_EVENT_QUEUE_OVERFLOW &&
            event.event_id != MPV_EVENT_HOOK && event.event_id != MPV_EVENT_SET_PROPERTY_REPLY &&
            event.event_id != MPV_EVENT_COMMAND_REPLY) return;
    }
    switch (event.event_id) {
    case MPV_EVENT_HOOK: {
        const auto *hook = static_cast<mpv_event_hook *>(event.data);
        if (!hook) break;
        bool shouldContinue = false;
        bool preloadedReady = false;
        {
            std::lock_guard<std::mutex> lock(s.preloadMutex);
            if (s.preloading) {
                // Pinned mpv opens the main and external demuxers before this hook,
                // and creates decoders/VO/AO only after it is continued. Keep the
                // actual network/demux resources without background decoding.
                s.preloadHook = hook->id;
                {
                    std::lock_guard<std::mutex> stateLock(s.stateMutex);
                    s.state.preloaded = true;
                }
                preloadedReady = true;
                OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative", "preload.demuxReady");
            } else {
                shouldContinue = true;
            }
        }
        if (preloadedReady) {
            NotifySession(s);
        }
        if (shouldContinue) {
            const int result = mpv_hook_continue(s.handle, hook->id);
            if (result < 0) PushEvent(s, {"error", -1, -1, result});
        }
        break;
    }
    case MPV_EVENT_LOG_MESSAGE: {
        const auto *message = static_cast<mpv_event_log_message *>(event.data);
        if (!message || !message->text) break;
        const MediaFailure failure = ClassifyMediaFailure(message->text);
        if (failure.category) {
            OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
                "mpv.streamFailure category=%{public}s status=%{public}d", failure.category, failure.status);
            if (failure.status == 403 || failure.status == 410) {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.lastHttpStatus = failure.status;
            } else if (failure.status == 0) {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.lastHttpStatus = 0;
            }
        }
        char track[8]{};
        int route = 0;
        long long offset = 0;
        if (std::sscanf(message->text, "Bili DASH CDN %7s index=%d offset=%lld", track, &route, &offset) == 3 &&
            (std::strcmp(track, "video") == 0 || std::strcmp(track, "audio") == 0) && route > 0 && offset >= 0) {
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.lastHttpStatus = 0;
            }
            OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
                "dash.cdnSwitch track=%{public}s route=%{public}d offset=%{public}lld", track, route, offset);
        }
        // Preserve the known decoder acknowledgement as parsed numbers, rather
        // than ever forwarding arbitrary native log text or its embedded URLs.
        const char *rateText = std::strstr(message->text, "Decoder rate ");
        double rate = 0;
        int retention = 0, status = 0;
        if (rateText && std::sscanf(rateText, "Decoder rate %lf: retention %d status %d", &rate, &retention, &status) == 3 &&
            std::isfinite(rate)) OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
                "Decoder rate %{public}.3f: retention %{public}d status %{public}d", rate, retention, status);
        else if (rateText && std::strstr(rateText, ": frame retention unavailable") &&
                 std::sscanf(rateText, "Decoder rate %lf:", &rate) == 1 && std::isfinite(rate))
            OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
                "Decoder rate %{public}.3f: frame retention unavailable", rate);
        break;
    }
    case MPV_EVENT_PROPERTY_CHANGE:
        if (event.data) ProcessProperty(s, *static_cast<mpv_event_property *>(event.data), event.reply_userdata);
        break;
    case MPV_EVENT_START_FILE: {
        s.fileLoaded = false;
        s.seekable = true;
        s.stopRequested = false;
        s.audioOnlyActive = false;
        s.videoTrackBeforeAudioOnly = -1;
        s.lastAudioPtsUpdate = std::chrono::steady_clock::time_point{};
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.width = 0;
            s.state.height = 0;
            s.state.position = 0;
            s.state.duration = 0;
            s.state.audioPts = -1;
            s.state.audioStatus = "unknown";
            s.state.audioSelected = false;
            s.state.audioExternal = false;
            s.state.audioDuration = -1;
            s.state.audioStartTime = -1;
            s.state.audioEndPts = -1;
            s.state.audioWrittenPts = -1;
            s.state.videoStatus = "unknown";
            s.state.videoSelected = false;
            s.state.videoDuration = -1;
            s.state.videoStartTime = -1;
            s.state.videoEndPts = -1;
            s.state.videoDisplayedPts = -1;
            s.state.hasAudio = false;
            s.state.audioOnly = false;
            s.state.sourcePrimaries = "unknown";
            s.state.sourceTransfer = "unknown";
            s.state.sourceFormat = "unknown";
            s.state.targetPrimaries = "unknown";
            s.state.targetTransfer = "unknown";
            s.state.vo = "unknown";
            s.state.loaded = false;
            s.state.eof = false;
            s.state.buffering = false;
            s.state.cacheDuration = 0;
            s.state.cacheSpeed = 0;
            s.state.videoFps = -1;
            s.state.estimatedVideoFps = -1;
            s.state.estimatedDisplayFps = -1;
            s.state.displaySyncActive = false;
            s.state.voDelayedFrames = -1;
            s.state.mistimedFrames = -1;
            s.lastHttpStatus = 0;
        }
        PushEvent(s, {"start-file"});
        break;
    }
    case MPV_EVENT_FILE_LOADED: {
        // mpv can finish loading the main video after rejecting an external
        // audio URL. Preparing such a source would silently produce no sound.
        // Query on this native event thread, never on the ArkTS/UI thread, and
        // require the external audio to be selected before signalling ready.
        const SelectedTracks tracks = GetSelectedTracks(s.handle);
        if (s.requiresExternalAudio.load() && !tracks.externalAudio) {
            EmitFatalAudioError(s);
            break;
        }
        // FILE_LOADED also occurs when VO initialization failed but audio can
        // continue. The core initializes the VO before this event, unlike
        // video-out-params which requires a decoded frame. Explicit audio mode
        // and genuine pure-audio files (no video track) do not require a GPU VO.
        bool audioOnlyRequested = false;
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            audioOnlyRequested = s.audioOnlyRequested;
        }
        const bool backgroundAudio = (audioOnlyRequested || !tracks.hasVideo) && tracks.audio;
        if (!backgroundAudio && (!tracks.video || !HasGpuVideoOutput(s.handle))) {
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.loaded = false;
                s.state.buffering = false;
            }
            PushEvent(s, {"error", -1, -1, MPV_ERROR_VO_INIT_FAILED});
            break;
        }
        s.fileLoaded = true;
        const int audioOnlyResult = ApplyAudioOnly(s);
        if (audioOnlyResult < 0) {
            s.fileLoaded = false;
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.loaded = false;
                s.state.buffering = false;
            }
            PushEvent(s, {"error", -1, -1, audioOnlyResult});
            break;
        }
        {
            const SelectedTracks currentTracks = s.audioOnlyActive ? GetSelectedTracks(s.handle) : tracks;
            int64_t vw = 0, vh = 0;
            const bool hasVideoSize = QueryVideoDimensions(s.handle, vw, vh);
            int seekableFlag = 1;
            if (mpv_get_property(s.handle, "seekable", MPV_FORMAT_FLAG, &seekableFlag) >= 0) {
                s.seekable = seekableFlag != 0;
            } else {
                s.seekable = true;
            }
            std::lock_guard<std::mutex> lock(s.stateMutex);
            if (hasVideoSize) {
                s.state.width = vw;
                s.state.height = vh;
            }
            s.state.loaded = true;
            s.state.hasAudio = currentTracks.audio;
            s.state.audioSelected = currentTracks.audio;
            s.state.audioExternal = currentTracks.externalAudio;
            s.state.videoSelected = currentTracks.video;
            s.lastHttpStatus = 0;
        }
        // Immediately unpause on the native event thread when autoPlay is enabled
        // and the user has not explicitly paused (eliminates 40-60ms ArkTS round-trip).
        if (s.autoPlay.load() && !s.userPaused.load()) {
            int flagZero = 0;
            mpv_set_property_async(s.handle, 0, "pause", MPV_FORMAT_FLAG, &flagZero);
        }
        RefreshAudioState(s);
        PushEvent(s, {"file-loaded"});
        break;
    }
    case MPV_EVENT_AUDIO_RECONFIG:
        ValidateRequiredExternalAudio(s);
        break;
    case MPV_EVENT_SEEK:
        // A queued initial restart or stale pre-seek event is not completion
        // of a newly submitted seek. cmd_seek replies after queuing; the
        // playback loop emits SEEK when it actually executes that seek.
        // Require the latest seek's reply to have settled (pendingSeekReplies == 0)
        // and been accepted so a stale SEEK cannot prematurely complete a newer seek.
        if (s.activeSeek >= 0 && s.activeSeekAccepted && s.pendingSeekReplies == 0) {
            s.activeSeekStarted = true;
        }
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.audioPts = -1;
        }
        PushEvent(s, {"seek", s.activeSeekStarted ? s.activeSeek : -1});
        break;
    case MPV_EVENT_PLAYBACK_RESTART: {
        // libmpv coalesces queued seeks internally into a single SEEK +
        // PLAYBACK_RESTART pair. Wait until all in-flight seek COMMAND_REPLYs
        // have settled (pendingSeekReplies == 0) AND both acceptance and SEEK
        // execution were observed so a queued pre-seek restart cannot complete
        // an overlapped seek.
        const bool seekCompleted = s.activeSeek >= 0 && s.pendingSeekReplies == 0 &&
            s.activeSeekAccepted && s.activeSeekStarted;
        double seekPosition = -1;
        bool hasPosition = false;
        if (seekCompleted) {
            // PROPERTY_CHANGE delivery can be coalesced behind this event.
            // Read the actual landing position on the native event thread so
            // seek completion cannot expose a pre-seek cached position.
            double position = -1;
            hasPosition = mpv_get_property(s.handle, "time-pos", MPV_FORMAT_DOUBLE, &position) >= 0 &&
                std::isfinite(position) && position >= 0;
            if (hasPosition) {
                seekPosition = position;
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.position = position;
            }
        }
        {
            bool needSize = false;
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                needSize = s.state.width <= 0 || s.state.height <= 0;
            }
            if (needSize) {
                int64_t vw = 0, vh = 0;
                if (QueryVideoDimensions(s.handle, vw, vh)) {
                    std::lock_guard<std::mutex> lock(s.stateMutex);
                    s.state.width = vw;
                    s.state.height = vh;
                }
            }
        }
        RefreshAudioState(s);
        PushEvent(s, {"playback-restart", seekCompleted ? s.activeSeek : -1,
                      seekCompleted && hasPosition ? seekPosition : -1});
        if (seekCompleted) {
            s.activeSeek = -1;
            s.activeSeekAccepted = false;
            s.activeSeekStarted = false;
        }
        // Track notifications during a seek are deferred, not forgotten.
        ValidateRequiredExternalAudio(s);
        break;
    }
    case MPV_EVENT_END_FILE: {
        const auto *end = static_cast<mpv_event_end_file *>(event.data);
        if (!end) break;
        s.fileLoaded = false;
        int httpStatus = 0;
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.loaded = false;
            s.state.buffering = false;
            s.state.eof = end->reason == MPV_END_FILE_REASON_EOF;
            httpStatus = s.lastHttpStatus;
            s.lastHttpStatus = 0;
        }
        const bool wasStopRequested = s.stopRequested;
        s.stopRequested = false;
        if (end->reason == MPV_END_FILE_REASON_ERROR)
            PushEvent(s, {"error", httpStatus > 0 ? static_cast<double>(httpStatus) : -1, -1, end->error});
        else if (end->reason == MPV_END_FILE_REASON_EOF) PushEvent(s, {"end-file"});
        else if (end->reason == MPV_END_FILE_REASON_STOP && !s.closing.load() && !wasStopRequested) {
            // Deliberate replacements/stops are filtered.
            // A remaining stop is an unrecoverable output failure.
            PushEvent(s, {"error", -1, -1, MPV_ERROR_VO_INIT_FAILED});
        }
        // stop/quit caused by release have no user-facing failure/completion.
        s.activeSeek = -1;
        s.activeSeekAccepted = false;
        s.activeSeekStarted = false;
        break;
    }
    case MPV_EVENT_COMMAND_REPLY:
    case MPV_EVENT_SET_PROPERTY_REPLY: {
        auto reply = s.replies.find(event.reply_userdata);
        if (reply == s.replies.end()) break;
        const Reply value = reply->second;
        s.replies.erase(reply);
        if (value.kind == ControlKind::Seek) {
            s.pendingSeekReplies = std::max(0, s.pendingSeekReplies - 1);
        }
        if (event.error < 0) {
            if (value.kind == ControlKind::SetProperty) {
                OH_LOG_Print(LOG_APP, LOG_WARN, 0x0000, "bilimpv", "mpv_set_property_async failed: %{public}d",
                             event.error);
                break;
            }
            if (value.kind == ControlKind::Seek) {
                if (s.activeSeek == value.request) {
                    s.activeSeek = -1;
                    s.activeSeekAccepted = false;
                    s.activeSeekStarted = false;
                }
                PushEvent(s, {"seek-rejected", value.request, -1, event.error});
                break;
            }
            PushEvent(s, {"error", value.request, -1, event.error});
        } else if (value.kind == ControlKind::Seek) {
            if (s.activeSeek == value.request) {
                s.activeSeekAccepted = true;
            }
        } else if (value.kind == ControlKind::Resize) {
            PushEvent(s, {"resized", value.request});
        } else if (value.kind == ControlKind::Pause) {
            bool loaded;
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                loaded = s.state.loaded;
            }
            // Preserve acknowledgements even when mpv coalesces pause's observed
            // value for pause -> play in one poll interval.
            if (loaded) PushEvent(s, {value.value != 0 ? "paused" : "playing", value.value});
        }
        break;
    }
    case MPV_EVENT_QUEUE_OVERFLOW:
        PushEvent(s, {"error", -1, -1, MPV_ERROR_EVENT_QUEUE_FULL});
        break;
    case MPV_EVENT_SHUTDOWN:
        if (!s.closing.load()) PushEvent(s, {"error", -1, -1, MPV_ERROR_UNINITIALIZED});
        break;
    default:
        break;
    }
}

void ReloadSource(Session &s, const Control &control);

void ProcessControl(Session &s, const Control &control)
{
    if (control.kind == ControlKind::Reload) {
        s.fileLoaded = false;
        s.seekable = true;
        s.audioOnlyActive = false;
        s.videoTrackBeforeAudioOnly = -1;
        s.activeSeek = -1;
        s.activeSeekAccepted = false;
        s.activeSeekStarted = false;
        s.pendingSeekReplies = 0;
        s.stopRequested = false;
        s.lastAudioPtsUpdate = std::chrono::steady_clock::time_point{};
        s.replies.clear();
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.events.clear();
            s.lastHttpStatus = 0;
            s.state.sourceVersion = static_cast<int64_t>(control.request);
            s.state.position = control.value > 0 ? control.value : 0;
            s.state.audioPts = -1;
            s.state.duration = 0;
            s.state.cacheDuration = 0;
            s.state.cacheSpeed = 0;
            s.state.droppedFrames = 0;
            s.state.decoderDroppedFrames = 0;
            s.state.hasAudio = false;
            s.state.audioOnly = false;
            s.state.audioStatus = "unknown";
            s.state.audioSelected = false;
            s.state.audioExternal = false;
            s.state.audioDuration = -1;
            s.state.audioStartTime = -1;
            s.state.audioEndPts = -1;
            s.state.audioWrittenPts = -1;
            s.state.videoStatus = "unknown";
            s.state.videoSelected = false;
            s.state.videoDuration = -1;
            s.state.videoStartTime = -1;
            s.state.videoEndPts = -1;
            s.state.videoDisplayedPts = -1;
            s.state.width = 0;
            s.state.height = 0;
            s.state.loaded = false;
            s.state.paused = true;
            s.state.eof = false;
            s.state.buffering = true;
        }
        try { ReloadSource(s, control); }
        catch (...) {
            s.pendingEntryId = -1;
            int paused = 1;
            mpv_set_property(s.handle, "pause", MPV_FORMAT_FLAG, &paused);
            s.stopRequested = true;
            const char *args[] = {"stop", nullptr};
            mpv_command_async(s.handle, 0, args);
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.buffering = false;
            }
            PushEvent(s, {"error", -1, -1, MPV_ERROR_LOADING_FAILED});
        }
        return;
    }
    if (control.kind == ControlKind::AudioOnly) {
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.audioOnlyRequested = control.value != 0;
        }
        const int result = ApplyAudioOnly(s);
        if (result < 0) PushEvent(s, {"error", -1, -1, result});
        return;
    }
    if (control.kind == ControlKind::VideoRotation) {
        int64_t angle = static_cast<int64_t>(control.value);
        const int result = mpv_set_property(s.handle, "video-rotate", MPV_FORMAT_INT64, &angle);
        if (result < 0) {
            PushEvent(s, {"rotation-error", control.value, -1, result});
        } else {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.videoRotation = angle;
        }
        return;
    }
    const uint64_t cookie = s.nextReply++;
    s.replies.emplace(cookie, Reply{control.kind, control.request, control.value});
    int result = 0;
    switch (control.kind) {
    case ControlKind::Pause: {
        int paused = control.value != 0;
        if (!paused) RefreshDisplayTiming(s);
        result = mpv_set_property_async(s.handle, cookie, "pause", MPV_FORMAT_FLAG, &paused);
        break;
    }
    case ControlKind::Stop: {
        s.stopRequested = true;
        s.fileLoaded = false;
        s.seekable = true;
        s.audioOnlyActive = false;
        s.videoTrackBeforeAudioOnly = -1;
        s.pendingEntryId = -1;
        s.activeSeek = -1;
        s.activeSeekAccepted = false;
        s.activeSeekStarted = false;
        s.pendingSeekReplies = 0;
        s.replies.clear();
        s.replies.emplace(cookie, Reply{control.kind, control.request, control.value});
        s.lastAudioPtsUpdate = std::chrono::steady_clock::time_point{};
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.lastHttpStatus = 0;
            s.state.loaded = false;
            s.state.paused = true;
            s.state.buffering = false;
            s.state.eof = false;
            s.state.audioOnly = false;
            s.state.position = 0;
            s.state.audioPts = -1;
            s.state.duration = 0;
        }
        const char *args[] = {"stop", nullptr};
        result = mpv_command_async(s.handle, cookie, args);
        break;
    }
    case ControlKind::Seek: {
        if (!s.fileLoaded || !s.seekable) {
            s.replies.erase(cookie);
            PushEvent(s, {"seek-rejected", control.request});
            return;
        }
        const std::string seconds = std::to_string(control.value);
        // On DASH streams with a separate external audio demuxer (`audio-files`),
        // `absolute+keyframes` snaps video back to the preceding GOP keyframe
        // (often 2-5s earlier) while AAC audio seeks directly to the target PTS,
        // producing multi-second silence until video catches up. Always use
        // exact seek whenever external audio is attached so both tracks align.
        const bool exactSeek = control.precise || s.requiresExternalAudio.load();
        const char *args[] = {"seek", seconds.c_str(), exactSeek ? "absolute+exact" : "absolute+keyframes", nullptr};
        // SEEK/PLAYBACK_RESTART, rather than command acceptance, complete a seek.
        s.activeSeek = control.request;
        s.activeSeekAccepted = false;
        s.activeSeekStarted = false;
        result = mpv_command_async(s.handle, cookie, args);
        if (result >= 0) {
            ++s.pendingSeekReplies;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.eof = false;
        }
        break;
    }
    case ControlKind::Rate: {
        RefreshDisplayTiming(s);
        double rate = control.value;
        result = mpv_set_property_async(s.handle, cookie, "speed", MPV_FORMAT_DOUBLE, &rate);
        break;
    }
    case ControlKind::Volume: {
        double volume = control.value * 100.0;
        result = mpv_set_property_async(s.handle, cookie, "volume", MPV_FORMAT_DOUBLE, &volume);
        break;
    }
    case ControlKind::Resize: {
        RefreshDisplayTiming(s, true);
        if (control.width > 0 && control.height > 0) {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.lastSurfaceWidth = control.width;
            s.lastSurfaceHeight = control.height;
        }
        const std::string size = std::to_string(control.width) + "x" + std::to_string(control.height);
        char *value = const_cast<char *>(size.c_str());
        // The OHOS fork routes this option to VOCTRL_EXTERNAL_RESIZE. No media
        // reload, audio clock reset or corrective seek is required.
        result = mpv_set_property_async(s.handle, cookie, "ohos-surface-size", MPV_FORMAT_STRING, &value);
        break;
    }
    case ControlKind::SetProperty: {
        char *value = const_cast<char *>(control.propValue.c_str());
        result = mpv_set_property_async(s.handle, cookie, control.propName.c_str(), MPV_FORMAT_STRING, &value);
        break;
    }
    case ControlKind::AudioOnly: break;
    case ControlKind::Reload: break;
    case ControlKind::VideoRotation: break;
    }
    if (result < 0) {
        s.replies.erase(cookie);
        if (control.kind == ControlKind::SetProperty) {
            OH_LOG_Print(LOG_APP, LOG_WARN, 0x0000, "bilimpv", "set_property %{public}s failed: %{public}d",
                         control.propName.c_str(), result);
            return;
        }
        if (control.kind == ControlKind::Seek) {
            s.activeSeek = -1;
            s.activeSeekAccepted = false;
            s.activeSeekStarted = false;
            PushEvent(s, {"seek-rejected", control.request, -1, result});
            return;
        }
        PushEvent(s, {"error", control.request, -1, result});
    }
}

void EventLoop(const std::shared_ptr<Session> &session)
{
    Session &s = *session;
    auto nextAudioSample = std::chrono::steady_clock::time_point{};
    while (!s.closing.load()) {
        // Retire queued events before assigning a new seek's ownership.
        bool queueDrained = false;
        for (size_t i = 0; i < 512 && !s.closing.load(); ++i) {
            mpv_event *previous = mpv_wait_event(s.handle, 0);
            if (!previous || previous->event_id == MPV_EVENT_NONE) {
                queueDrained = true;
                break;
            }
            ProcessEvent(s, *previous);
        }
        // A full batch may still contain an older seek/restart. Drain the next
        // batch before assigning any queued command its new seek ownership.
        if (!queueDrained) continue;
        std::deque<Control> controls;
        {
            std::lock_guard<std::mutex> lock(s.queueMutex);
            controls.swap(s.controls);
        }
        for (const auto &control : controls) {
            if (s.closing.load()) break;
            ProcessControl(s, control);
        }
        bool active;
        bool hasAudio;
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            active = s.state.loaded && !s.state.paused && !s.state.buffering && !s.state.eof;
            hasAudio = s.state.hasAudio;
        }
        if (active && !s.closing.load()) {
            RefreshDisplayTiming(s);
        }
        // The wait runs solely on this native event thread. UI calls only read
        // the cached snapshot or enqueue controls. A native event, queued
        // control or close wakes the thread; idle/paused or video-only sessions
        // need no 2Hz audio-clock poll timer.
        // Active playback with audio samples the audio clock even between sparse
        // video frames. mpv retains a wake sent before the wait, so a concurrent
        // close cannot be lost between this guard and the blocking call.
        if (s.closing.load()) break;
        const bool needAudioPoll = active && hasAudio;
        mpv_event *event = mpv_wait_event(s.handle, needAudioPoll ? 0.5 : -1);
        for (size_t i = 0; event && event->event_id != MPV_EVENT_NONE && i < 512 && !s.closing.load(); ++i) {
            ProcessEvent(s, *event);
            // Do not fetch event 513 and then discard it at the loop limit.
            // The next outer drain receives it before handling new controls.
            if (i + 1 < 512 && !s.closing.load()) event = mpv_wait_event(s.handle, 0);
        }
        // Only fall back to synchronous audio-state refresh when audio-pts has
        // not updated via observed property notifications for >500ms (e.g. 1fps
        // video or audio-only mode), eliminating core-lock contention during
        // normal 30/60/120fps playback and silent video-only streams.
        if (needAudioPoll && s.activeSeek < 0 && !s.closing.load()) {
            const auto now = std::chrono::steady_clock::now();
            const bool audioPtsStale =
                s.lastAudioPtsUpdate == std::chrono::steady_clock::time_point{} ||
                (now - s.lastAudioPtsUpdate) > std::chrono::milliseconds(500);
            if (audioPtsStale && now >= nextAudioSample) {
                nextAudioSample = now + std::chrono::milliseconds(500);
                RefreshAudioState(s);
            }
        }
    }
}

void SetOption(mpv_handle *handle, const char *name, const char *value)
{
    CheckMpv(mpv_set_option_string(handle, name, value));
}

void SetPropertyBestEffort(mpv_handle *handle, const char *name, const char *value)
{
    const int res = mpv_set_property_string(handle, name, value);
    if (res < 0) {
        OH_LOG_Print(LOG_APP, LOG_WARN, 0x0000, "BiliPlaybackNative",
            "mpv_set_property %{public}s failed: %{public}d", name, res);
    }
}

std::string ResolveCacheProfile(const std::string &requested, const std::string &videoUrl)
{
    if (requested == "local" || requested == "live" || requested == "vod") {
        return requested;
    }
    if (videoUrl.rfind("file://", 0) == 0 ||
        videoUrl.rfind("fd://", 0) == 0 ||
        (!videoUrl.empty() && videoUrl[0] == '/')) {
        return "local";
    }
    return "vod";
}

void ApplyCacheProfile(Session &s, const std::string &profile)
{
    std::lock_guard<std::mutex> lock(s.configMutex);
    if (profile == s.activeCacheProfile) return;
    if (profile == "local") {
        SetPropertyBestEffort(s.handle, "cache", "no");
        SetPropertyBestEffort(s.handle, "cache-pause-initial", "no");
        SetPropertyBestEffort(s.handle, "demuxer-readahead-secs", "1");
        SetPropertyBestEffort(s.handle, "demuxer-max-bytes", "16MiB");
        SetPropertyBestEffort(s.handle, "demuxer-max-back-bytes", "4MiB");
        SetPropertyBestEffort(s.handle, "video-latency-hacks", "no");
        SetPropertyBestEffort(s.handle, "stream-lavf-o", "");
    } else if (profile == "live") {
        SetPropertyBestEffort(s.handle, "cache", "yes");
        SetPropertyBestEffort(s.handle, "cache-pause-initial", "no");
        SetPropertyBestEffort(s.handle, "cache-pause-wait", "0.5");
        SetPropertyBestEffort(s.handle, "cache-secs", "2");
        SetPropertyBestEffort(s.handle, "demuxer-readahead-secs", "2");
        SetPropertyBestEffort(s.handle, "demuxer-max-bytes", "16MiB");
        SetPropertyBestEffort(s.handle, "demuxer-max-back-bytes", "0");
        SetPropertyBestEffort(s.handle, "video-latency-hacks", "yes");
        SetPropertyBestEffort(s.handle, "stream-lavf-o",
            "multiple_requests=1,reconnect=1,reconnect_streamed=1,reconnect_delay_max=2");
    } else if (profile == "preload") {
        SetPropertyBestEffort(s.handle, "cache", "yes");
        SetPropertyBestEffort(s.handle, "cache-pause-initial", "yes");
        SetPropertyBestEffort(s.handle, "cache-pause-wait", "0.25");
        SetPropertyBestEffort(s.handle, "cache-secs", "3");
        SetPropertyBestEffort(s.handle, "demuxer-readahead-secs", "3");
        SetPropertyBestEffort(s.handle, "demuxer-max-bytes", "8MiB");
        SetPropertyBestEffort(s.handle, "demuxer-max-back-bytes", "0");
        SetPropertyBestEffort(s.handle, "video-latency-hacks", "no");
        SetPropertyBestEffort(s.handle, "stream-lavf-o", "multiple_requests=1");
    } else {
        SetPropertyBestEffort(s.handle, "cache", "yes");
        SetPropertyBestEffort(s.handle, "cache-pause-initial", "yes");
        SetPropertyBestEffort(s.handle, "cache-pause-wait", "0.25");
        SetPropertyBestEffort(s.handle, "cache-secs", "8");
        SetPropertyBestEffort(s.handle, "demuxer-readahead-secs", "8");
        SetPropertyBestEffort(s.handle, "demuxer-max-bytes", "48MiB");
        SetPropertyBestEffort(s.handle, "demuxer-max-back-bytes", "16MiB");
        SetPropertyBestEffort(s.handle, "video-latency-hacks", "no");
        SetPropertyBestEffort(s.handle, "stream-lavf-o", "multiple_requests=1");
    }
    s.activeCacheProfile = profile;
}

void ApplyShaderCacheDir(Session &s, const std::string &shaderCacheDir)
{
    std::lock_guard<std::mutex> lock(s.configMutex);
    if (shaderCacheDir.empty() || shaderCacheDir == s.shaderCacheDir) return;
    SetPropertyBestEffort(s.handle, "gpu-shader-cache", "yes");
    SetPropertyBestEffort(s.handle, "gpu-shader-cache-dir", shaderCacheDir.c_str());
    s.shaderCacheDir = shaderCacheDir;
}

void SetList(mpv_handle *handle, const char *name, const std::vector<std::string> &values)
{
    std::vector<mpv_node> nodes(values.size());
    for (size_t i = 0; i < values.size(); ++i) {
        nodes[i].format = MPV_FORMAT_STRING;
        nodes[i].u.string = const_cast<char *>(values[i].c_str());
    }
    mpv_node_list list{};
    list.num = static_cast<int>(nodes.size());
    list.values = nodes.data();
    mpv_node node{};
    node.format = MPV_FORMAT_NODE_ARRAY;
    node.u.list = &list;
    // Typed arrays preserve URLs/header values containing commas or colons.
    CheckMpv(mpv_set_property(handle, name, MPV_FORMAT_NODE, &node));
}

std::string Lower(std::string value)
{
    for (char &c : value) if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
    return value;
}

std::vector<std::string> TrackUrls(const std::string &primary, const std::vector<std::string> &backups)
{
    if (primary.empty() || backups.empty()) return {};
    std::vector<std::string> urls{primary};
    urls.insert(urls.end(), backups.begin(), backups.end());
    return urls;
}

void ConfigureSource(Session &s, const std::string &video, const std::string &audio,
                     const std::vector<std::string> &headers, const TrackBackups &backups)
{
    std::vector<std::string> fields;
    bool hasUserAgent = false;
    for (const auto &header : headers) {
        const size_t colon = header.find(':');
        if (colon == std::string::npos || colon == 0) throw std::runtime_error("播放请求头无效");
        if (Lower(header.substr(0, colon)) == "user-agent") {
            hasUserAgent = true;
            const size_t start = header.find_first_not_of(" \t", colon + 1);
            const std::string agent = start == std::string::npos ? "" : header.substr(start);
            char *value = const_cast<char *>(agent.c_str());
            CheckMpv(mpv_set_property(s.handle, "user-agent", MPV_FORMAT_STRING, &value));
        } else {
            fields.push_back(header);
        }
    }
    if (!hasUserAgent) {
        char *emptyAgent = const_cast<char *>("");
        CheckMpv(mpv_set_property(s.handle, "user-agent", MPV_FORMAT_STRING, &emptyAgent));
    }
    SetList(s.handle, "http-header-fields", fields);
    SetList(s.handle, "audio-files", audio.empty() ? std::vector<std::string>{} : std::vector<std::string>{audio});
    s.requiresExternalAudio.store(!audio.empty());
    const bool hasBackups = !backups.video.empty() || !backups.audio.empty();
    std::lock_guard<std::mutex> lock(s.configMutex);
    if (hasBackups || s.trackBackupsConfigured) {
        SetList(s.handle, "bili-dash-video", TrackUrls(video, backups.video));
        SetList(s.handle, "bili-dash-audio", TrackUrls(audio, backups.audio));
        s.trackBackupsConfigured = hasBackups;
    }
}

void ReloadSource(Session &s, const Control &control)
{
    int paused = 1;
    CheckMpv(mpv_set_property(s.handle, "pause", MPV_FORMAT_FLAG, &paused));
    if (control.hasProxy) {
        char *value = const_cast<char *>(control.proxy.c_str());
        CheckMpv(mpv_set_property(s.handle, "http-proxy", MPV_FORMAT_STRING, &value));
    }
    ApplyShaderCacheDir(s, control.shaderCacheDir);
    ApplyCacheProfile(s, ResolveCacheProfile(control.cacheProfile, control.video));
    ConfigureSource(s, control.video, control.audio, control.headers, control.backups);
    // Audio-only mode is reapplied after selecting the replacement's real tracks.
    char *video = const_cast<char *>("auto");
    CheckMpv(mpv_set_property(s.handle, "vid", MPV_FORMAT_STRING, &video));
    // Only pass start/hr-seek options when resuming from > 0s so live streams
    // and zero-start VODs do not trigger unnecessary initial hr-seek overhead.
    mpv_node result{};
    int status = 0;
    if (control.value > 0.1) {
        const std::string start = std::to_string(control.value);
        // External DASH audio seeks precisely while keyframe-only start snaps
        // video back 2-5s to the prior GOP, causing initial audio silence/desync.
        const bool useExactStart = control.exactStart || s.requiresExternalAudio.load();
        mpv_node values[2]{};
        values[0].format = values[1].format = MPV_FORMAT_STRING;
        values[0].u.string = const_cast<char *>(start.c_str());
        values[1].u.string = const_cast<char *>(useExactStart ? "yes" : "no");
        char *keys[] = {const_cast<char *>("start"), const_cast<char *>("hr-seek")};
        mpv_node_list options{2, values, keys};
        mpv_node args[5]{};
        for (int i = 0; i < 3; ++i) args[i].format = MPV_FORMAT_STRING;
        args[0].u.string = const_cast<char *>("loadfile");
        args[1].u.string = const_cast<char *>(control.video.c_str());
        args[2].u.string = const_cast<char *>("replace");
        args[3].format = MPV_FORMAT_INT64;
        args[3].u.int64 = -1;
        args[4].format = MPV_FORMAT_NODE_MAP;
        args[4].u.list = &options;
        mpv_node_list arguments{5, args, nullptr};
        mpv_node command{};
        command.format = MPV_FORMAT_NODE_ARRAY;
        command.u.list = &arguments;
        status = mpv_command_node(s.handle, &command, &result);
    } else {
        mpv_node args[3]{};
        for (int i = 0; i < 3; ++i) args[i].format = MPV_FORMAT_STRING;
        args[0].u.string = const_cast<char *>("loadfile");
        args[1].u.string = const_cast<char *>(control.video.c_str());
        args[2].u.string = const_cast<char *>("replace");
        mpv_node_list arguments{3, args, nullptr};
        mpv_node command{};
        command.format = MPV_FORMAT_NODE_ARRAY;
        command.u.list = &arguments;
        status = mpv_command_node(s.handle, &command, &result);
    }
    s.pendingEntryId = -1;
    if (status >= 0) {
        const mpv_node *entry = MapValue(result, "playlist_entry_id");
        if (entry && entry->format == MPV_FORMAT_INT64) s.pendingEntryId = entry->u.int64;
    }
    mpv_free_node_contents(&result);
    CheckMpv(status);
    if (s.pendingEntryId < 0) throw std::runtime_error("播放源替换未被内核接收");
    OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
        "source.reload version=%{public}.0f start=%{public}.3f", control.request, control.value);
}

bool IsConfigControl(ControlKind kind)
{
    switch (kind) {
    case ControlKind::AudioOnly:
    case ControlKind::SetProperty:
    case ControlKind::Rate:
    case ControlKind::Volume:
    case ControlKind::Resize:
    case ControlKind::VideoRotation:
        return true;
    case ControlKind::Pause:
    case ControlKind::Stop:
    case ControlKind::Seek:
    case ControlKind::Reload:
        return false;
    }
    return false;
}

// Extract and synchronously apply queued configuration controls before loadfile
// (OpenNative) or mpv_hook_continue (AdoptNative), leaving playback/lifecycle
// controls (Seek/Pause/Stop/Reload) in order for the event loop.
void DrainConfigControls(Session &s)
{
    std::deque<Control> configControls;
    {
        std::lock_guard<std::mutex> lock(s.queueMutex);
        if (s.closing.load() || !s.handle) return;
        std::deque<Control> remaining;
        bool hitBarrier = false;
        for (auto &control : s.controls) {
            if (!hitBarrier && (control.kind == ControlKind::Stop || control.kind == ControlKind::Reload)) {
                hitBarrier = true;
            }
            if (!hitBarrier && IsConfigControl(control.kind)) {
                configControls.push_back(std::move(control));
            } else {
                remaining.push_back(std::move(control));
            }
        }
        s.controls.swap(remaining);
    }
    for (const auto &control : configControls) {
        if (s.closing.load()) break;
        switch (control.kind) {
        case ControlKind::AudioOnly: {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.audioOnlyRequested = control.value != 0;
            break;
        }
        case ControlKind::SetProperty: {
            const int result = mpv_set_property_string(s.handle, control.propName.c_str(), control.propValue.c_str());
            if (result < 0) {
                OH_LOG_Print(LOG_APP, LOG_WARN, 0x0000, "bilimpv", "set_property %{public}s failed: %{public}d",
                             control.propName.c_str(), result);
            }
            break;
        }
        case ControlKind::Rate: {
            double rate = control.value;
            const int result = mpv_set_property(s.handle, "speed", MPV_FORMAT_DOUBLE, &rate);
            if (result < 0) {
                PushEvent(s, {"error", control.request, -1, result});
            } else {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.speed = rate;
            }
            break;
        }
        case ControlKind::Volume: {
            double volume = control.value * 100.0;
            const int result = mpv_set_property(s.handle, "volume", MPV_FORMAT_DOUBLE, &volume);
            if (result < 0) {
                PushEvent(s, {"error", control.request, -1, result});
            } else {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.volume = control.value;
            }
            break;
        }
        case ControlKind::Resize: {
            if (control.width > 0 && control.height > 0) {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.lastSurfaceWidth = control.width;
                s.lastSurfaceHeight = control.height;
            }
            const std::string size = std::to_string(control.width) + "x" + std::to_string(control.height);
            char *value = const_cast<char *>(size.c_str());
            const int result = mpv_set_property(s.handle, "ohos-surface-size", MPV_FORMAT_STRING, &value);
            if (result < 0) {
                PushEvent(s, {"error", control.request, -1, result});
            } else {
                PushEvent(s, {"resized", control.request});
            }
            break;
        }
        case ControlKind::VideoRotation: {
            int64_t angle = static_cast<int64_t>(control.value);
            const int result = mpv_set_property(s.handle, "video-rotate", MPV_FORMAT_INT64, &angle);
            if (result < 0) {
                PushEvent(s, {"rotation-error", control.value, -1, result});
            } else {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.videoRotation = angle;
            }
            break;
        }
        case ControlKind::Pause:
        case ControlKind::Stop:
        case ControlKind::Seek:
        case ControlKind::Reload:
            break;
        }
    }
}

} // namespace

void CloseNative(const std::shared_ptr<Session> &session)
{
    if (!session) return;
    {
        std::lock_guard<std::mutex> lock(session->queueMutex);
        session->closing.store(true);
    }
    std::call_once(session->closeOnce, [&]() {
        std::lock_guard<std::mutex> lock(session->openMutex);
        {
            std::lock_guard<std::mutex> queueLock(session->queueMutex);
            // The bridge may already have marked closing before dispatching
            // this worker. The sole close owner must still wake a blocked wait.
            if (session->handle) mpv_wakeup(session->handle);
        }
        if (session->eventThread.joinable() &&
            session->eventThread.get_id() != std::this_thread::get_id()) {
            session->eventThread.join();
        }
        mpv_handle *handle = nullptr;
        {
            std::lock_guard<std::mutex> queueLock(session->queueMutex);
            handle = session->handle;
            session->handle = nullptr;
        }
        // The close owner alone retains the retired handle. Destruction can be
        // slow; keep it outside queueMutex so a racing UI submission rejects
        // immediately instead of waiting for decoder/output teardown.
        if (handle) mpv_terminate_destroy(handle);
    });
}

std::shared_ptr<Session> BuildSession(
    uint64_t surface, const std::string &caFile, bool softwareDecode,
    bool preload, bool diagnostics, bool emulatorCompat,
    const std::string &shaderCacheDir, uint32_t nativeId,
    std::function<std::function<void(uint32_t)>(const std::weak_ptr<Session> &)> makeNotify)
{
    auto session = std::make_shared<Session>();
    session->nativeId = nativeId;
    if (makeNotify) {
        session->onNotify = makeNotify(session);
    }
    session->preloading = preload;
    session->diagnostics = diagnostics && !preload && !softwareDecode;
    session->handle = mpv_create();
    if (!session->handle) throw std::runtime_error("播放器内核初始化失败");
    try {
        auto *handle = session->handle;
        int64_t wid;
        static_assert(sizeof(wid) == sizeof(surface));
        std::memcpy(&wid, &surface, sizeof(wid));
        CheckMpv(mpv_set_option(handle, "wid", MPV_FORMAT_INT64, &wid));
        SetOption(handle, "config", "no");
        SetOption(handle, "load-scripts", "no");
        SetOption(handle, "ytdl", "no");
        SetOption(handle, "terminal", "no");
        SetOption(handle, "msg-level", "all=no");
        SetOption(handle, "input-default-bindings", "no");
        SetOption(handle, "vo", "gpu");
        SetOption(handle, "gpu-context", "ohos");
        SetOption(handle, "gpu-api", "opengl");
        // Keep lighter upscaling fixed for the session: avoid separable scaler
        // passes and rebuilding shaders on hold/release. Preserve HDR output,
        // dithering and the default downscaler; cubic B-spline is slightly softer.
        SetOption(handle, "scale", "bicubic_fast");
        SetOption(handle, "sigmoid-upscaling", "no");
        // Eliminate per-frame GPU compute stalls on 4K60 HDR10 streams.
        SetOption(handle, "hdr-compute-peak", "no");
        SetOption(handle, "tone-mapping", "bt.2446a");
        if (!shaderCacheDir.empty()) {
            if (mpv_set_option_string(handle, "gpu-shader-cache", "yes") >= 0 &&
                mpv_set_option_string(handle, "gpu-shader-cache-dir", shaderCacheDir.c_str()) >= 0) {
                session->shaderCacheDir = shaderCacheDir;
            }
        }
        // Flutter OHOS imports the SurfaceTexture as 8-bit SDR RGBA8888.
        // Clamp EGL output to rgba8 so bt.2446a tone-mapping always runs on HDR
        // streams instead of outputting raw unmapped PQ/HLG. On real devices,
        // rgb10_a2 FBO uses the same 32-bit/pixel bandwidth as rgba8 while
        // preserving full 10-bit PQ/HLG precision through tone-mapping; ordered
        // 8-bit dithering then prevents visible gradient banding on SDR output.
        SetOption(handle, "opengl-es", "yes");
        SetOption(handle, "egl-output-format", "rgba8");
        SetOption(handle, "fbo-format", emulatorCompat ? "rgba8" : "rgb10_a2");
        SetOption(handle, "dither-depth", "8");
        SetOption(handle, "dither", "ordered");
        SetOption(handle, "ao", "ohaudio");
        // Rely on mpv's built-in audio-pitch-correction (active only when speed != 1x)
        // instead of keeping scaletempo2 running continuously at 1x speed.
        // ohcodec is in this fork's auto-safe whitelist. If unavailable or
        // decoding fails, libmpv's decoder fallback handles software decoding.
        SetOption(handle, "hwdec", "auto-safe");
        SetOption(handle, "vd-lavc-threads", "4");
        SetOption(handle, "video-sync", "audio");
        SetOption(handle, "autosync", "30");
        // Presentation-only drops cannot recover when decoding itself falls
        // behind at high playback rates. Let mpv request decoder drops too;
        // normal synchronized playback retains its full source cadence.
        SetOption(handle, "framedrop", "decoder+vo");
        const double displayFps = QueryDisplayFps();
        session->nextDisplayRefresh = std::chrono::steady_clock::now() + std::chrono::seconds(10);
        if (displayFps > 0) {
            const std::string fps = std::to_string(displayFps);
            if (mpv_set_option_string(handle, "display-fps-override", fps.c_str()) >= 0)
                session->configuredDisplayFps = displayFps;
        }
        SetOption(handle, "pause", "yes");
        SetOption(handle, "idle", "yes");
        // Keep the selected source at EOF so replay is a native seek, rather
        // than a second network reload. eof-reached still marks completion.
        SetOption(handle, "keep-open", "yes");
        // Pre-roll both video and external DASH audio demuxers slightly before
        // target PTS on exact seeks so sidx/start_time offsets never leave a
        // silent audio hole after scrubbing.
        SetOption(handle, "hr-seek", "yes");
        SetOption(handle, "hr-seek-framedrop", "yes");
        SetOption(handle, "hr-seek-demuxer-offset", "0.5");
        // Wait briefly (250ms) on VOD open/seek so both video and external audio
        // HTTP Range streams have packets ready before playback resumes.
        SetOption(handle, "cache", "yes");
        SetOption(handle, "cache-pause-initial", "yes");
        SetOption(handle, "cache-pause-wait", "0.25");
        // With cache=yes, mpv takes max(readahead-secs, cache-secs). Bound VOD
        // demuxer cache to 8s / 48MiB + 16MiB back-buffer, and keep preloaders
        // compact (3s / 8MiB / 0) until AdoptNative promotes them to VOD.
        SetOption(handle, "cache-secs", preload ? "3" : "8");
        SetOption(handle, "demuxer-readahead-secs", preload ? "3" : "8");
        SetOption(handle, "demuxer-max-bytes", preload ? "8MiB" : "48MiB");
        SetOption(handle, "demuxer-max-back-bytes", preload ? "0" : "16MiB");
        SetOption(handle, "demuxer-lavf-probesize", "1048576");
        SetOption(handle, "demuxer-lavf-analyzeduration", "1.5");
        // Persistent HTTP keep-alive across seeks and demuxer probes.
        SetOption(handle, "stream-lavf-o", "multiple_requests=1");
        session->activeCacheProfile = preload ? "preload" : "vod";
        // The original IJK item defaults cap a connection attempt at 10s.
        // mpv exposes one timeout for connect/read: use that upper bound so a
        // stalled CDN can reach Session's backup recovery without waiting 20s.
        SetOption(handle, "network-timeout", "10");
        SetOption(handle, "tls-verify", "yes");
        if (!caFile.empty()) CheckMpv(mpv_set_option_string(handle, "tls-ca-file", caFile.c_str()));
        if (softwareDecode) {
            // Independent frame extraction never selects an audio track or a hardware decoder.
            SetOption(handle, "hwdec", "no");
            SetOption(handle, "aid", "no");
            SetOption(handle, "ao", "null");
        }
        if (surface != 0 && !softwareDecode) MarkVideoSurface(surface);
        CheckMpv(mpv_initialize(handle));
        if (preload) CheckMpv(mpv_hook_add(handle, 1, "on_preloaded", 50));
        CheckMpv(mpv_request_log_messages(handle, "warn"));
        for (const auto &property : kCoreProperties) {
            CheckMpv(mpv_observe_property(handle, static_cast<uint64_t>(property.id), property.name, property.format));
        }
        if (session->diagnostics) {
            for (const auto &property : kDiagnosticProperties) {
                CheckMpv(mpv_observe_property(handle, static_cast<uint64_t>(property.id), property.name, property.format));
            }
        }
        return session;
    } catch (...) {
        CloseNative(session);
        throw;
    }
}

void StartEventLoop(const std::shared_ptr<Session> &session)
{
    if (!session) return;
    std::lock_guard<std::mutex> lock(session->openMutex);
    if (session->closing.load() || !session->handle || session->eventThread.joinable()) return;
    session->eventThread = std::thread(EventLoop, session);
}

void AdoptNative(const std::shared_ptr<Session> &session, uint64_t surface, bool autoPlay)
{
    if (!session) throw std::runtime_error("预加载播放源已失效");
    struct AdoptGuard {
        Session &s;
        ~AdoptGuard()
        {
            std::lock_guard<std::mutex> lock(s.preloadMutex);
            s.adoptQueued = false;
        }
    };
    AdoptGuard guard{*session};
    std::lock_guard<std::mutex> openLock(session->openMutex);
    if (session->closing.load() || !session->opened) throw std::runtime_error("预加载播放源已失效");
    std::lock_guard<std::mutex> preloadLock(session->preloadMutex);
    if (!session->preloading) throw std::runtime_error("预加载播放源已被接管");
    int64_t wid;
    static_assert(sizeof(wid) == sizeof(surface));
    std::memcpy(&wid, &surface, sizeof(wid));
    // wid is UPDATE_VO in the pinned core. No output exists before the held
    // on_preloaded hook, so binding here retains the already-open demuxers.
    CheckMpv(mpv_set_property(session->handle, "wid", MPV_FORMAT_INT64, &wid));
    MarkVideoSurface(surface);
    session->preloading = false;
    {
        std::lock_guard<std::mutex> stateLock(session->stateMutex);
        session->state.preloaded = false;
        session->notifyPending.store(false, std::memory_order_release);
    }
    const uint64_t hook = session->preloadHook;
    session->preloadHook = 0;
    bool promoteFromPreload = false;
    {
        std::lock_guard<std::mutex> configLock(session->configMutex);
        promoteFromPreload = session->activeCacheProfile == "preload";
    }
    if (promoteFromPreload) {
        ApplyCacheProfile(*session, "vod");
    }
    DrainConfigControls(*session);
    if (hook != 0) CheckMpv(mpv_hook_continue(session->handle, hook));
    OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
        "preload.adopt held=%{public}d autoPlay=%{public}d", hook != 0, autoPlay);
}

void OpenNative(const std::shared_ptr<Session> &session, const std::string &video,
                const std::string &audio, const std::vector<std::string> &headers, const std::string &proxy,
                const TrackBackups &backups, double startSeconds, const OpenConfig &config)
{
    if (!session) throw std::runtime_error("播放器播放源已失效");
    std::lock_guard<std::mutex> lock(session->openMutex);
    if (session->closing.load() || session->opened) throw std::runtime_error("播放器播放源已失效");
    // Per-session option: do not read process/global proxy state or change callers that omit it.
    // Set before opening either track so the main URL and external audio use the same route.
    if (!proxy.empty()) {
        char *value = const_cast<char *>(proxy.c_str());
        CheckMpv(mpv_set_property(session->handle, "http-proxy", MPV_FORMAT_STRING, &value));
    }
    ApplyShaderCacheDir(*session, config.shaderCacheDir);
    const std::string resolvedProfile = ResolveCacheProfile(config.cacheProfile, video);
    ApplyCacheProfile(*session, (session->preloading && resolvedProfile == "vod") ? "preload" : resolvedProfile);
    ConfigureSource(*session, video, audio, headers, backups);
    session->notifyPending.store(false, std::memory_order_release);
    DrainConfigControls(*session);
    if (std::isfinite(startSeconds) && startSeconds > 0) {
        const std::string start = std::to_string(startSeconds);
        // External DASH audio seeks precisely while keyframe-only start snaps
        // video back 2-5s to the prior GOP, causing initial audio silence/desync.
        const bool useExactStart = config.exactStart || session->requiresExternalAudio.load();
        mpv_node values[2]{};
        values[0].format = values[1].format = MPV_FORMAT_STRING;
        values[0].u.string = const_cast<char *>(start.c_str());
        values[1].u.string = const_cast<char *>(useExactStart ? "yes" : "no");
        char *keys[] = {const_cast<char *>("start"), const_cast<char *>("hr-seek")};
        mpv_node_list options{2, values, keys};
        mpv_node args[5]{};
        for (int i = 0; i < 3; ++i) args[i].format = MPV_FORMAT_STRING;
        args[0].u.string = const_cast<char *>("loadfile");
        args[1].u.string = const_cast<char *>(video.c_str());
        args[2].u.string = const_cast<char *>("replace");
        args[3].format = MPV_FORMAT_INT64;
        args[3].u.int64 = -1;
        args[4].format = MPV_FORMAT_NODE_MAP;
        args[4].u.list = &options;
        mpv_node_list arguments{5, args, nullptr};
        mpv_node command{};
        command.format = MPV_FORMAT_NODE_ARRAY;
        command.u.list = &arguments;
        mpv_node result{};
        const int status = mpv_command_node(session->handle, &command, &result);
        mpv_free_node_contents(&result);
        CheckMpv(status);
    } else {
        const char *command[] = {"loadfile", video.c_str(), "replace", "-1", nullptr};
        CheckMpv(mpv_command(session->handle, command));
    }
    session->opened = true;
}

bool EnqueueControl(const std::shared_ptr<Session> &session, const Control &control)
{
    if (!session) return false;
    std::lock_guard<std::mutex> lock(session->queueMutex);
    if (session->closing.load() || !session->handle) return false;
    // Coalesce superseded high-frequency controls so rapid scrubbing/volume/resize
    // or property updates never overflow the control queue or stack stale commands.
    if (control.kind == ControlKind::Seek ||
        control.kind == ControlKind::Resize ||
        control.kind == ControlKind::Volume ||
        control.kind == ControlKind::Rate ||
        control.kind == ControlKind::AudioOnly ||
        control.kind == ControlKind::VideoRotation ||
        control.kind == ControlKind::SetProperty) {
        for (auto it = session->controls.rbegin(); it != session->controls.rend(); ++it) {
            if (it->kind == control.kind &&
                (control.kind != ControlKind::SetProperty || it->propName == control.propName)) {
                *it = control;
                mpv_wakeup(session->handle);
                return true;
            }
            if (it->kind == ControlKind::Reload || it->kind == ControlKind::Stop) {
                break;
            }
        }
    } else if (control.kind == ControlKind::Reload) {
        // Coalesce any earlier queued Reload and drop superseded Seek/Pause
        // controls so rapid source switching only opens the latest source.
        Control merged = control;
        auto barrier = session->controls.begin();
        for (auto it = session->controls.end(); it != session->controls.begin();) {
            --it;
            if (it->kind == ControlKind::Stop) {
                barrier = it + 1;
                break;
            }
        }
        session->controls.erase(
            std::remove_if(barrier, session->controls.end(), [&merged](const Control &queued) {
                if (queued.kind == ControlKind::Reload) {
                    if (!merged.hasProxy && queued.hasProxy) {
                        merged.hasProxy = true;
                        merged.proxy = queued.proxy;
                    }
                    return true;
                }
                return queued.kind == ControlKind::Seek || queued.kind == ControlKind::Pause;
            }),
            session->controls.end());
        if (session->controls.size() >= 132U) return false;
        session->autoPlay.store(control.autoPlay);
        session->userPaused.store(!control.autoPlay);
        session->controls.push_back(std::move(merged));
        mpv_wakeup(session->handle);
        return true;
    } else if (control.kind == ControlKind::Stop) {
        // Drop queued Reload/Seek/Pause controls since the last Stop so a
        // superseded open/seek/play cannot run right before Stop.
        auto barrier = session->controls.begin();
        for (auto it = session->controls.end(); it != session->controls.begin();) {
            --it;
            if (it->kind == ControlKind::Stop) {
                barrier = it + 1;
                break;
            }
        }
        session->controls.erase(
            std::remove_if(barrier, session->controls.end(), [](const Control &queued) {
                return queued.kind == ControlKind::Reload ||
                    queued.kind == ControlKind::Seek ||
                    queued.kind == ControlKind::Pause;
            }),
            session->controls.end());
    }
    const bool critical = control.kind == ControlKind::Stop || control.kind == ControlKind::Reload;
    if (session->controls.size() >= (critical ? 132U : 128U)) return false;
    // Reflect Pause/Stop intent synchronously under queueMutex so MPV_EVENT_FILE_LOADED
    // can never auto-unpause a session that JS already paused or stopped.
    if (control.kind == ControlKind::Pause) {
        const bool paused = control.value != 0;
        session->userPaused.store(paused);
        session->autoPlay.store(!paused);
    } else if (control.kind == ControlKind::Stop) {
        session->autoPlay.store(false);
        session->userPaused.store(true);
    }
    session->controls.push_back(control);
    // Keep wakeup under the same lock as closing/handle retirement. Otherwise
    // close could destroy the handle after enqueue but before its wake arrives.
    mpv_wakeup(session->handle);
    return true;
}

PolledState TakeSnapshot(const std::shared_ptr<Session> &session)
{
    PolledState result;
    if (!session) return result;
    std::lock_guard<std::mutex> lock(session->stateMutex);
    result.state = session->state;
    result.events.swap(session->events);
    session->notifyPending.store(false, std::memory_order_release);
    return result;
}

} // namespace bilimpv
