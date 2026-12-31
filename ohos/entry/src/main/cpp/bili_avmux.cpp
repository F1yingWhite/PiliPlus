// Local AVC/HEVC/AV1 + AAC-LC/FLAC remuxing through AVCodec Kit. No player, decoder or encoder.
// Every SDK object and file descriptor belongs to one async-work execution.
#include <napi/native_api.h>
#include <multimedia/player_framework/native_avsource.h>
#include <multimedia/player_framework/native_avdemuxer.h>
#include <multimedia/player_framework/native_avmuxer.h>
#include <multimedia/player_framework/native_avbuffer.h>
#include <multimedia/player_framework/native_avcodec_base.h>
#include <atomic>
#include <cerrno>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <deque>
#include <limits>
#include <memory>
#include <mutex>
#include <new>
#include <string>
#include <unordered_map>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
#include <unistd.h>
#include <time.h>
#ifdef BILIAVMUX_QA
#include <condition_variable>
#endif

namespace {

constexpr int32_t MAX_PACKET_BYTES = 32 * 1024 * 1024;
constexpr int32_t INITIAL_VIDEO_BUFFER_BYTES = 2 * 1024 * 1024;
constexpr int32_t INITIAL_AUDIO_BUFFER_BYTES = 256 * 1024;
constexpr __int128 AUDIO_DTS_TOLERANCE_US = 1000; // 1 ms integer rounding tolerance
constexpr size_t MAX_JOBS = 4;
constexpr uint64_t MAX_SAFE_NUMBER = 9007199254740991ULL;
const char *const ROOTS[] = {
    "/data/storage/el2/base/haps/entry/files/",
    "/data/storage/el2/base/haps/entry/cache/",
    "/data/storage/el2/base/haps/entry/temp/",
    "/data/storage/el2/base/files/",
    "/data/storage/el2/base/cache/",
    "/data/storage/el2/base/temp/",
};
#ifdef BILIAVMUX_QA
std::atomic<uint64_t> qaOwnedFds{0};
std::atomic<uint64_t> qaWorkContexts{0};
std::atomic<uint64_t> qaBlockedWorkers{0};
std::mutex qaGateMutex;
std::condition_variable qaGateCondition;
bool qaHeld = false;
#endif

struct Failure {
    const char *code = nullptr;
    const char *operation = nullptr;
    int nativeCode = 0;
    int systemCode = 0;
};
struct Result {
    Failure failure;
    Failure cleanupFailure;
    bool cancelled = false;
    uint64_t bytes = 0;
    uint64_t videoSamples = 0;
    uint64_t audioSamples = 0;
    bool Ok() const { return !failure.code && !cleanupFailure.code && !cancelled; }
};
struct MuxFailure { Failure value; };
[[noreturn]] void Fail(const char *code, const char *operation, int native = 0, int system = 0)
{
    throw MuxFailure{{code, operation, native, system}};
}
void Api(OH_AVErrCode code, const char *operation)
{
    if (code != AV_ERR_OK) Fail(code == AV_ERR_NO_MEMORY ? "MUX_MEMORY" : "MUX_MEDIA", operation, code);
}
void CleanupApi(Result &result, OH_AVErrCode code, const char *operation)
{
    if (code != AV_ERR_OK && !result.cleanupFailure.code) {
        result.cleanupFailure = {"MUX_CLEANUP", operation, code, 0};
    }
}

class Fd {
public:
    int value = -1;
    Fd() = default;
    explicit Fd(int fd) : value(fd)
    {
#ifdef BILIAVMUX_QA
        if (fd >= 0) ++qaOwnedFds;
#endif
    }
    Fd(const Fd &) = delete;
    Fd &operator=(const Fd &) = delete;
    Fd(Fd &&other) noexcept : value(other.value) { other.value = -1; }
    Fd &operator=(Fd &&other) noexcept
    {
        if (this != &other) { Close(); value = other.value; other.value = -1; }
        return *this;
    }
    void Close(Result *result = nullptr)
    {
        if (value < 0) return;
        const int fd = value;
        value = -1; // Never retry close: another thread could reuse the descriptor.
#ifdef BILIAVMUX_QA
        --qaOwnedFds;
#endif
        if (::close(fd) != 0 && result && !result->cleanupFailure.code) {
            result->cleanupFailure = {"MUX_IO", "close", 0, errno};
        }
    }
    ~Fd() { Close(); }
};

class AvFormatGuard {
public:
    OH_AVFormat *value = nullptr;
    AvFormatGuard() = default;
    explicit AvFormatGuard(OH_AVFormat *format) noexcept : value(format) {}
    AvFormatGuard(const AvFormatGuard &) = delete;
    AvFormatGuard &operator=(const AvFormatGuard &) = delete;
    AvFormatGuard(AvFormatGuard &&other) noexcept : value(other.value) { other.value = nullptr; }
    AvFormatGuard &operator=(AvFormatGuard &&other) noexcept
    {
        if (this != &other) { Reset(); value = other.value; other.value = nullptr; }
        return *this;
    }
    void Reset() noexcept
    {
        if (value) { OH_AVFormat_Destroy(value); value = nullptr; }
    }
    explicit operator bool() const noexcept { return value != nullptr; }
    ~AvFormatGuard() { Reset(); }
};

bool OwnedPath(const std::string &path)
{
    if (path.empty() || path.size() > 4096 || path.find('\0') != std::string::npos ||
        path.find('\\') != std::string::npos) return false;
    size_t prefix = 0;
    for (const char *root : ROOTS) {
        if (path.compare(0, std::strlen(root), root) == 0) prefix = std::strlen(root);
    }
    if (!prefix || prefix == path.size()) return false;
    size_t begin = prefix;
    while (begin < path.size()) {
        const size_t end = path.find('/', begin);
        const size_t length = (end == std::string::npos ? path.size() : end) - begin;
        if (!length || (length == 1 && path[begin] == '.') ||
            (length == 2 && path.compare(begin, length, "..") == 0)) return false;
        if (end == std::string::npos) return true;
        begin = end + 1;
    }
    return false;
}

struct ParentPath { Fd directory; std::string leaf; };
ParentPath OpenParent(const std::string &path)
{
    if (!OwnedPath(path)) Fail("MUX_PATH", "owned sandbox path");
    const char *root = nullptr;
    for (const char *candidate : ROOTS) {
        if (path.compare(0, std::strlen(candidate), candidate) == 0) root = candidate;
    }
    Fd directory(::open(root, O_RDONLY | O_DIRECTORY | O_CLOEXEC));
    if (directory.value < 0) Fail("MUX_IO", "open sandbox directory", 0, errno);
    size_t begin = std::strlen(root);
    while (true) {
        const size_t end = path.find('/', begin);
        if (end == std::string::npos) return {std::move(directory), path.substr(begin)};
        const std::string component = path.substr(begin, end - begin);
        Fd next(::openat(directory.value, component.c_str(), O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC));
        if (next.value < 0) Fail("MUX_PATH", "open owned parent directory", 0, errno);
        directory = std::move(next);
        begin = end + 1;
    }
}

struct File {
    ParentPath parent;
    Fd fd;
    struct stat original{};
    void Close(Result &result) { fd.Close(&result); parent.directory.Close(&result); }
};
File OpenInput(const std::string &path)
{
    File file;
    file.parent = OpenParent(path);
    file.fd = Fd(::openat(file.parent.directory.value, file.parent.leaf.c_str(), O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC));
    if (file.fd.value < 0) Fail("MUX_IO", "open input", 0, errno);
    if (::fstat(file.fd.value, &file.original) != 0) Fail("MUX_IO", "fstat input", 0, errno);
    if (!S_ISREG(file.original.st_mode) || file.original.st_size <= 0) Fail("MUX_INPUT", "regular nonempty input");
    return file;
}
void UnchangedInput(const File &file)
{
    struct stat now{};
    if (::fstat(file.fd.value, &now) != 0) Fail("MUX_IO", "fstat input after read", 0, errno);
    if (!S_ISREG(now.st_mode) || now.st_size != file.original.st_size ||
        now.st_dev != file.original.st_dev || now.st_ino != file.original.st_ino) {
        Fail("MUX_INPUT", "input changed while reading");
    }
}

struct Identity { bool created = false; dev_t device{}; ino_t inode{}; };
struct Runtime;
struct Job {
    std::shared_ptr<Runtime> runtime;
    std::string id;
    std::string videoPath, audioPath, outputPath;
    bool validateOnly = false;
    std::atomic<bool> cancel{false};
    // A cancellation decision, not a teardown barrier. Complete owns the real
    // async-work/context release after all execute and failure-file cleanup.
    bool cancelSealed = false;
    napi_async_work work = nullptr;
    napi_deferred deferred = nullptr;
    Result result;
    Identity outputIdentity;
};
struct Runtime {
    std::mutex mutex;
    bool closing = false;
    napi_async_cleanup_hook_handle cleanupHandle = nullptr;
    std::unordered_map<std::string, std::shared_ptr<Job>> jobs;
};
std::mutex runtimesMutex;
std::unordered_map<napi_env, std::shared_ptr<Runtime>> runtimes;
std::atomic<uint64_t> nextId{1};
void CheckCancel(const Job &job)
{
    if (job.cancel.load(std::memory_order_acquire)) Fail("MUX_CANCELLED", "cancelled");
}

uint64_t BigEndian(const uint8_t *data, size_t size)
{
    uint64_t value = 0;
    for (size_t i = 0; i < size; ++i) value = (value << 8) | data[i];
    return value;
}
void ReadAt(int fd, uint8_t *data, size_t size, uint64_t offset)
{
    size_t read = 0;
    while (read < size) {
        const ssize_t n = ::pread(fd, data + read, size - read, static_cast<off_t>(offset + read));
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) Fail("MUX_INPUT", "incomplete MP4 box", 0, n < 0 ? errno : 0);
        read += static_cast<size_t>(n);
    }
}
// Bounded headers only; compressed data is read by the SDK demuxer. This catches
// incomplete downloads before a parser can mistake a truncated mdat for EOS.
void CheckMp4(const File &file, const Job &job)
{
    const uint64_t bytes = static_cast<uint64_t>(file.original.st_size);
    uint64_t offset = 0;
    size_t boxes = 0;
    bool ftyp = false, moov = false, mdat = false;
    while (offset < bytes) {
        CheckCancel(job);
        if (bytes - offset < 8 || ++boxes > 1000000) Fail("MUX_INPUT", "invalid MP4 box boundary");
        uint8_t header[16]{};
        ReadAt(file.fd.value, header, 8, offset);
        uint64_t size = BigEndian(header, 4);
        uint64_t headerSize = 8;
        if (size == 1) {
            if (bytes - offset < 16) Fail("MUX_INPUT", "incomplete extended MP4 box");
            ReadAt(file.fd.value, header + 8, 8, offset + 8);
            size = BigEndian(header + 8, 8); headerSize = 16;
        } else if (!size) size = bytes - offset;
        if (size < headerSize || size > bytes - offset) Fail("MUX_INPUT", "truncated MP4 box");
        ftyp = ftyp || std::memcmp(header + 4, "ftyp", 4) == 0;
        moov = moov || std::memcmp(header + 4, "moov", 4) == 0;
        mdat = mdat || std::memcmp(header + 4, "mdat", 4) == 0;
        offset += size;
    }
    if (!ftyp || !moov || !mdat) Fail("MUX_INPUT", "MP4 init or media data missing");
}

class Bits {
    const uint8_t *data;
    size_t bitSize;
public:
    size_t position = 0;
    Bits(const uint8_t *bytes, size_t size) : data(bytes), bitSize(size * 8) {}
    bool Read(size_t count, uint32_t &value)
    {
        if (count > 32 || count > bitSize - position) return false;
        value = 0;
        for (size_t i = 0; i < count; ++i, ++position) value = (value << 1) | ((data[position / 8] >> (7 - position % 8)) & 1);
        return true;
    }
    size_t Remaining() const { return bitSize - position; }
};
void AacLcConfig(const uint8_t *data, size_t size, int32_t sampleRate, int32_t channels)
{
    if (!data || size < 2 || size > 4096) Fail("MUX_CODEC", "AAC AudioSpecificConfig missing");
    Bits bits(data, size);
    uint32_t object = 0, frequency = 0, channel = 0, value = 0;
    if (!bits.Read(5, object) || object != 2 || !bits.Read(4, frequency)) Fail("MUX_CODEC", "AAC-LC required");
    constexpr int32_t rates[] = {96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350};
    int32_t configuredRate = 0;
    if (frequency == 15) { if (!bits.Read(24, value)) Fail("MUX_CODEC", "incomplete AAC sample rate"); configuredRate = static_cast<int32_t>(value); }
    else if (frequency < sizeof(rates) / sizeof(rates[0])) configuredRate = rates[frequency];
    else Fail("MUX_CODEC", "unsupported AAC sample rate");
    if (!bits.Read(4, channel) || channel == 0 || channel > 7) Fail("MUX_CODEC", "unsupported AAC channel config");
    const int32_t configuredChannels = channel == 7 ? 8 : static_cast<int32_t>(channel);
    if (configuredRate != sampleRate || configuredChannels != channels) Fail("MUX_CODEC", "AAC config and track metadata disagree");
    // The first supported profile is ordinary 1024-sample AAC-LC. Unsupported
    // PCE/core-dependent/960-sample variants are rejected rather than relabeled.
    for (size_t i = 0; i < 3; ++i) if (!bits.Read(1, value) || value) Fail("MUX_CODEC", "unsupported AAC-LC extension");
    // Explicit or sync-extension SBR/PS must not sneak through an AOT2 prefix.
    while (bits.Remaining() >= 16) {
        const size_t start = bits.position;
        uint32_t sync = 0;
        bits.Read(11, sync);
        if (sync == 0x2b7) {
            if (!bits.Read(5, object)) Fail("MUX_CODEC", "incomplete AAC sync extension");
            if (object != 5 || !bits.Read(1, value) || value) Fail("MUX_CODEC", "HE-AAC is not supported");
        } else if (sync == 0x548) {
            if (!bits.Read(1, value) || value) Fail("MUX_CODEC", "HE-AACv2 is not supported");
        } else bits.position = start + 1;
    }
}

struct Track {
    Result *result = nullptr;
    OH_AVFormat *format = nullptr;
    OH_AVBuffer *buffer = nullptr;
    OH_AVDemuxer *demux = nullptr;
    uint32_t inputId = 0;
    int32_t outputId = -1;
    bool video = false, eof = false, hasPreviousDts = false;
    OH_AVCodecBufferAttr attr{};
    int64_t dts = 0, duration = 0, previousDts = 0, previousDuration = 0;
    uint64_t samples = 0;
    Track() = default;
    Track(const Track &) = delete;
    Track &operator=(const Track &) = delete;
    void Close()
    {
        if (buffer) { CleanupApi(*result, OH_AVBuffer_Destroy(buffer), "Buffer_Destroy"); buffer = nullptr; }
        if (format) { OH_AVFormat_Destroy(format); format = nullptr; }
    }
    ~Track() { Close(); }
    void Read(const Job &job)
    {
        OH_AVErrCode read = AV_ERR_OK;
        while (true) {
            CheckCancel(job);
            read = OH_AVDemuxer_ReadSampleBuffer(demux, inputId, buffer);
            if (read != AV_ERR_NO_MEMORY) break;
            const int32_t currentCapacity = OH_AVBuffer_GetCapacity(buffer);
            if (currentCapacity <= 0 || currentCapacity >= MAX_PACKET_BYTES) {
                Fail("MUX_PACKET", "compressed sample exceeds bounded buffer", read);
            }
            const int32_t nextCapacity = currentCapacity > MAX_PACKET_BYTES / 2
                ? MAX_PACKET_BYTES
                : currentCapacity * 2;
            OH_AVBuffer *grown = OH_AVBuffer_Create(nextCapacity);
            if (!grown) Fail("MUX_MEMORY", "Buffer_Create grow");
            CleanupApi(*result, OH_AVBuffer_Destroy(buffer), "Buffer_Destroy grow");
            buffer = grown;
        }
        Api(read, "ReadSampleBuffer");
        Api(OH_AVBuffer_GetBufferAttr(buffer, &attr), "GetBufferAttr");
        const int32_t capacity = OH_AVBuffer_GetCapacity(buffer);
        if (attr.offset < 0 || attr.size < 0 || attr.offset > capacity || attr.size > capacity - attr.offset ||
            (attr.flags & AVCODEC_BUFFER_FLAGS_INCOMPLETE_FRAME)) Fail("MUX_PACKET", "incomplete compressed sample");
        eof = (attr.flags & AVCODEC_BUFFER_FLAGS_EOS) != 0;
        if (eof) {
            if (attr.size != 0) Fail("MUX_INPUT", "nonempty EOS");
            return;
        }
        if (attr.size <= 0 || !OH_AVBuffer_GetAddr(buffer)) Fail("MUX_INPUT", "empty compressed sample");
        AvFormatGuard metadata(OH_AVBuffer_GetParameter(buffer));
        bool hasDts = false;
        bool hasDuration = false;
        if (metadata) {
            hasDts = OH_AVFormat_GetLongValue(metadata.value, OH_MD_KEY_DECODING_TIMESTAMP, &dts);
            hasDuration = OH_AVFormat_GetLongValue(metadata.value, OH_MD_KEY_BUFFER_DURATION, &duration);
        }
        if (!video && !hasDts) {
            // Audio frames are not reordered; fall back to PTS when demuxer omits DTS.
            dts = attr.pts;
            hasDts = true;
        }
        if (!hasDts || (video && (!hasDuration || duration < 0)) || (hasDuration && duration < 0)) {
            Fail("MUX_TIMESTAMPS", "sample DTS or duration unavailable");
        }
        if (!hasDuration) {
            duration = 0;
        }
        // Duration zero is reported by the SDK for the initial AAC sample of a
        // verified fragmented MP4. Preserve it; do not invent a duration.
        if (hasPreviousDts && dts < previousDts) Fail("MUX_TIMESTAMPS", "nonmonotonic track DTS");
        if (!video && hasPreviousDts && previousDuration > 0) {
            const __int128 delta = static_cast<__int128>(dts) - previousDts - previousDuration;
            // Allow small integer timescale rounding jitter across fragmented
            // audio frames while still rejecting broken timing steps.
            if (delta < -AUDIO_DTS_TOLERANCE_US || delta > AUDIO_DTS_TOLERANCE_US) {
                Fail("MUX_TIMESTAMPS", "audio DTS step disagrees with preceding buffer duration");
            }
        }
        previousDts = dts; previousDuration = duration; hasPreviousDts = true;
        if (++samples > MAX_SAFE_NUMBER) Fail("MUX_INPUT", "sample count out of range");
    }
};

enum class SourceMode {
    SingleVideo,
    SingleAudio,
    StrictDual,
    Container,
};

struct Source {
    Result &result;
    File file;
    OH_AVSource *source = nullptr;
    OH_AVDemuxer *demux = nullptr;
    std::deque<Track> tracks;
    int32_t count = 0;
    explicit Source(Result &out) : result(out) {}
    Source(const Source &) = delete;
    Source &operator=(const Source &) = delete;
    ~Source()
    {
        for (auto &t : tracks) t.Close();
        if (demux) CleanupApi(result, OH_AVDemuxer_Destroy(demux), "Demuxer_Destroy");
        if (source) CleanupApi(result, OH_AVSource_Destroy(source), "Source_Destroy");
        file.Close(result);
    }
    void Open(const std::string &path, const Job &job, SourceMode mode, bool needRead = true)
    {
        CheckCancel(job);
        file = OpenInput(path);
        CheckMp4(file, job);
        source = OH_AVSource_CreateWithFD(file.fd.value, 0, file.original.st_size);
        if (!source) Fail("MUX_INPUT", "Source_CreateWithFD");
        AvFormatGuard metadata(OH_AVSource_GetSourceFormat(source));
        if (!metadata) Fail("MUX_INPUT", "Source_GetSourceFormat");
        const bool countKnown = OH_AVFormat_GetIntValue(metadata.value, OH_MD_KEY_TRACK_COUNT, &count);
        metadata.Reset();
        const bool countValid = countKnown && (
            mode == SourceMode::StrictDual ? count == 2 :
            mode == SourceMode::Container ? (count >= 1 && count <= 16) :
            count == 1);
        if (!countValid) Fail("MUX_TRACKS", "unexpected source track count");
        if (needRead) {
            demux = OH_AVDemuxer_CreateWithSource(source);
            if (!demux) Fail("MUX_INPUT", "Demuxer_CreateWithSource");
        }
        int videos = 0, audios = 0;
        for (int32_t i = 0; i < count; ++i) {
            CheckCancel(job);
            AvFormatGuard trackFormat(OH_AVSource_GetTrackFormat(source, static_cast<uint32_t>(i)));
            if (!trackFormat) Fail("MUX_INPUT", "Source_GetTrackFormat");
            int32_t type = -1;
            const char *mime = nullptr;
            if (!OH_AVFormat_GetIntValue(trackFormat.value, OH_MD_KEY_TRACK_TYPE, &type)) {
                Fail("MUX_CODEC", "track type missing");
            }
            if (mode == SourceMode::Container && type != MEDIA_TYPE_VID && type != MEDIA_TYPE_AUD) {
                continue;
            }
            if (!OH_AVFormat_GetStringValue(trackFormat.value, OH_MD_KEY_CODEC_MIME, &mime) || !mime) {
                Fail("MUX_CODEC", "track MIME missing");
            }
            const bool isAvc = std::strcmp(mime, "video/avc") == 0;
            const bool isHevc = std::strcmp(mime, "video/hevc") == 0;
            const bool isAv1 = std::strcmp(mime, "video/av01") == 0;
            const bool isAac = std::strcmp(mime, "audio/mp4a-latm") == 0;
            const bool isFlac = std::strcmp(mime, "audio/flac") == 0;
            const bool isVideo = type == MEDIA_TYPE_VID && (isAvc || isHevc || isAv1);
            const bool isAudio = type == MEDIA_TYPE_AUD && (isAac || isFlac);
            if ((!isVideo && !isAudio) ||
                (mode == SourceMode::SingleVideo && !isVideo) ||
                (mode == SourceMode::SingleAudio && !isAudio)) {
                Fail("MUX_CODEC", "AVC/HEVC/AV1 video and AAC-LC/FLAC audio required");
            }
            tracks.emplace_back();
            Track &track = tracks.back();
            track.result = &result;
            track.inputId = static_cast<uint32_t>(i);
            track.demux = demux;
            track.video = isVideo;
            track.format = trackFormat.value;
            trackFormat.value = nullptr;
            videos += isVideo ? 1 : 0; audios += isAudio ? 1 : 0;
            uint8_t *config = nullptr; size_t configSize = 0;
            const bool hasConfig = OH_AVFormat_GetBuffer(track.format, OH_MD_KEY_CODEC_CONFIG, &config, &configSize) &&
                config && configSize > 0;
            if (hasConfig && configSize > 1024 * 1024) Fail("MUX_CODEC", "codec configuration too large");
            if ((isAvc || isHevc || isAac) && !hasConfig) Fail("MUX_CODEC", "codec configuration missing");
            if (track.video) {
                int32_t width = 0, height = 0;
                if (!OH_AVFormat_GetIntValue(track.format, OH_MD_KEY_WIDTH, &width) ||
                    !OH_AVFormat_GetIntValue(track.format, OH_MD_KEY_HEIGHT, &height) ||
                    width <= 0 || height <= 0 || width > 32768 || height > 32768) Fail("MUX_CODEC", "invalid video dimensions");
            } else {
                int32_t sampleRate = 0, channels = 0;
                if (!OH_AVFormat_GetIntValue(track.format, OH_MD_KEY_AUD_SAMPLE_RATE, &sampleRate) ||
                    !OH_AVFormat_GetIntValue(track.format, OH_MD_KEY_AUD_CHANNEL_COUNT, &channels) ||
                    sampleRate <= 0 || channels <= 0 || channels > 8) Fail("MUX_CODEC", "invalid audio track metadata");
                if (isAac) {
                    // A missing profile is not assigned a default. Actual ASC must
                    // establish LC independently, and an observed HE profile fails.
                    int32_t profile = 0;
                    const bool profilePresent = OH_AVFormat_GetIntValue(track.format, OH_MD_KEY_PROFILE, &profile);
                    if (profilePresent && profile != AAC_PROFILE_LC) Fail("MUX_CODEC", "AAC-LC profile required");
                    AacLcConfig(config, configSize, sampleRate, channels);
                }
            }
            int32_t declared = 0;
            const bool declaredPresent = OH_AVFormat_GetIntValue(track.format, OH_MD_KEY_MAX_INPUT_SIZE, &declared);
            if (declaredPresent && declared > MAX_PACKET_BYTES) Fail("MUX_PACKET", "declared sample exceeds buffer limit");
            if (needRead) {
                const int32_t capacity = declaredPresent && declared > 0
                    ? (declared < INITIAL_AUDIO_BUFFER_BYTES ? INITIAL_AUDIO_BUFFER_BYTES : declared)
                    : (track.video ? INITIAL_VIDEO_BUFFER_BYTES : INITIAL_AUDIO_BUFFER_BYTES);
                track.buffer = OH_AVBuffer_Create(capacity);
                if (!track.buffer) Fail("MUX_MEMORY", "Buffer_Create");
                Api(OH_AVDemuxer_SelectTrackByID(demux, track.inputId), "SelectTrackByID");
            }
        }
        if (mode == SourceMode::StrictDual && (videos != 1 || audios != 1)) {
            Fail("MUX_TRACKS", "one video and one audio track required");
        }
        if (mode == SourceMode::Container && videos == 0 && audios == 0) {
            Fail("MUX_TRACKS", "no supported media tracks found");
        }
    }
};

void ValidateMuxedOutputHeader(Job &job, const std::string &path, uint64_t videoSamples, uint64_t audioSamples)
{
    uint64_t bytes = 0;
    {
        // Verify container structure and muxed track metadata without creating a
        // demuxer or allocating sample buffers.
        Source source(job.result);
        source.Open(path, job, SourceMode::StrictDual, false);
        UnchangedInput(source.file);
        bytes = static_cast<uint64_t>(source.file.original.st_size);
    }
    if (bytes > MAX_SAFE_NUMBER) Fail("MUX_INPUT", "file size out of range");
    job.result.bytes = bytes; job.result.videoSamples = videoSamples; job.result.audioSamples = audioSamples;
}

void ValidateFile(Job &job, const std::string &path, uint64_t expectedVideo = 0, uint64_t expectedAudio = 0)
{
    uint64_t video = 0, audio = 0, bytes = 0;
    {
        Source source(job.result);
        source.Open(path, job, SourceMode::Container);
        for (Track &track : source.tracks) {
            do { track.Read(job); } while (!track.eof);
            if (!track.samples) Fail("MUX_INPUT", "empty output track");
            if (track.video) video += track.samples; else audio += track.samples;
        }
        UnchangedInput(source.file);
        bytes = static_cast<uint64_t>(source.file.original.st_size);
        if ((expectedVideo && video != expectedVideo) || (expectedAudio && audio != expectedAudio)) Fail("MUX_INPUT", "output sample count differs from input");
    }
    if (bytes > MAX_SAFE_NUMBER) Fail("MUX_INPUT", "file size out of range");
    job.result.bytes = bytes; job.result.videoSamples = video; job.result.audioSamples = audio;
}

struct Output {
    Result &result;
    File file;
    OH_AVMuxer *muxer = nullptr;
    bool started = false;
    explicit Output(Result &out) : result(out) {}
    ~Output()
    {
        if (muxer) {
            if (started) CleanupApi(result, OH_AVMuxer_Stop(muxer), "Muxer_Stop cleanup");
            CleanupApi(result, OH_AVMuxer_Destroy(muxer), "Muxer_Destroy cleanup");
        }
        file.Close(result);
    }
    void Open(Job &job, uint64_t estimatedBytes)
    {
        CheckCancel(job);
        file.parent = OpenParent(job.outputPath);
        struct statvfs space{};
        if (::fstatvfs(file.parent.directory.value, &space) != 0) Fail("MUX_IO", "check output filesystem", 0, errno);
        const uint64_t block = static_cast<uint64_t>(space.f_frsize ? space.f_frsize : space.f_bsize);
        const uint64_t available = !block ? 0 :
            (space.f_bavail <= std::numeric_limits<uint64_t>::max() / block ?
                static_cast<uint64_t>(space.f_bavail) * block : std::numeric_limits<uint64_t>::max());
        if (available < estimatedBytes || available - estimatedBytes < 1024 * 1024) Fail("MUX_SPACE", "insufficient output space");
        file.fd = Fd(::openat(file.parent.directory.value, file.parent.leaf.c_str(), O_CREAT | O_EXCL | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0600));
        if (file.fd.value < 0) Fail(errno == EEXIST ? "MUX_EXISTS" : errno == ENOSPC ? "MUX_SPACE" : "MUX_IO", "create output", 0, errno);
        if (::fstat(file.fd.value, &file.original) != 0 || !S_ISREG(file.original.st_mode)) Fail("MUX_IO", "fstat output", 0, errno);
        job.outputIdentity = {true, file.original.st_dev, file.original.st_ino};
        muxer = OH_AVMuxer_Create(file.fd.value, AV_OUTPUT_FORMAT_MPEG_4);
        if (!muxer) Fail("MUX_MEDIA", "Muxer_Create");
    }
    void Finish()
    {
        started = false;
        Api(OH_AVMuxer_Stop(muxer), "Muxer_Stop");
        OH_AVMuxer *handle = muxer; muxer = nullptr;
        Api(OH_AVMuxer_Destroy(handle), "Muxer_Destroy");
        if (::fsync(file.fd.value) != 0) Fail(errno == ENOSPC ? "MUX_SPACE" : "MUX_IO", "fsync output", 0, errno);
        struct stat finished{};
        if (::fstat(file.fd.value, &finished) != 0) Fail("MUX_IO", "fstat finished output", 0, errno);
        if (!S_ISREG(finished.st_mode) || finished.st_size <= 0) Fail("MUX_INPUT", "empty finished output");
    }
};

void Mux(Job &job)
{
    uint64_t videoSamples = 0, audioSamples = 0;
    {
        Source video(job.result), audio(job.result);
        video.Open(job.videoPath, job, SourceMode::SingleVideo);
        audio.Open(job.audioPath, job, SourceMode::SingleAudio);
        Track &v = video.tracks[0]; Track &a = audio.tracks[0];
        Output output(job.result);
        const uint64_t estimated = static_cast<uint64_t>(video.file.original.st_size) + static_cast<uint64_t>(audio.file.original.st_size);
        output.Open(job, estimated);
        Api(OH_AVMuxer_AddTrack(output.muxer, &v.outputId, v.format), "Muxer_AddTrack video");
        Api(OH_AVMuxer_AddTrack(output.muxer, &a.outputId, a.format), "Muxer_AddTrack audio");
        if (v.outputId < 0 || a.outputId < 0 || v.outputId == a.outputId) Fail("MUX_TRACKS", "invalid mux track mapping");
        int32_t rotation = 0;
        if (OH_AVFormat_GetIntValue(v.format, OH_MD_KEY_ROTATION, &rotation) &&
            (rotation == 90 || rotation == 180 || rotation == 270)) {
            Api(OH_AVMuxer_SetRotation(output.muxer, rotation), "Muxer_SetRotation");
        }
        CheckCancel(job);
        Api(OH_AVMuxer_Start(output.muxer), "Muxer_Start"); output.started = true;
        v.Read(job); a.Read(job);
        while (!v.eof || !a.eof) {
            CheckCancel(job);
            Track &track = v.eof ? a : a.eof ? v : v.dts <= a.dts ? v : a;
            // Pass the same original buffer, preserving flags, configuration,
            // PTS and its DTS/duration parameter metadata. Never normalize time.
            Api(OH_AVMuxer_WriteSampleBuffer(output.muxer, static_cast<uint32_t>(track.outputId), track.buffer), "Muxer_WriteSampleBuffer");
            if (track.video) ++job.result.videoSamples; else ++job.result.audioSamples;
            track.Read(job);
        }
        videoSamples = v.samples; audioSamples = a.samples;
        if (!videoSamples || !audioSamples) Fail("MUX_INPUT", "empty input track");
        UnchangedInput(video.file); UnchangedInput(audio.file);
        CheckCancel(job);
        output.Finish();
    } // Original sources, muxer, formats, buffers and all FDs close here.
    if (!job.result.Ok()) return;
    CheckCancel(job);
    ValidateMuxedOutputHeader(job, job.outputPath, videoSamples, audioSamples);
}

void RemoveOwnFailedOutput(Job &job) noexcept
{
    if (!job.outputIdentity.created) return;
    try {
        auto parent = OpenParent(job.outputPath);
        struct stat now{};
        if (::fstatat(parent.directory.value, parent.leaf.c_str(), &now, AT_SYMLINK_NOFOLLOW) == 0 &&
            S_ISREG(now.st_mode) && now.st_dev == job.outputIdentity.device && now.st_ino == job.outputIdentity.inode) {
            if (::unlinkat(parent.directory.value, parent.leaf.c_str(), 0) != 0 && !job.result.cleanupFailure.code) {
                job.result.cleanupFailure = {"MUX_IO", "remove failed output", 0, errno};
            }
        }
    } catch (...) {
        if (!job.result.cleanupFailure.code) job.result.cleanupFailure = {"MUX_IO", "remove failed output", 0, 0};
    }
}

std::shared_ptr<Runtime> GetRuntime(napi_env env)
{
    std::lock_guard<std::mutex> lock(runtimesMutex);
    const auto found = runtimes.find(env);
    return found == runtimes.end() ? nullptr : found->second;
}
struct Work {
    std::shared_ptr<Job> job;
#ifdef BILIAVMUX_QA
    Work() { ++qaWorkContexts; }
    ~Work() { --qaWorkContexts; }
#endif
};
void Execute(napi_env, void *data)
{
    const auto job = static_cast<Work *>(data)->job;
#ifdef BILIAVMUX_QA
    {
        std::unique_lock<std::mutex> gate(qaGateMutex);
        if (qaHeld) {
            ++qaBlockedWorkers;
            qaGateCondition.wait(gate, [] { return !qaHeld; });
            --qaBlockedWorkers;
        }
    }
#endif
    {
        std::lock_guard<std::mutex> lock(job->runtime->mutex);
        if (job->runtime->closing) job->cancel.store(true);
    }
    try {
        CheckCancel(*job);
        if (job->validateOnly) ValidateFile(*job, job->outputPath); else Mux(*job);
    } catch (const MuxFailure &error) { job->result.failure = error.value; }
    catch (const std::bad_alloc &) { job->result.failure = {"MUX_MEMORY", "allocation", 0, 0}; }
    catch (...) { job->result.failure = {"MUX_INTERNAL", "native mux exception", 0, 0}; }
    {
        std::lock_guard<std::mutex> lock(job->runtime->mutex);
        job->result.cancelled = job->cancel.load();
        job->cancelSealed = true;
    }
    if (!job->result.Ok() && !job->validateOnly) RemoveOwnFailedOutput(*job);
}

bool NumberProperty(napi_env env, napi_value object, const char *name, uint64_t value)
{
    napi_value number;
    return napi_create_double(env, static_cast<double>(value), &number) == napi_ok &&
        napi_set_named_property(env, object, name, number) == napi_ok;
}
napi_value MakeResult(napi_env env, const Result &result)
{
    napi_value object, details;
    const char *note = "AVC/HEVC/AV1 + AAC-LC/FLAC system MP4 mux; millisecond movie edit-list precision and audio tail trim are platform limits.";
    if (napi_create_object(env, &object) != napi_ok ||
        !NumberProperty(env, object, "bytes", result.bytes) || !NumberProperty(env, object, "videoSamples", result.videoSamples) ||
        !NumberProperty(env, object, "audioSamples", result.audioSamples) ||
        napi_create_string_utf8(env, note, NAPI_AUTO_LENGTH, &details) != napi_ok ||
        napi_set_named_property(env, object, "details", details) != napi_ok) return nullptr;
    return object;
}
void Reject(napi_env env, napi_deferred deferred, const Result &result)
{
    const Failure &failure = result.failure.code ? result.failure : result.cleanupFailure;
    const char *code = result.cancelled ? "MUX_CANCELLED" : failure.code ? failure.code : "MUX_INTERNAL";
    char detail[384];
    std::snprintf(detail, sizeof(detail), "%s (media=%d, system=%d; cleanup=%s/%d; samples=%llu/%llu)",
        failure.operation ? failure.operation : "cancelled", failure.nativeCode, failure.systemCode,
        result.cleanupFailure.operation ? result.cleanupFailure.operation : "none", result.cleanupFailure.nativeCode,
        static_cast<unsigned long long>(result.videoSamples), static_cast<unsigned long long>(result.audioSamples));
    const char *message = "合流未完成，请重试";
    if (std::strcmp(code, "MUX_CANCELLED") == 0) message = "已取消合流";
    else if (std::strcmp(code, "MUX_SPACE") == 0) message = "存储空间不足，无法合流";
    else if (std::strcmp(code, "MUX_CODEC") == 0 || std::strcmp(code, "MUX_TRACKS") == 0) message = "当前下载仅支持 H.264/H.265/AV1 视频与 AAC-LC/FLAC 音频";
    else if (std::strcmp(code, "MUX_INPUT") == 0 || std::strcmp(code, "MUX_PACKET") == 0 || std::strcmp(code, "MUX_TIMESTAMPS") == 0) message = "音视频缓存不完整或格式不受支持";
    else if (std::strcmp(code, "MUX_EXISTS") == 0 || std::strcmp(code, "MUX_PATH") == 0) message = "合流缓存不可用，请重试";
    napi_value jsCode, jsMessage, error, jsDetail;
    if (napi_create_string_utf8(env, code, NAPI_AUTO_LENGTH, &jsCode) == napi_ok &&
        napi_create_string_utf8(env, message, NAPI_AUTO_LENGTH, &jsMessage) == napi_ok &&
        napi_create_error(env, jsCode, jsMessage, &error) == napi_ok) {
        if (napi_create_string_utf8(env, detail, NAPI_AUTO_LENGTH, &jsDetail) == napi_ok) napi_set_named_property(env, error, "details", jsDetail);
        napi_reject_deferred(env, deferred, error);
    }
}
void FinishCleanup(napi_env env, std::shared_ptr<Runtime> &runtime)
{
    napi_async_cleanup_hook_handle handle = nullptr;
    {
        std::lock_guard<std::mutex> lock(runtime->mutex);
        if (runtime->closing && runtime->jobs.empty()) {
            handle = runtime->cleanupHandle;
            runtime->cleanupHandle = nullptr;
        }
    }
    if (!handle) return;
    { std::lock_guard<std::mutex> lock(runtimesMutex); runtimes.erase(env); }
    runtime.reset(); // Release addon-owned state before allowing env teardown.
    napi_remove_async_cleanup_hook(handle);
}
void Complete(napi_env env, napi_status status, void *data)
{
    std::unique_ptr<Work> work(static_cast<Work *>(data));
    auto job = work->job;
    auto runtime = job->runtime;
    bool closing = false;
    {
        std::lock_guard<std::mutex> lock(job->runtime->mutex);
        closing = job->runtime->closing;
    }
    // The asynchronous cleanup hook retains the environment/loop until every
    // queued/running Complete releases its own work and context. No inference
    // from executing counters or napi_cancel_async_work's platform return value.
    const napi_status deleted = napi_delete_async_work(env, job->work);
    job->work = nullptr;
    if (deleted != napi_ok && !job->result.cleanupFailure.code) job->result.cleanupFailure = {"MUX_CLEANUP", "delete async work", deleted, 0};
    if (status != napi_ok) job->result.cancelled = true;
    Result result = job->result;
    const napi_deferred deferred = job->deferred;
    {
        std::lock_guard<std::mutex> lock(runtime->mutex);
        runtime->jobs.erase(job->id);
    }
    work.reset();
    job.reset();
    // This SDK may run promise reactions synchronously from resolve/reject.
    // Release the registry and Work context before exposing completion to JS.
    if (!closing && env && result.Ok()) {
        const napi_value value = MakeResult(env, result);
        if (value) napi_resolve_deferred(env, deferred, value);
        else { result.failure = {"MUX_MEMORY", "result allocation", 0, 0}; Reject(env, deferred, result); }
    } else if (!closing && env) Reject(env, deferred, result);
    FinishCleanup(env, runtime);
}

bool ReadPath(napi_env env, napi_value value, std::string &path)
{
    size_t length = 0;
    if (napi_get_value_string_utf8(env, value, nullptr, 0, &length) != napi_ok || !length || length > 4096) return false;
    path.resize(length + 1);
    if (napi_get_value_string_utf8(env, value, path.data(), length + 1, &length) != napi_ok) return false;
    path.resize(length);
    return OwnedPath(path);
}
struct BeginGuard {
    napi_env env;
    std::shared_ptr<Job> job;
    bool registered = false, queued = false;
    void Clear() noexcept
    {
        if (queued) return;
        if (job->work) { napi_delete_async_work(env, job->work); job->work = nullptr; }
        if (registered) {
            std::lock_guard<std::mutex> lock(job->runtime->mutex);
            job->runtime->jobs.erase(job->id); registered = false;
        }
        // This promise has not escaped to JS. Resolve it to release deferred
        // state without creating an unobserved rejected promise.
        if (job->deferred) {
            bool pending = false;
            napi_value exception = nullptr;
            if (napi_is_exception_pending(env, &pending) == napi_ok && pending)
                napi_get_and_clear_last_exception(env, &exception);
            napi_value undefined;
            if (napi_get_undefined(env, &undefined) == napi_ok) napi_resolve_deferred(env, job->deferred, undefined);
            job->deferred = nullptr;
            if (exception) napi_throw(env, exception);
        }
    }
    ~BeginGuard() { Clear(); }
};
napi_value Begin(napi_env env, napi_callback_info info, bool validation, bool returnedHandle)
{
    try {
        size_t argc = validation ? 1 : 3;
        napi_value args[3]{};
        if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != (validation ? 1U : 3U)) {
            napi_throw_type_error(env, "MUX_PATH", "Expected owned local media paths"); return nullptr;
        }
        auto runtime = GetRuntime(env);
        if (!runtime) { napi_throw_error(env, "MUX_CLOSED", "Mux runtime closed"); return nullptr; }
        auto job = std::make_shared<Job>(); job->runtime = runtime; job->validateOnly = validation;
        if (validation) {
            if (!ReadPath(env, args[0], job->outputPath)) { napi_throw_type_error(env, "MUX_PATH", "Invalid validation path"); return nullptr; }
        } else if (!ReadPath(env, args[0], job->videoPath) || !ReadPath(env, args[1], job->audioPath) ||
            !ReadPath(env, args[2], job->outputPath) || job->videoPath == job->audioPath ||
            job->videoPath == job->outputPath || job->audioPath == job->outputPath) {
            napi_throw_type_error(env, "MUX_PATH", "Invalid mux paths"); return nullptr;
        }
        struct timespec now{};
        if (::clock_gettime(CLOCK_MONOTONIC, &now) != 0) {
            napi_throw_error(env, "MUX_INTERNAL", "Cannot identify mux work"); return nullptr;
        }
        job->id = "mux-" + std::to_string(::getpid()) + "-" + std::to_string(now.tv_sec) + "-" +
            std::to_string(now.tv_nsec) + "-" + std::to_string(nextId.fetch_add(1));
        BeginGuard guard{env, job};
        {
            std::lock_guard<std::mutex> lock(runtime->mutex);
            if (runtime->closing || runtime->jobs.size() >= MAX_JOBS) {
                napi_throw_error(env, runtime->closing ? "MUX_CLOSED" : "MUX_BUSY", "Mux work unavailable"); return nullptr;
            }
            runtime->jobs.emplace(job->id, job); guard.registered = true;
        }
        napi_value promise, name;
        if (napi_create_promise(env, &job->deferred, &promise) != napi_ok ||
            napi_create_string_utf8(env, validation ? "ValidateLocalMp4" : "MuxLocalDash", NAPI_AUTO_LENGTH, &name) != napi_ok) {
            guard.Clear(); napi_throw_error(env, "MUX_MEMORY", "Cannot allocate mux work"); return nullptr;
        }
        auto work = std::make_unique<Work>(); work->job = job;
        napi_value returned = promise;
        if (returnedHandle) {
            napi_value id;
            if (napi_create_object(env, &returned) != napi_ok || napi_create_string_utf8(env, job->id.c_str(), NAPI_AUTO_LENGTH, &id) != napi_ok ||
                napi_set_named_property(env, returned, "id", id) != napi_ok || napi_set_named_property(env, returned, "completion", promise) != napi_ok) {
                guard.Clear(); napi_throw_error(env, "MUX_MEMORY", "Cannot allocate mux job"); return nullptr;
            }
        }
        if (napi_create_async_work(env, nullptr, name, Execute, Complete, work.get(), &job->work) != napi_ok ||
            napi_queue_async_work(env, job->work) != napi_ok) {
            guard.Clear();
            napi_throw_error(env, "MUX_MEMORY", "Cannot queue mux work"); return nullptr;
        }
        guard.queued = true;
        work.release();
        return returned; // No allocation/throw is allowed after queue succeeds.
    } catch (...) { napi_throw_error(env, "MUX_MEMORY", "Cannot allocate mux state"); return nullptr; }
}
napi_value Start(napi_env env, napi_callback_info info) { return Begin(env, info, false, true); }
napi_value Validate(napi_env env, napi_callback_info info) { return Begin(env, info, true, false); }
napi_value ValidateJob(napi_env env, napi_callback_info info) { return Begin(env, info, true, true); }
napi_value Cancel(napi_env env, napi_callback_info info)
{
    size_t argc = 1; napi_value arg;
    napi_get_cb_info(env, info, &argc, &arg, nullptr, nullptr);
    char id[80]{}; size_t length = 0;
    if (argc == 1 && napi_get_value_string_utf8(env, arg, id, sizeof(id), &length) == napi_ok && length < sizeof(id)) {
        if (auto runtime = GetRuntime(env)) {
            std::lock_guard<std::mutex> lock(runtime->mutex);
            const auto found = runtime->jobs.find(id);
            if (found != runtime->jobs.end() && !found->second->cancelSealed) found->second->cancel.store(true, std::memory_order_release);
        }
    }
    napi_value undefined; napi_get_undefined(env, &undefined); return undefined;
}
void Cleanup(napi_async_cleanup_hook_handle handle, void *data)
{
    const auto env = static_cast<napi_env>(data);
    auto runtime = GetRuntime(env);
    if (!runtime) { napi_remove_async_cleanup_hook(handle); return; }
    {
        std::lock_guard<std::mutex> lock(runtime->mutex);
        runtime->closing = true;
        runtime->cleanupHandle = handle;
        for (const auto &item : runtime->jobs) {
            item.second->cancel.store(true, std::memory_order_release);
        }
    }
    // Queued work also runs its early cancel path and Complete. The hook remains
    // pending until the last Complete has deleted work and released its context.
    FinishCleanup(env, runtime);
}
#ifdef BILIAVMUX_QA
napi_value QaStats(napi_env env, napi_callback_info)
{
    uint64_t envs = 0, jobs = 0;
    {
        std::lock_guard<std::mutex> lock(runtimesMutex);
        envs = runtimes.size();
        for (const auto &item : runtimes) {
            std::lock_guard<std::mutex> runtimeLock(item.second->mutex);
            jobs += item.second->jobs.size();
        }
    }
    napi_value result;
    if (napi_create_object(env, &result) != napi_ok || !NumberProperty(env, result, "runtimes", envs) ||
        !NumberProperty(env, result, "jobs", jobs) || !NumberProperty(env, result, "ownedFds", qaOwnedFds.load()) ||
        !NumberProperty(env, result, "workContexts", qaWorkContexts.load()) ||
        !NumberProperty(env, result, "blockedWorkers", qaBlockedWorkers.load())) return nullptr;
    return result;
}
napi_value QaHold(napi_env env, napi_callback_info info)
{
    size_t argc = 1; napi_value argument; bool held = false;
    napi_get_cb_info(env, info, &argc, &argument, nullptr, nullptr);
    if (argc == 1 && napi_get_value_bool(env, argument, &held) == napi_ok) {
        { std::lock_guard<std::mutex> gate(qaGateMutex); qaHeld = held; }
        if (!held) qaGateCondition.notify_all();
    }
    napi_value undefined; napi_get_undefined(env, &undefined); return undefined;
}
#endif
napi_value Init(napi_env env, napi_value exports)
{
    bool inserted = false;
    {
        std::lock_guard<std::mutex> lock(runtimesMutex);
        inserted = runtimes.emplace(env, std::make_shared<Runtime>()).second;
    }
    if (inserted && napi_add_async_cleanup_hook(env, Cleanup, env, nullptr) != napi_ok) {
        { std::lock_guard<std::mutex> lock(runtimesMutex); runtimes.erase(env); }
        napi_throw_error(env, "MUX_CLOSED", "Cannot register mux cleanup"); return nullptr;
    }
    const napi_property_descriptor methods[] = {
        {"start", nullptr, Start, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"cancel", nullptr, Cancel, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"validate", nullptr, Validate, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"validateJob", nullptr, ValidateJob, nullptr, nullptr, nullptr, napi_default, nullptr},
#ifdef BILIAVMUX_QA
        {"qaStats", nullptr, QaStats, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"qaHold", nullptr, QaHold, nullptr, nullptr, nullptr, napi_default, nullptr},
#endif
    };
    napi_define_properties(env, exports, sizeof(methods) / sizeof(methods[0]), methods);
    return exports;
}
napi_module module = {1, 0, nullptr, Init, "biliavmux", nullptr, {nullptr, nullptr, nullptr, nullptr}};
} // namespace

extern "C" __attribute__((constructor, used)) void RegisterBiliAvMux() { napi_module_register(&module); }
