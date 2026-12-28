// ignore_for_file: camel_case_types, constant_identifier_names, non_constant_identifier_names

import 'dart:ffi';

/// Minimal libmpv FFI binding surface required by PiliPlus's `MpvConvertWebp`.
///
/// On HarmonyOS, playback runs through `BiliPlayerPlugin.ets` (`libbilimpv.so`)
/// via MethodChannel/EventChannel rather than direct Dart FFI. These symbols
/// keep direct-FFI utilities such as `mpv_convert_webp.dart` compile-clean and
/// safe (returning error codes on `nullptr` handles without crashing).
class MPV {
  const MPV();

  int mpv_request_event(Pointer<mpv_handle> ctx, int event, int enable) =>
      ctx == nullptr ? -3 : 0;

  int mpv_request_log_messages(
    Pointer<mpv_handle> ctx,
    Pointer<Uint8> min_level,
  ) => ctx == nullptr ? -3 : 0;

  void mpv_terminate_destroy(Pointer<mpv_handle> ctx) {}

  int mpv_command(Pointer<mpv_handle> ctx, Pointer<Pointer<Uint8>> args) =>
      ctx == nullptr ? -3 : 0;

  int mpv_observe_property(
    Pointer<mpv_handle> ctx,
    int reply_userdata,
    Pointer<Uint8> name,
    int format,
  ) => ctx == nullptr ? -3 : 0;

  int mpv_set_option_string(
    Pointer<mpv_handle> ctx,
    Pointer<Uint8> name,
    Pointer<Uint8> data,
  ) => ctx == nullptr ? -3 : 0;

  int mpv_set_property_string(
    Pointer<mpv_handle> ctx,
    Pointer<Uint8> name,
    Pointer<Uint8> data,
  ) => ctx == nullptr ? -3 : 0;
}

final class mpv_handle extends Opaque {}

final class mpv_event extends Struct {
  @Int32()
  external int event_id;

  @Int32()
  external int error;

  @Uint64()
  external int reply_userdata;

  external Pointer<Void> data;
}

final class mpv_event_property extends Struct {
  external Pointer<Uint8> name;

  @Int32()
  external int format;

  external Pointer<Void> data;
}

final class mpv_event_log_message extends Struct {
  external Pointer<Uint8> prefix;

  external Pointer<Uint8> level;

  external Pointer<Uint8> text;

  @Int32()
  external int log_level;
}

abstract class mpv_event_id {
  static const int MPV_EVENT_NONE = 0;
  static const int MPV_EVENT_SHUTDOWN = 1;
  static const int MPV_EVENT_LOG_MESSAGE = 2;
  static const int MPV_EVENT_GET_PROPERTY_REPLY = 3;
  static const int MPV_EVENT_SET_PROPERTY_REPLY = 4;
  static const int MPV_EVENT_COMMAND_REPLY = 5;
  static const int MPV_EVENT_START_FILE = 6;
  static const int MPV_EVENT_END_FILE = 7;
  static const int MPV_EVENT_FILE_LOADED = 8;
  static const int MPV_EVENT_CLIENT_MESSAGE = 16;
  static const int MPV_EVENT_VIDEO_RECONFIG = 17;
  static const int MPV_EVENT_AUDIO_RECONFIG = 18;
  static const int MPV_EVENT_SEEK = 20;
  static const int MPV_EVENT_PLAYBACK_RESTART = 21;
  static const int MPV_EVENT_PROPERTY_CHANGE = 22;
  static const int MPV_EVENT_QUEUE_OVERFLOW = 24;
  static const int MPV_EVENT_HOOK = 25;
}

abstract class mpv_format {
  static const int MPV_FORMAT_NONE = 0;
  static const int MPV_FORMAT_STRING = 1;
  static const int MPV_FORMAT_OSD_STRING = 2;
  static const int MPV_FORMAT_FLAG = 3;
  static const int MPV_FORMAT_INT64 = 4;
  static const int MPV_FORMAT_DOUBLE = 5;
  static const int MPV_FORMAT_NODE = 6;
  static const int MPV_FORMAT_NODE_ARRAY = 7;
  static const int MPV_FORMAT_NODE_MAP = 8;
  static const int MPV_FORMAT_BYTE_ARRAY = 9;
}
