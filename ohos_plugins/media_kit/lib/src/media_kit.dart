/// Entry point for initializing the HarmonyOS `media_kit` bridge.
///
/// On HarmonyOS, `libmpv.so` and `libbilimpv.so` are loaded natively by
/// `BiliPlayerPlugin.ets` on the `com.piliplus.harmony/player` channel.
abstract final class MediaKit {
  static bool _initialized = false;

  static bool get initialized => _initialized;

  /// Marks `media_kit` as initialized. Safe to call multiple times.
  static void ensureInitialized({String? libmpv}) {
    _initialized = true;
  }
}
