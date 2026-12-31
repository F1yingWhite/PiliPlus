import 'dart:async';
import 'dart:ffi';

import 'package:media_kit/ffi/src/allocation.dart';
import 'package:media_kit/generated/libmpv/bindings.dart' as generated;

/// Compatibility initializer for direct libmpv FFI helpers (e.g. `MpvConvertWebp`).
///
/// On HarmonyOS, `libmpv.so` is owned inside native `libbilimpv.so` via N-API,
/// so direct Dart FFI transcode handles are unavailable. [create] returns
/// `nullptr` and dispatches a synthetic `MPV_EVENT_SHUTDOWN` callback on the
/// next microtask so callers terminate cleanly instead of hanging or crashing.
abstract final class Initializer {
  static Future<Pointer<generated.mpv_handle>> create(
    generated.MPV mpv,
    Future<void>? Function(Pointer<generated.mpv_event>) callback, {
    Map<String, String> options = const <String, String>{},
  }) async {
    scheduleMicrotask(() async {
      final ev = calloc<generated.mpv_event>();
      if (ev == nullptr) return;
      try {
        ev.ref.event_id = generated.mpv_event_id.MPV_EVENT_SHUTDOWN;
        ev.ref.error = -3;
        ev.ref.reply_userdata = 0;
        ev.ref.data = nullptr;
        await callback(ev);
      } catch (_) {
      } finally {
        calloc.free(ev);
      }
    });
    return nullptr;
  }

  static void dispose(Pointer<generated.mpv_handle> ctx) {}
}
