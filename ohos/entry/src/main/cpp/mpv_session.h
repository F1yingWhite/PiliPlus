// Native libmpv session state and ownership. This layer has no N-API values
// or callbacks; its media positions are observed from the playback core.
#pragma once
#include <mpv/client.h>

#include <atomic>
#include <chrono>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>
#include <vector>

namespace bilimpv {

struct Event {
    std::string kind;
    // For "error" / "audio-error", carries observed HTTP status (403/410) when > 0, else -1.
    double request = -1;
    double position = -1;
    int errorCode = 0;
};

struct Snapshot {
    int64_t sourceVersion = 0;
    double position = 0;
    double audioPts = -1;
    // Selected audio state comes from the core as one atomic property snapshot.
    std::string audioStatus = "unknown";
    bool audioSelected = false;
    bool audioExternal = false;
    double audioDuration = -1;
    double audioStartTime = -1;
    double audioEndPts = -1;
    double audioWrittenPts = -1;
    std::string videoStatus = "unknown";
    bool videoSelected = false;
    double videoDuration = -1;
    double videoStartTime = -1;
    double videoEndPts = -1;
    double videoDisplayedPts = -1;
    bool hasAudio = false;
    bool audioOnly = false;
    double duration = 0;
    int64_t width = 0;
    int64_t height = 0;
    int64_t videoRotation = 0;
    bool paused = true;
    bool buffering = false;
    bool eof = false;
    bool loaded = false;
    // on_preloaded reached: real demuxers are open, before decoder/output creation.
    bool preloaded = false;
    double speed = 1;
    double volume = 1;
    std::string hwdec;
    std::string sourcePrimaries = "unknown";
    std::string sourceTransfer = "unknown";
    std::string sourceFormat = "unknown";
    std::string targetPrimaries = "unknown";
    std::string targetTransfer = "unknown";
    std::string vo = "unknown";
    double avSync = 0;
    double cacheDuration = 0;
    int64_t cacheSpeed = 0;
    int64_t droppedFrames = 0;
    int64_t decoderDroppedFrames = 0;
    // Observed rates are in Hz / media frames per second, not inferred output.
    double displayFps = -1;
    double estimatedDisplayFps = -1;
    double videoFps = -1;
    double estimatedVideoFps = -1;
    bool displaySyncActive = false;
    int64_t voDelayedFrames = -1;
    int64_t mistimedFrames = -1;
};

enum class ControlKind { Pause, Stop, Seek, Rate, Volume, Resize, AudioOnly, Reload, VideoRotation, SetProperty };

struct TrackBackups {
    std::vector<std::string> video;
    std::vector<std::string> audio;
};

struct OpenConfig {
    bool autoPlay = false;
    std::string cacheProfile;
    bool exactStart = false;
    std::string shaderCacheDir;
};

struct Control {
    ControlKind kind = ControlKind::Pause;
    double value = 0;
    double request = -1;
    bool precise = true;
    int64_t width = 0;
    int64_t height = 0;
    std::string video;
    std::string audio;
    std::string proxy;
    bool hasProxy = false;
    std::vector<std::string> headers;
    TrackBackups backups;
    std::string propName;
    std::string propValue;
    bool autoPlay = false;
    std::string cacheProfile;
    bool exactStart = false;
    std::string shaderCacheDir;
};

struct Reply {
    ControlKind kind;
    double request;
    double value;
};

struct Session {
    mpv_handle *handle = nullptr;
    std::atomic<bool> closing{false};
    std::once_flag closeOnce;
    std::mutex openMutex;
    std::atomic<bool> opened{false};
    bool diagnostics = true;
    std::mutex preloadMutex;
    bool preloading = false;
    bool adoptQueued = false;
    uint64_t preloadHook = 0;
    std::atomic<bool> requiresExternalAudio{false};
    std::mutex configMutex;
    bool trackBackupsConfigured = false;
    std::string shaderCacheDir;
    std::string activeCacheProfile;
    std::atomic<bool> autoPlay{false};
    std::atomic<bool> userPaused{false};
    uint32_t nativeId = 0;
    std::atomic<bool> notifyPending{false};
    std::function<void(uint32_t)> onNotify;
    // Guards control submission and wakeup against closing/handle retirement.
    std::mutex queueMutex;
    std::deque<Control> controls;
    std::mutex stateMutex;
    Snapshot state;
    std::deque<Event> events;
    int lastHttpStatus = 0;
    std::thread eventThread;
    // Owned by eventThread only. No application playback clock is maintained.
    uint64_t nextReply = 1;
    std::unordered_map<uint64_t, Reply> replies;
    double activeSeek = -1;
    bool activeSeekAccepted = false;
    bool activeSeekStarted = false;
    int pendingSeekReplies = 0;
    bool seekable = true;
    bool stopRequested = false;
    bool fileLoaded = false;
    int64_t pendingEntryId = -1;
    bool audioOnlyRequested = false;
    bool audioOnlyActive = false;
    int64_t videoTrackBeforeAudioOnly = -1;
    int64_t lastSurfaceWidth = 0;
    int64_t lastSurfaceHeight = 0;
    // Event-thread-owned. 0 = no override; -1 = failed update/reset to retry.
    double configuredDisplayFps = 0;
    std::chrono::steady_clock::time_point nextDisplayRefresh;
    std::chrono::steady_clock::time_point lastAudioPtsUpdate;
};

struct PolledState {
    Snapshot state;
    std::deque<Event> events;
};

std::shared_ptr<Session> BuildSession(
    uint64_t surface, const std::string &caFile,
    bool softwareDecode = false, bool preload = false,
    bool diagnostics = true, bool emulatorCompat = false,
    const std::string &shaderCacheDir = "",
    uint32_t nativeId = 0,
    std::function<std::function<void(uint32_t)>(const std::weak_ptr<Session> &)> makeNotify = nullptr);
void StartEventLoop(const std::shared_ptr<Session> &session);
void AdoptNative(const std::shared_ptr<Session> &session, uint64_t surface, bool autoPlay = false);
void OpenNative(const std::shared_ptr<Session> &session, const std::string &video,
                const std::string &audio, const std::vector<std::string> &headers,
                const std::string &proxy = "", const TrackBackups &backups = {}, double startSeconds = 0,
                const OpenConfig &config = {});
void CloseNative(const std::shared_ptr<Session> &session);
bool EnqueueControl(const std::shared_ptr<Session> &session, const Control &control);
PolledState TakeSnapshot(const std::shared_ptr<Session> &session);

} // namespace bilimpv
