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

void PushEvent(Session &s, Event event)
{
    std::lock_guard<std::mutex> lock(s.stateMutex);
    if (s.events.size() >= 256) {
        s.events.clear();
        s.events.push_back({"error", -1, s.state.position, MPV_ERROR_EVENT_QUEUE_FULL});
    }
    event.position = s.state.audioPts >= 0 ? s.state.audioPts : s.state.position;
    s.events.push_back(std::move(event));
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

void RefreshDisplayTiming(Session &s)
{
    const auto now = std::chrono::steady_clock::now();
    if (now < s.nextDisplayRefresh) return;
    s.nextDisplayRefresh = now + std::chrono::seconds(2);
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
    {PropertyId::BiliAudioState, "bili-audio-state", MPV_FORMAT_NODE},
    {PropertyId::TrackList, "track-list", MPV_FORMAT_NODE},
    {PropertyId::VideoWidth, "video-params/w", MPV_FORMAT_INT64},
    {PropertyId::VideoHeight, "video-params/h", MPV_FORMAT_INT64},
    {PropertyId::Pause, "pause", MPV_FORMAT_FLAG},
    {PropertyId::PausedForCache, "paused-for-cache", MPV_FORMAT_FLAG},
    {PropertyId::EofReached, "eof-reached", MPV_FORMAT_FLAG},
    {PropertyId::Speed, "speed", MPV_FORMAT_DOUBLE},
    {PropertyId::HwdecCurrent, "hwdec-current", MPV_FORMAT_STRING},
    {PropertyId::DemuxerCacheDuration, "demuxer-cache-duration", MPV_FORMAT_DOUBLE},
    {PropertyId::SourceTransfer, "video-params/gamma", MPV_FORMAT_STRING},
    {PropertyId::TargetTransfer, "video-target-params/gamma", MPV_FORMAT_STRING},
};

constexpr ObservedProperty kDiagnosticProperties[] = {
    {PropertyId::Volume, "volume", MPV_FORMAT_DOUBLE},
    {PropertyId::CacheSpeed, "cache-speed", MPV_FORMAT_INT64},
    {PropertyId::SourcePrimaries, "video-params/primaries", MPV_FORMAT_STRING},
    {PropertyId::SourceFormat, "video-params/pixelformat", MPV_FORMAT_STRING},
    {PropertyId::TargetPrimaries, "video-target-params/primaries", MPV_FORMAT_STRING},
    {PropertyId::CurrentVo, "current-vo", MPV_FORMAT_STRING},
    {PropertyId::AvSync, "avsync", MPV_FORMAT_DOUBLE},
    {PropertyId::FrameDropCount, "frame-drop-count", MPV_FORMAT_INT64},
    {PropertyId::DecoderFrameDropCount, "decoder-frame-drop-count", MPV_FORMAT_INT64},
    {PropertyId::DisplayFps, "display-fps", MPV_FORMAT_DOUBLE},
    {PropertyId::EstimatedDisplayFps, "estimated-display-fps", MPV_FORMAT_DOUBLE},
    {PropertyId::ContainerFps, "container-fps", MPV_FORMAT_DOUBLE},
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
void ValidateRequiredExternalAudio(Session &s);

void ProcessProperty(Session &s, const mpv_event_property &property, uint64_t cookie = 0)
{
    const PropertyId id = cookie != 0 ? static_cast<PropertyId>(cookie) : ResolvePropertyId(property.name);
    if (id == PropertyId::Unknown) return;
    if (id == PropertyId::TrackList) {
        ValidateRequiredExternalAudio(s);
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
    case PropertyId::SourcePrimaries: setStringOrUnknown(s.state.sourcePrimaries); return;
    case PropertyId::SourceTransfer: setStringOrUnknown(s.state.sourceTransfer); return;
    case PropertyId::SourceFormat: setStringOrUnknown(s.state.sourceFormat); return;
    case PropertyId::TargetPrimaries: setStringOrUnknown(s.state.targetPrimaries); return;
    case PropertyId::TargetTransfer: setStringOrUnknown(s.state.targetTransfer); return;
    case PropertyId::CurrentVo: setStringOrUnknown(s.state.vo); return;
    case PropertyId::AudioPts:
        if (!property.data || property.format == MPV_FORMAT_NONE) {
            s.state.audioPts = -1;
        } else if (property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.audioPts = value;
        }
        return;
    case PropertyId::DisplayFps: setRateOrUnavailable(s.state.displayFps); return;
    case PropertyId::EstimatedDisplayFps: setRateOrUnavailable(s.state.estimatedDisplayFps); return;
    case PropertyId::ContainerFps: setRateOrUnavailable(s.state.videoFps); return;
    case PropertyId::EstimatedVfFps: setRateOrUnavailable(s.state.estimatedVideoFps); return;
    case PropertyId::DisplaySyncActive:
        s.state.displaySyncActive = property.data && property.format == MPV_FORMAT_FLAG &&
            *static_cast<int *>(property.data) != 0;
        return;
    case PropertyId::VoDelayedFrameCount:
        s.state.voDelayedFrames = property.data && property.format == MPV_FORMAT_INT64 ?
            std::max<int64_t>(-1, *static_cast<int64_t *>(property.data)) : -1;
        return;
    case PropertyId::MistimedFrameCount:
        s.state.mistimedFrames = property.data && property.format == MPV_FORMAT_INT64 ?
            std::max<int64_t>(-1, *static_cast<int64_t *>(property.data)) : -1;
        return;
    case PropertyId::TimePos:
        if (property.data && property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.position = std::max(0.0, value);
        }
        return;
    case PropertyId::Duration:
        if (!property.data || property.format == MPV_FORMAT_NONE) {
            s.state.duration = 0;
        } else if (property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.duration = std::max(0.0, value);
        }
        return;
    case PropertyId::Speed:
        if (property.data && property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.speed = value;
        }
        return;
    case PropertyId::Volume:
        if (property.data && property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.volume = value / 100.0;
        }
        return;
    case PropertyId::AvSync:
        if (property.data && property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.avSync = value;
        }
        return;
    case PropertyId::DemuxerCacheDuration:
        if (property.data && property.format == MPV_FORMAT_DOUBLE) {
            const double value = *static_cast<double *>(property.data);
            if (std::isfinite(value)) s.state.cacheDuration = std::max(0.0, value);
        }
        return;
    case PropertyId::Pause:
        if (property.data && property.format == MPV_FORMAT_FLAG) s.state.paused = *static_cast<int *>(property.data) != 0;
        return;
    case PropertyId::PausedForCache:
        if (property.data && property.format == MPV_FORMAT_FLAG) s.state.buffering = *static_cast<int *>(property.data) != 0;
        return;
    case PropertyId::EofReached:
        if (property.data && property.format == MPV_FORMAT_FLAG) s.state.eof = *static_cast<int *>(property.data) != 0;
        return;
    case PropertyId::VideoWidth:
        if (property.data && property.format == MPV_FORMAT_INT64) s.state.width = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
        return;
    case PropertyId::VideoHeight:
        if (property.data && property.format == MPV_FORMAT_INT64) s.state.height = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
        return;
    case PropertyId::FrameDropCount:
        if (property.data && property.format == MPV_FORMAT_INT64) s.state.droppedFrames = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
        return;
    case PropertyId::DecoderFrameDropCount:
        if (property.data && property.format == MPV_FORMAT_INT64) s.state.decoderDroppedFrames = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
        return;
    case PropertyId::CacheSpeed:
        if (property.data && property.format == MPV_FORMAT_INT64) s.state.cacheSpeed = std::max<int64_t>(0, *static_cast<int64_t *>(property.data));
        return;
    case PropertyId::HwdecCurrent:
        if (property.data && property.format == MPV_FORMAT_STRING) {
            const char *value = *static_cast<char **>(property.data);
            s.state.hwdec = value ? value : "";
        }
        return;
    case PropertyId::Unknown:
    case PropertyId::TrackList:
    case PropertyId::BiliAudioState:
        return;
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
    if (node) s.state.audioPts = number("pts");
}

void RefreshAudioState(Session &s)
{
    mpv_node node{};
    if (mpv_get_property(s.handle, "bili-audio-state", MPV_FORMAT_NODE, &node) >= 0) {
        UpdateAudioState(s, &node);
        mpv_free_node_contents(&node);
        return;
    }
    mpv_free_node_contents(&node);
    UpdateAudioState(s, nullptr);
    // Older cores remain usable, but cannot prove an individual track's EOF.
    double pts = -1;
    if (mpv_get_property(s.handle, "audio-pts", MPV_FORMAT_DOUBLE, &pts) < 0 || !std::isfinite(pts) || pts < 0) pts = -1;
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

SelectedTracks GetSelectedTracks(mpv_handle *handle)
{
    mpv_node tracks{};
    SelectedTracks selected;
    const int result = mpv_get_property(handle, "track-list", MPV_FORMAT_NODE, &tracks);
    if (result >= 0 && tracks.format == MPV_FORMAT_NODE_ARRAY && tracks.u.list &&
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
    mpv_free_node_contents(&tracks);
    return selected;
}

void ValidateRequiredExternalAudio(Session &s)
{
    if (!s.fileLoaded || !s.requiresExternalAudio.load() || s.activeSeek >= 0 || s.closing.load()) return;
    const SelectedTracks tracks = GetSelectedTracks(s.handle);
    // A decoder/output failure can deselect audio without ending the surviving
    // video. An unavailable property or audio clock does not establish failure.
    if (!tracks.available || tracks.externalAudio) return;
    s.fileLoaded = false;
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.loaded = false;
        s.state.buffering = false;
    }
    PushEvent(s, {"audio-error", -1, 0, MPV_ERROR_LOADING_FAILED});
}

bool HasGpuVideoOutput(mpv_handle *handle)
{
    char *output = nullptr;
    const int result = mpv_get_property(handle, "current-vo", MPV_FORMAT_STRING, &output);
    const bool ready = result >= 0 && output && std::strcmp(output, "gpu") == 0;
    mpv_free(output);
    return ready;
}

// Runs on the native event thread. Switching only vid keeps the selected audio
// decoder/output and its clock alive; never reload or seek to enter background.
int ApplyAudioOnly(Session &s)
{
    if (!s.fileLoaded) return 0;
    const SelectedTracks tracks = GetSelectedTracks(s.handle);
    // A video without audio has no audio-only timeline. Keep its video selected
    // rather than disabling every track and spuriously reporting end-of-file.
    if (s.audioOnlyRequested && !tracks.audio) {
        if (s.audioOnlyActive) {
            s.audioOnlyActive = false;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.audioOnly = false;
        }
        PushEvent(s, {"audio-mode", 0.0});
        return 0;
    }
    // Pure-audio media has no video track to restore when exiting audio-only.
    if (!s.audioOnlyRequested && !tracks.hasVideo) {
        if (s.audioOnlyActive) {
            s.audioOnlyActive = false;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.audioOnly = false;
        }
        PushEvent(s, {"audio-mode", 0.0});
        return 0;
    }
    const bool enable = s.audioOnlyRequested && tracks.audio;
    if (enable == s.audioOnlyActive) return 0;
    if (enable) s.videoTrackBeforeAudioOnly = tracks.videoId;
    const std::string selection = enable ? "no" : s.videoTrackBeforeAudioOnly > 0 ?
        std::to_string(s.videoTrackBeforeAudioOnly) : "auto";
    char *value = const_cast<char *>(selection.c_str());
    const int result = mpv_set_property(s.handle, "vid", MPV_FORMAT_STRING, &value);
    if (result < 0) return result;
    const SelectedTracks selected = GetSelectedTracks(s.handle);
    if (enable ? selected.video || !selected.audio : !selected.video || !HasGpuVideoOutput(s.handle))
        return MPV_ERROR_VO_INIT_FAILED;
    s.audioOnlyActive = enable;
    {
        std::lock_guard<std::mutex> lock(s.stateMutex);
        s.state.audioOnly = enable;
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
            OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative", "preload.demuxReady");
        } else {
            const int result = mpv_hook_continue(s.handle, hook->id);
            if (result < 0) PushEvent(s, {"error", -1, 0, result});
        }
        break;
    }
    case MPV_EVENT_LOG_MESSAGE: {
        const auto *message = static_cast<mpv_event_log_message *>(event.data);
        if (!message || !message->text) break;
        const MediaFailure failure = ClassifyMediaFailure(message->text);
        if (failure.category) OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
            "mpv.streamFailure category=%{public}s status=%{public}d", failure.category, failure.status);
        char track[8]{};
        int route = 0;
        long long offset = 0;
        if (std::sscanf(message->text, "Bili DASH CDN %7s index=%d offset=%lld", track, &route, &offset) == 3 &&
            (std::strcmp(track, "video") == 0 || std::strcmp(track, "audio") == 0) && route > 0 && offset >= 0)
            OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative",
                "dash.cdnSwitch track=%{public}s route=%{public}d offset=%{public}lld", track, route, offset);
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
        s.audioOnlyActive = false;
        s.videoTrackBeforeAudioOnly = -1;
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
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.loaded = false;
                s.state.buffering = false;
            }
            PushEvent(s, {"audio-error", -1, 0, MPV_ERROR_LOADING_FAILED});
            break;
        }
        // FILE_LOADED also occurs when VO initialization failed but audio can
        // continue. The core initializes the VO before this event, unlike
        // video-out-params which requires a decoded frame. Explicit audio mode
        // and genuine pure-audio files (no video track) do not require a GPU VO.
        const bool backgroundAudio = (s.audioOnlyRequested || !tracks.hasVideo) && tracks.audio;
        if (!backgroundAudio && (!tracks.video || !HasGpuVideoOutput(s.handle))) {
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.loaded = false;
                s.state.buffering = false;
            }
            PushEvent(s, {"error", -1, 0, MPV_ERROR_VO_INIT_FAILED});
            break;
        }
        s.fileLoaded = true;
        const int audioOnlyResult = ApplyAudioOnly(s);
        if (audioOnlyResult < 0) {
            s.fileLoaded = false;
            PushEvent(s, {"error", -1, 0, audioOnlyResult});
            break;
        }
        {
            int64_t vw = 0, vh = 0;
            const bool hasVideoSize =
                mpv_get_property(s.handle, "video-params/w", MPV_FORMAT_INT64, &vw) >= 0 &&
                mpv_get_property(s.handle, "video-params/h", MPV_FORMAT_INT64, &vh) >= 0 &&
                vw > 0 && vh > 0;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            if (hasVideoSize) {
                s.state.width = vw;
                s.state.height = vh;
            }
            s.state.loaded = true;
            s.state.hasAudio = tracks.audio;
        }
        RefreshAudioState(s);
        PushEvent(s, {"file-loaded"});
        break;
    }
    case MPV_EVENT_AUDIO_RECONFIG:
        ValidateRequiredExternalAudio(s);
        break;
    case MPV_EVENT_SEEK:
        // A queued initial restart is not completion of a newly submitted seek.
        // cmd_seek replies after queuing; the playback loop emits SEEK when it
        // actually executes that seek. Require this ordered acknowledgement.
        if (s.activeSeek >= 0 && s.activeSeekAccepted) s.activeSeekStarted = true;
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.audioPts = -1;
        }
        PushEvent(s, {"seek", s.activeSeekStarted ? s.activeSeek : -1});
        break;
    case MPV_EVENT_PLAYBACK_RESTART:
        if (s.activeSeekStarted) {
            // PROPERTY_CHANGE delivery can be coalesced behind this event.
            // Read the actual landing position on the native event thread so
            // seek completion cannot expose a pre-seek cached position.
            double position = -1;
            const bool hasPosition = mpv_get_property(s.handle, "time-pos", MPV_FORMAT_DOUBLE, &position) >= 0 &&
                std::isfinite(position) && position >= 0;
            double audioPts = -1;
            if (mpv_get_property(s.handle, "audio-pts", MPV_FORMAT_DOUBLE, &audioPts) < 0 ||
                !std::isfinite(audioPts) || audioPts < 0) audioPts = -1;
            std::lock_guard<std::mutex> lock(s.stateMutex);
            if (hasPosition) {
                s.state.position = position;
            }
            s.state.audioPts = audioPts;
        }
        {
            bool needSize = false;
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                needSize = s.state.width <= 0 || s.state.height <= 0;
            }
            if (needSize) {
                int64_t vw = 0, vh = 0;
                if (mpv_get_property(s.handle, "video-params/w", MPV_FORMAT_INT64, &vw) >= 0 &&
                    mpv_get_property(s.handle, "video-params/h", MPV_FORMAT_INT64, &vh) >= 0 &&
                    vw > 0 && vh > 0) {
                    std::lock_guard<std::mutex> lock(s.stateMutex);
                    s.state.width = vw;
                    s.state.height = vh;
                }
            }
        }
        RefreshAudioState(s);
        PushEvent(s, {"playback-restart", s.activeSeekStarted ? s.activeSeek : -1});
        if (s.activeSeekStarted) {
            s.activeSeek = -1;
            s.activeSeekAccepted = false;
            s.activeSeekStarted = false;
        }
        // Track notifications during a seek are deferred, not forgotten.
        ValidateRequiredExternalAudio(s);
        break;
    case MPV_EVENT_END_FILE: {
        const auto *end = static_cast<mpv_event_end_file *>(event.data);
        if (!end) break;
        s.fileLoaded = false;
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.state.loaded = false;
            s.state.buffering = false;
            s.state.eof = end->reason == MPV_END_FILE_REASON_EOF;
        }
        if (end->reason == MPV_END_FILE_REASON_ERROR) PushEvent(s, {"error", -1, 0, end->error});
        else if (end->reason == MPV_END_FILE_REASON_EOF) PushEvent(s, {"end-file"});
        else if (end->reason == MPV_END_FILE_REASON_STOP && !s.closing.load()) {
            // Deliberate replacements are filtered by their playlist entry.
            // A remaining stop is an unrecoverable output failure.
            PushEvent(s, {"error", -1, 0, MPV_ERROR_VO_INIT_FAILED});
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
        if (event.error < 0) {
            if (value.kind == ControlKind::SetProperty) {
                OH_LOG_Print(LOG_APP, LOG_WARN, 0x0000, "bilimpv", "mpv_set_property_async failed: %{public}d",
                             event.error);
                break;
            }
            if (value.kind == ControlKind::Seek && s.activeSeek == value.request) {
                s.activeSeek = -1;
                s.activeSeekAccepted = false;
                s.activeSeekStarted = false;
            }
            PushEvent(s, {"error", value.request, 0, event.error});
        } else if (value.kind == ControlKind::Seek && s.activeSeek == value.request) {
            s.activeSeekAccepted = true;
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
        PushEvent(s, {"error", -1, 0, MPV_ERROR_EVENT_QUEUE_FULL});
        break;
    case MPV_EVENT_SHUTDOWN:
        if (!s.closing.load()) PushEvent(s, {"error", -1, 0, MPV_ERROR_UNINITIALIZED});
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
        s.audioOnlyActive = false;
        s.videoTrackBeforeAudioOnly = -1;
        s.activeSeek = -1;
        s.activeSeekAccepted = false;
        s.activeSeekStarted = false;
        s.replies.clear();
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            s.events.clear();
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
            {
                std::lock_guard<std::mutex> lock(s.stateMutex);
                s.state.buffering = false;
            }
            PushEvent(s, {"error", -1, 0, MPV_ERROR_LOADING_FAILED});
        }
        return;
    }
    if (control.kind == ControlKind::AudioOnly) {
        s.audioOnlyRequested = control.value != 0;
        const int result = ApplyAudioOnly(s);
        if (result < 0) PushEvent(s, {"error", -1, 0, result});
        return;
    }
    if (control.kind == ControlKind::VideoRotation) {
        int64_t angle = static_cast<int64_t>(control.value);
        const int result = mpv_set_property(s.handle, "video-rotate", MPV_FORMAT_INT64, &angle);
        if (result < 0) {
            PushEvent(s, {"rotation-error", control.value, 0, result});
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
    case ControlKind::Seek: {
        int seekable = 1;
        if (!s.fileLoaded ||
            (mpv_get_property(s.handle, "seekable", MPV_FORMAT_FLAG, &seekable) >= 0 && !seekable)) {
            s.replies.erase(cookie);
            PushEvent(s, {"playback-restart", control.request});
            return;
        }
        const std::string seconds = std::to_string(control.value);
        const char *args[] = {"seek", seconds.c_str(), control.precise ? "absolute+exact" : "absolute+keyframes", nullptr};
        // SEEK/PLAYBACK_RESTART, rather than command acceptance, complete a seek.
        s.activeSeek = control.request;
        s.activeSeekAccepted = false;
        s.activeSeekStarted = false;
        result = mpv_command_async(s.handle, cookie, args);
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
        RefreshDisplayTiming(s);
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
        }
        PushEvent(s, {"error", control.request, 0, result});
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
        {
            std::lock_guard<std::mutex> lock(s.stateMutex);
            active = s.state.loaded && !s.state.paused && !s.state.buffering && !s.state.eof;
        }
        if (active && !s.closing.load()) {
            RefreshDisplayTiming(s);
        }
        // The wait runs solely on this native event thread. UI calls only read
        // the cached snapshot or enqueue controls. A native event, queued
        // control or close wakes the thread; idle/paused sessions need no timer.
        // Active playback samples the audio clock even between sparse video frames.
        // mpv retains a wake sent before the wait, so a concurrent close cannot
        // be lost between this guard and the blocking call.
        if (s.closing.load()) break;
        mpv_event *event = mpv_wait_event(s.handle, active ? 0.2 : -1);
        for (size_t i = 0; event && event->event_id != MPV_EVENT_NONE && i < 512 && !s.closing.load(); ++i) {
            ProcessEvent(s, *event);
            // Do not fetch event 513 and then discard it at the loop limit.
            // The next outer drain receives it before handling new controls.
            if (i + 1 < 512 && !s.closing.load()) event = mpv_wait_event(s.handle, 0);
        }
        // TICK (and observed audio-pts) follows video presentation. A 1fps
        // music video otherwise publishes its audio clock only once a second.
        // Refresh after draining events so an older queued property cannot
        // overwrite this sample. Never query mpv from the UI/N-API thread.
        const auto now = std::chrono::steady_clock::now();
        if (active && s.activeSeek < 0 && now >= nextAudioSample && !s.closing.load()) {
            nextAudioSample = now + std::chrono::milliseconds(200);
            RefreshAudioState(s);
        }
    }
}

void SetOption(mpv_handle *handle, const char *name, const char *value)
{
    CheckMpv(mpv_set_option_string(handle, name, value));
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
    for (const auto &header : headers) {
        const size_t colon = header.find(':');
        if (colon == std::string::npos || colon == 0) throw std::runtime_error("播放请求头无效");
        if (Lower(header.substr(0, colon)) == "user-agent") {
            const size_t start = header.find_first_not_of(" \t", colon + 1);
            const std::string agent = start == std::string::npos ? "" : header.substr(start);
            char *value = const_cast<char *>(agent.c_str());
            CheckMpv(mpv_set_property(s.handle, "user-agent", MPV_FORMAT_STRING, &value));
        } else {
            fields.push_back(header);
        }
    }
    SetList(s.handle, "http-header-fields", fields);
    SetList(s.handle, "audio-files", audio.empty() ? std::vector<std::string>{} : std::vector<std::string>{audio});
    s.requiresExternalAudio.store(!audio.empty());
    const bool hasBackups = !backups.video.empty() || !backups.audio.empty();
    if (hasBackups || s.trackBackupsConfigured) {
        SetList(s.handle, "bili-dash-video", TrackUrls(video, backups.video));
        SetList(s.handle, "bili-dash-audio", TrackUrls(audio, backups.audio));
        s.trackBackupsConfigured = hasBackups;
    }
}

void ReloadSource(Session &s, const Control &control)
{
    ConfigureSource(s, control.video, control.audio, control.headers, control.backups);
    int paused = 1;
    CheckMpv(mpv_set_property(s.handle, "pause", MPV_FORMAT_FLAG, &paused));
    // Audio-only mode is reapplied after selecting the replacement's real tracks.
    char *video = const_cast<char *>("auto");
    CheckMpv(mpv_set_property(s.handle, "vid", MPV_FORMAT_STRING, &video));
    // Only pass start/hr-seek options when resuming from > 0s so live streams
    // and zero-start VODs do not trigger unnecessary initial hr-seek overhead.
    mpv_node result{};
    int status = 0;
    if (control.value > 0.1) {
        const std::string start = std::to_string(control.value);
        mpv_node values[2]{};
        values[0].format = values[1].format = MPV_FORMAT_STRING;
        values[0].u.string = const_cast<char *>(start.c_str());
        values[1].u.string = const_cast<char *>("yes");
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

} // namespace

void CloseNative(const std::shared_ptr<Session> &session)
{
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
        if (session->eventThread.joinable()) session->eventThread.join();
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

std::shared_ptr<Session> BuildSession(uint64_t surface, const std::string &caFile, bool softwareDecode,
                                      bool preload, bool diagnostics, bool emulatorCompat)
{
    auto session = std::make_shared<Session>();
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
        // The OHOS context negotiates matching EGL/NativeWindow formats:
        // 10-bit for capable HDR displays, otherwise explicit RGBA8888 SDR.
        // Keep this context for its lifetime, including hold-rate changes.
        SetOption(handle, "opengl-es", "yes");
        SetOption(handle, "egl-output-format", "auto");
        // Flutter OHOS imports the SurfaceTexture as 8-bit RGBA8888; using rgba8
        // FBO and disabling per-pixel dithering avoids 2x mobile GPU bandwidth
        // and shader overhead from default rgba16f FBOs.
        (void)emulatorCompat;
        SetOption(handle, "fbo-format", "rgba8");
        SetOption(handle, "dither-depth", "no");
        SetOption(handle, "ao", "ohaudio");
        // Rely on mpv's built-in audio-pitch-correction (active only when speed != 1x)
        // instead of keeping scaletempo2 running continuously at 1x speed.
        // ohcodec is in this fork's auto-safe whitelist. If unavailable or
        // decoding fails, libmpv's decoder fallback handles software decoding.
        SetOption(handle, "hwdec", "auto-safe");
        SetOption(handle, "video-sync", "audio");
        SetOption(handle, "autosync", "30");
        // Presentation-only drops cannot recover when decoding itself falls
        // behind at high playback rates. Let mpv request decoder drops too;
        // normal synchronized playback retains its full source cadence.
        SetOption(handle, "framedrop", "decoder+vo");
        const double displayFps = QueryDisplayFps();
        session->nextDisplayRefresh = std::chrono::steady_clock::now() + std::chrono::seconds(2);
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
        SetOption(handle, "cache", "yes");
        // With cache=yes, mpv takes max(readahead-secs, cache-secs). Its
        // effectively unbounded default otherwise fills the 64 MiB cap even
        // though readahead-secs below says 12 seconds.
        SetOption(handle, "cache-secs", "12");
        SetOption(handle, "demuxer-readahead-secs", "12");
        SetOption(handle, "demuxer-max-bytes", "64MiB");
        // Cap backward packet history from libmpv's 50 MiB default to 16 MiB
        // to cut per-session native heap on long playback while preserving ~15-30s instant back-seek.
        SetOption(handle, "demuxer-max-back-bytes", "16MiB");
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
        session->eventThread = std::thread(EventLoop, session);
        return session;
    } catch (...) {
        CloseNative(session);
        throw;
    }
}

void AdoptNative(const std::shared_ptr<Session> &session, uint64_t surface)
{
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
    }
    const uint64_t hook = session->preloadHook;
    session->preloadHook = 0;
    if (hook != 0) CheckMpv(mpv_hook_continue(session->handle, hook));
    OH_LOG_Print(LOG_APP, LOG_INFO, 0x0000, "BiliPlaybackNative", "preload.adopt held=%{public}d", hook != 0);
}

void OpenNative(const std::shared_ptr<Session> &session, const std::string &video,
                const std::string &audio, const std::vector<std::string> &headers, const std::string &proxy,
                const TrackBackups &backups, double startSeconds)
{
    std::lock_guard<std::mutex> lock(session->openMutex);
    if (session->closing.load() || session->opened) throw std::runtime_error("播放器播放源已失效");
    // Per-session option: do not read process/global proxy state or change callers that omit it.
    // Set before opening either track so the main URL and external audio use the same route.
    if (!proxy.empty()) {
        char *value = const_cast<char *>(proxy.c_str());
        CheckMpv(mpv_set_property(session->handle, "http-proxy", MPV_FORMAT_STRING, &value));
    }
    ConfigureSource(*session, video, audio, headers, backups);
    if (std::isfinite(startSeconds) && startSeconds > 0) {
        const std::string start = std::to_string(startSeconds);
        mpv_node values[2]{};
        values[0].format = values[1].format = MPV_FORMAT_STRING;
        values[0].u.string = const_cast<char *>(start.c_str());
        values[1].u.string = const_cast<char *>("yes");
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
    std::lock_guard<std::mutex> lock(session->queueMutex);
    if (session->closing.load() || !session->handle || session->controls.size() >= 128) return false;
    session->controls.push_back(control);
    // Keep wakeup under the same lock as closing/handle retirement. Otherwise
    // close could destroy the handle after enqueue but before its wake arrives.
    mpv_wakeup(session->handle);
    return true;
}

PolledState TakeSnapshot(const std::shared_ptr<Session> &session)
{
    PolledState result;
    std::lock_guard<std::mutex> lock(session->stateMutex);
    result.state = session->state;
    result.events.swap(session->events);
    return result;
}

} // namespace bilimpv
