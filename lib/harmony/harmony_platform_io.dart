import 'dart:io' show Platform;

/// Detects OpenHarmony / HarmonyOS via `Platform.operatingSystem` without
/// referencing `Platform.isOhos` (which does not exist on upstream Dart SDKs).
bool isOhosOperatingSystem() => Platform.operatingSystem == 'ohos';
