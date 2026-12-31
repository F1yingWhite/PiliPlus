#include "player_codec_capability.h"

#include <mpv/client.h>
#include <multimedia/player_framework/native_avcapability.h>
#include <algorithm>
#include <array>
#include <atomic>
#include <cstring>
#include <memory>
#include <mutex>
#include <unordered_map>
#include <utility>

namespace bilimpv {
namespace {
struct DecoderSupport {
    bool ready = false;
    std::array<bool, 3> software{};
    std::array<bool, 3> ohcodec{};
};

const char *MapText(const mpv_node &map, const char *key)
{
    if (map.format != MPV_FORMAT_NODE_MAP || !map.u.list || !map.u.list->keys || !map.u.list->values) return "";
    for (int i = 0; i < map.u.list->num; ++i) {
        const mpv_node &value = map.u.list->values[i];
        if (map.u.list->keys[i] && std::strcmp(map.u.list->keys[i], key) == 0 && value.format == MPV_FORMAT_STRING)
            return value.u.string ? value.u.string : "";
    }
    return "";
}

DecoderSupport BundledDecoders()
{
    static std::mutex mutex;
    static DecoderSupport cached{};
    std::lock_guard<std::mutex> lock(mutex);
    if (cached.ready) return cached;

    DecoderSupport probed{};
    // Only enumerate this bundled core: no file, decoder, Surface, audio
    // device, or network is opened by this short-lived query client.
    mpv_handle *probe = mpv_create();
    if (!probe) return probed;
    mpv_set_option_string(probe, "config", "no");
    mpv_set_option_string(probe, "terminal", "no");
    mpv_set_option_string(probe, "msg-level", "all=no");
    mpv_set_option_string(probe, "load-scripts", "no");
    mpv_set_option_string(probe, "vo", "null");
    mpv_set_option_string(probe, "ao", "null");
    if (mpv_initialize(probe) >= 0) {
        mpv_node list{};
        if (mpv_get_property(probe, "decoder-list", MPV_FORMAT_NODE, &list) >= 0) {
            if (list.format == MPV_FORMAT_NODE_ARRAY && list.u.list &&
                list.u.list->num >= 0 && (list.u.list->num == 0 || list.u.list->values)) {
                constexpr std::array<const char *, 3> codecs{"h264", "hevc", "av1"};
                for (int i = 0; i < list.u.list->num; ++i) {
                    const mpv_node &item = list.u.list->values[i];
                    for (size_t c = 0; c < codecs.size(); ++c) {
                        if (std::strcmp(MapText(item, "codec"), codecs[c]) != 0) continue;
                        probed.software[c] = true;
                        if (std::strstr(MapText(item, "driver"), "ohcodec")) probed.ohcodec[c] = true;
                    }
                }
                probed.ready = true;
            }
            mpv_free_node_contents(&list);
        }
    }
    mpv_terminate_destroy(probe);
    if (probed.ready) {
        cached = probed;
    }
    return probed;
}

void Boolean(napi_env env, napi_value target, const char *name, bool value)
{
    napi_value boolean;
    napi_get_boolean(env, value, &boolean);
    napi_set_named_property(env, target, name, boolean);
}

struct CapabilityResult {
    bool ready = false;
    std::array<bool, 3> software{};
    std::array<bool, 3> hardware{};
};

CapabilityResult ComputeCapabilities(const std::array<int32_t, 3> &dimensions)
{
    const DecoderSupport support = BundledDecoders();
    CapabilityResult out{};
    out.ready = support.ready;
    out.software = support.software;
    constexpr std::array<const char *, 3> mimes{"video/avc", "video/hevc", "video/av01"};
    for (size_t i = 0; i < mimes.size(); ++i) {
        OH_AVCapability *capability = support.ohcodec[i] ?
            OH_AVCodec_GetCapabilityByCategory(mimes[i], false, HARDWARE) : nullptr;
        out.hardware[i] = capability && OH_AVCapability_IsHardware(capability) &&
            OH_AVCapability_AreVideoSizeAndFrameRateSupported(capability,
                dimensions[0], dimensions[1], dimensions[2]);
    }
    return out;
}

napi_value MarshalCapabilities(napi_env env, const CapabilityResult &caps)
{
    napi_value result;
    napi_create_object(env, &result);
    Boolean(env, result, "ready", caps.ready);
    constexpr std::array<const char *, 3> names{"avc", "hevc", "av1"};
    constexpr std::array<const char *, 3> hardwareNames{"avcHardware", "hevcHardware", "av1Hardware"};
    for (size_t i = 0; i < names.size(); ++i) {
        Boolean(env, result, names[i], caps.software[i]);
        Boolean(env, result, hardwareNames[i], caps.hardware[i]);
    }
    return result;
}

bool ParseDimensions(napi_env env, napi_callback_info info, std::array<int32_t, 3> &dimensions)
{
    size_t argc = 3;
    napi_value args[3];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    dimensions = {1920, 1080, 30};
    for (size_t i = 0; i < std::min(argc, dimensions.size()); ++i) {
        napi_valuetype type = napi_undefined;
        if (napi_typeof(env, args[i], &type) != napi_ok) {
            napi_throw_range_error(env, nullptr, "Invalid video capability dimensions");
            return false;
        }
        if (type == napi_undefined) continue;
        if (napi_get_value_int32(env, args[i], &dimensions[i]) != napi_ok || dimensions[i] <= 0 ||
            dimensions[i] > (i == 2 ? 1000 : 16384)) {
            napi_throw_range_error(env, nullptr, "Invalid video capability dimensions");
            return false;
        }
    }
    return true;
}

std::mutex gEnvAliveMutex;
std::unordered_map<napi_env, std::shared_ptr<std::atomic<bool>>> gEnvAlive;

void CleanupEnvAlive(void *data)
{
    const auto env = static_cast<napi_env>(data);
    std::shared_ptr<std::atomic<bool>> alive;
    {
        std::lock_guard<std::mutex> lock(gEnvAliveMutex);
        auto it = gEnvAlive.find(env);
        if (it == gEnvAlive.end()) return;
        alive = std::move(it->second);
        gEnvAlive.erase(it);
    }
    if (alive) {
        alive->store(false, std::memory_order_release);
    }
}

std::shared_ptr<std::atomic<bool>> GetOrTrackEnvAlive(napi_env env)
{
    std::shared_ptr<std::atomic<bool>> alive;
    bool inserted = false;
    {
        std::lock_guard<std::mutex> lock(gEnvAliveMutex);
        auto it = gEnvAlive.find(env);
        if (it != gEnvAlive.end()) {
            return it->second;
        }
        alive = std::make_shared<std::atomic<bool>>(true);
        gEnvAlive.emplace(env, alive);
        inserted = true;
    }
    if (inserted && napi_add_env_cleanup_hook(env, CleanupEnvAlive, env) != napi_ok) {
        std::lock_guard<std::mutex> lock(gEnvAliveMutex);
        gEnvAlive.erase(env);
        return nullptr;
    }
    return alive;
}

struct AsyncCapWork {
    napi_deferred deferred = nullptr;
    napi_async_work async = nullptr;
    std::shared_ptr<std::atomic<bool>> alive;
    std::array<int32_t, 3> dimensions{1920, 1080, 30};
    CapabilityResult result{};
};

void ExecuteAsyncCap(napi_env, void *data)
{
    auto *work = static_cast<AsyncCapWork *>(data);
    if (work->alive && !work->alive->load(std::memory_order_acquire)) {
        return;
    }
    work->result = ComputeCapabilities(work->dimensions);
}

void CompleteAsyncCap(napi_env env, napi_status status, void *data)
{
    std::unique_ptr<AsyncCapWork> work(static_cast<AsyncCapWork *>(data));
    const bool envAlive = env != nullptr && work->alive &&
        work->alive->load(std::memory_order_acquire);
    if (!envAlive) {
        if (env && work->async) napi_delete_async_work(env, work->async);
        return;
    }
    if (status == napi_ok) {
        napi_resolve_deferred(env, work->deferred, MarshalCapabilities(env, work->result));
    } else if (status != napi_cancelled && status != napi_closing) {
        napi_value msg = nullptr;
        napi_value err = nullptr;
        if (napi_create_string_utf8(env, "Codec capability probe failed", NAPI_AUTO_LENGTH, &msg) == napi_ok &&
            napi_create_error(env, nullptr, msg, &err) == napi_ok) {
            napi_reject_deferred(env, work->deferred, err);
        }
    }
    if (work->async) napi_delete_async_work(env, work->async);
}
}

napi_value CodecCapabilities(napi_env env, napi_callback_info info)
{
    std::array<int32_t, 3> dimensions{};
    if (!ParseDimensions(env, info, dimensions)) return nullptr;
    return MarshalCapabilities(env, ComputeCapabilities(dimensions));
}

napi_value CodecCapabilitiesAsync(napi_env env, napi_callback_info info)
{
    std::array<int32_t, 3> dimensions{};
    if (!ParseDimensions(env, info, dimensions)) return nullptr;
    auto alive = GetOrTrackEnvAlive(env);
    if (!alive) {
        napi_throw_error(env, nullptr, "Failed to track codec capability environment lifecycle");
        return nullptr;
    }
    auto *work = new AsyncCapWork();
    work->alive = std::move(alive);
    work->dimensions = dimensions;
    napi_value promise = nullptr;
    napi_value name = nullptr;
    if (napi_create_promise(env, &work->deferred, &promise) != napi_ok) {
        delete work;
        return nullptr;
    }
    if (napi_create_string_utf8(env, "BiliMpvCodecCap", NAPI_AUTO_LENGTH, &name) != napi_ok ||
        napi_create_async_work(env, nullptr, name, ExecuteAsyncCap, CompleteAsyncCap, work, &work->async) != napi_ok ||
        napi_queue_async_work(env, work->async) != napi_ok) {
        if (work->async) napi_delete_async_work(env, work->async);
        napi_value msg, err;
        napi_create_string_utf8(env, "Failed to queue codec capability probe", NAPI_AUTO_LENGTH, &msg);
        napi_create_error(env, nullptr, msg, &err);
        napi_reject_deferred(env, work->deferred, err);
        delete work;
        return promise;
    }
    return promise;
}
}
