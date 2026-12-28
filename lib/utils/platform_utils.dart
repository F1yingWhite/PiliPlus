import 'dart:io' show Platform;

abstract final class PlatformUtils {
  @pragma("vm:platform-const")
  static final bool isOhos = Platform.operatingSystem == 'ohos';

  @pragma("vm:platform-const")
  static final bool isMobile = Platform.isAndroid || Platform.isIOS || isOhos;

  @pragma("vm:platform-const")
  static final bool isDesktop =
      Platform.isWindows || Platform.isMacOS || Platform.isLinux;

  @pragma("vm:platform-const")
  static final bool isDarwin = Platform.isIOS || Platform.isMacOS;
}
