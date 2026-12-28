import 'package:nativeapi/nativeapi.dart';

export 'package:nativeapi/nativeapi.dart'
    show
        ContextMenuTrigger,
        Image,
        Menu,
        MenuClosedEvent,
        MenuEvent,
        MenuItem,
        MenuItemClickedEvent,
        MenuItemType,
        MenuOpenedEvent,
        TrayIcon,
        TrayIconClickedEvent,
        TrayIconDoubleClickedEvent,
        TrayIconEvent,
        TrayIconRightClickedEvent;

abstract final class ImageAsset {
  static Image? fromAsset(String assetPath) => null;
}
