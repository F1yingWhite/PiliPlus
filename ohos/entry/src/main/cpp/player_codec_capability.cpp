#include "player_codec_capability.h"

#include <mpv/client.h>
#include <multimedia/player_framework/native_avcapability.h>
#include <algorithm>
#include <array>
#include <cstring>
#include <mutex>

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

const DecoderSupport &BundledDecoders()
{
    static DecoderSupport support;
    static std::once_flag once;
    std::call_once(once, [] {
        // Only enumerate this bundled core: no file, decoder, Surface, audio
        // device, or network is opened by this short-lived query client.
        mpv_handle *probe = mpv_create();
        if (!probe) return;
        mpv_set_option_string(probe, "config", "no");
        mpv_set_option_string(probe, "terminal", "no");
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
                            support.software[c] = true;
                            if (std::strstr(MapText(item, "driver"), "ohcodec")) support.ohcodec[c] = true;
                        }
                    }
                    support.ready = true;
                }
                mpv_free_node_contents(&list);
            }
        }
        mpv_terminate_destroy(probe);
    });
    return support;
}

void Boolean(napi_env env, napi_value target, const char *name, bool value)
{
    napi_value boolean;
    napi_get_boolean(env, value, &boolean);
    napi_set_named_property(env, target, name, boolean);
}
}

napi_value CodecCapabilities(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    std::array<int32_t, 3> dimensions{1920, 1080, 30};
    for (size_t i = 0; i < std::min(argc, dimensions.size()); ++i) {
        if (napi_get_value_int32(env, args[i], &dimensions[i]) != napi_ok || dimensions[i] <= 0 ||
            dimensions[i] > (i == 2 ? 1000 : 16384)) {
            napi_throw_range_error(env, nullptr, "Invalid video capability dimensions");
            return nullptr;
        }
    }
    const DecoderSupport &support = BundledDecoders();
    napi_value result;
    napi_create_object(env, &result);
    Boolean(env, result, "ready", support.ready);
    constexpr std::array<const char *, 3> names{"avc", "hevc", "av1"};
    constexpr std::array<const char *, 3> hardwareNames{"avcHardware", "hevcHardware", "av1Hardware"};
    constexpr std::array<const char *, 3> mimes{"video/avc", "video/hevc", "video/av01"};
    for (size_t i = 0; i < names.size(); ++i) {
        Boolean(env, result, names[i], support.software[i]);
        OH_AVCapability *capability = support.ohcodec[i] ?
            OH_AVCodec_GetCapabilityByCategory(mimes[i], false, HARDWARE) : nullptr;
        const bool hardware = capability && OH_AVCapability_IsHardware(capability) &&
            OH_AVCapability_AreVideoSizeAndFrameRateSupported(capability,
                dimensions[0], dimensions[1], dimensions[2]);
        Boolean(env, result, hardwareNames[i], hardware);
    }
    return result;
}
}
