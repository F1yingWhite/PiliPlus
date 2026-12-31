#pragma once
#include <napi/native_api.h>

namespace bilimpv {
napi_value CodecCapabilities(napi_env env, napi_callback_info info);
napi_value CodecCapabilitiesAsync(napi_env env, napi_callback_info info);
}
