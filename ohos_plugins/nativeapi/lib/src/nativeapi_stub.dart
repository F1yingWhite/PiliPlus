/// Pure-Dart no-op stub for `package:nativeapi/nativeapi.dart` on HarmonyOS.
///
/// Upstream `nativeapi` pulls in `cnativeapi`, whose `hook/build.dart` uses
/// `native_toolchain_c` and rejects the `ohos` target OS. All PiliPlus calls
/// into `nativeapi` are guarded behind `PlatformUtils.isDesktop`, so a clean
/// pure-Dart API stub keeps compilation clean without invoking native hooks.

class Size {
  const Size({this.width = 0.0, this.height = 0.0});

  final double width;
  final double height;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Size && width == other.width && height == other.height;

  @override
  int get hashCode => Object.hash(width, height);

  @override
  String toString() => 'Size(width: $width, height: $height)';
}

class Point {
  const Point({this.x = 0.0, this.y = 0.0});

  final double x;
  final double y;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is Point && x == other.x && y == other.y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Point(x: $x, y: $y)';
}

class Rectangle {
  const Rectangle({
    this.x = 0.0,
    this.y = 0.0,
    this.width = 0.0,
    this.height = 0.0,
  });

  final double x;
  final double y;
  final double width;
  final double height;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Rectangle &&
          x == other.x &&
          y == other.y &&
          width == other.width &&
          height == other.height;

  @override
  int get hashCode => Object.hash(x, y, width, height);

  @override
  String toString() =>
      'Rectangle(x: $x, y: $y, width: $width, height: $height)';
}

class Color {
  const Color({this.red = 0, this.green = 0, this.blue = 0, this.alpha = 255});

  final int red;
  final int green;
  final int blue;
  final int alpha;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Color &&
          red == other.red &&
          green == other.green &&
          blue == other.blue &&
          alpha == other.alpha;

  @override
  int get hashCode => Object.hash(red, green, blue, alpha);
}

enum Brightness { light, dark, system }

class Application {
  const Application._();

  static const Application instance = Application._();

  void setBrightness(Brightness brightness) {}
}

class Display {
  const Display({
    this.id = '',
    this.name = '',
    this.position = const Point(),
    this.size = const Size(),
    this.workArea = const Rectangle(),
    this.scaleFactor = 1.0,
  });

  final String id;
  final String name;
  final Point position;
  final Size size;
  final Rectangle workArea;
  final double scaleFactor;
}

sealed class DisplayEvent {
  const DisplayEvent();
}

final class DisplayAddedEvent extends DisplayEvent {
  const DisplayAddedEvent(this.display);
  final Display display;
}

final class DisplayRemovedEvent extends DisplayEvent {
  const DisplayRemovedEvent(this.display);
  final Display display;
}

final class DisplayChangedEvent extends DisplayEvent {
  const DisplayChangedEvent(this.display);
  final Display display;
}

class DisplayManager {
  const DisplayManager._();

  static const DisplayManager instance = DisplayManager._();

  List<Display> getAll() => const <Display>[];

  Display? getPrimary() => null;

  Point getCursorPosition() => const Point();

  int addListener(void Function(DisplayEvent event) listener) => 0;

  void removeListener(int id) {}
}

enum TitleBarStyle { normal, hidden }

class WindowCloseRequest {
  const WindowCloseRequest();

  void cancel() {}

  void proceed() {}
}

sealed class WindowEvent {
  const WindowEvent();
}

final class WindowFocusedEvent extends WindowEvent {
  const WindowFocusedEvent();
}

final class WindowBlurredEvent extends WindowEvent {
  const WindowBlurredEvent();
}

final class WindowMinimizedEvent extends WindowEvent {
  const WindowMinimizedEvent();
}

final class WindowMaximizedEvent extends WindowEvent {
  const WindowMaximizedEvent();
}

final class WindowRestoredEvent extends WindowEvent {
  const WindowRestoredEvent();
}

final class WindowMovedEvent extends WindowEvent {
  const WindowMovedEvent();
}

final class WindowResizedEvent extends WindowEvent {
  const WindowResizedEvent();
}

final class WindowCreatedEvent extends WindowEvent {
  const WindowCreatedEvent();
}

final class WindowClosedEvent extends WindowEvent {
  const WindowClosedEvent();
}

final class WindowEnteredFullScreenEvent extends WindowEvent {
  const WindowEnteredFullScreenEvent();
}

final class WindowExitedFullScreenEvent extends WindowEvent {
  const WindowExitedFullScreenEvent();
}

final class WindowCloseRequestedEvent extends WindowEvent {
  const WindowCloseRequestedEvent({this.request = const WindowCloseRequest()});

  final WindowCloseRequest request;
}

final class WindowPropertyChangedEvent extends WindowEvent {
  const WindowPropertyChangedEvent();
}

final class WindowOcclusionChangedEvent extends WindowEvent {
  const WindowOcclusionChangedEvent();
}

final class WindowDockedEvent extends WindowEvent {
  const WindowDockedEvent();
}

final class WindowUndockedEvent extends WindowEvent {
  const WindowUndockedEvent();
}

final class WindowScaleFactorChangedEvent extends WindowEvent {
  const WindowScaleFactorChangedEvent();
}

final class WindowDismissRequestedEvent extends WindowEvent {
  const WindowDismissRequestedEvent();
}

final class WindowModifiersChangedEvent extends WindowEvent {
  const WindowModifiersChangedEvent();
}

class Window {
  Window();

  bool isMaximized = false;
  bool isFullScreen = false;
  bool isVisible = false;
  bool isAlwaysOnTop = false;
  bool isWindowControlButtonsVisible = true;
  bool isVisibleInTaskbar = true;
  double opacity = 1.0;
  double aspectRatio = 0.0;
  String title = '';
  TitleBarStyle titleBarStyle = TitleBarStyle.normal;
  Point position = const Point();
  Size size = const Size();
  Size contentSize = const Size();
  Size minimumSize = const Size();
  Rectangle bounds = const Rectangle();

  int addListener(void Function(WindowEvent event) listener) => 0;

  void removeListener(int id) {}

  void setContentUnderTitleBar(bool value) {}

  void setSize(Size size, [bool animate = false]) {
    this.size = size;
  }

  void maximize() {
    isMaximized = true;
  }

  void minimize() {}

  void restore() {
    isMaximized = false;
  }

  void show() {
    isVisible = true;
  }

  void hide() {
    isVisible = false;
  }

  void focus() {}

  void startDragging() {}

  void close() {}

  void dispose() {}
}

class WindowManager {
  const WindowManager._();

  static const WindowManager instance = WindowManager._();

  Window? getCurrent() => null;

  List<Window> getAll() => const <Window>[];
}

class Image {
  const Image();

  static Image? fromFile(String path) => null;

  static Image? fromBase64(String base64) => null;

  Size get size => const Size();

  void dispose() {}
}

enum ContextMenuTrigger { clicked, rightClicked, doubleClicked, none }

enum MenuItemType { normal, checkbox, radio, submenu, separator }

sealed class MenuEvent {
  const MenuEvent();
}

final class MenuItemClickedEvent extends MenuEvent {
  const MenuItemClickedEvent();
}

final class MenuOpenedEvent extends MenuEvent {
  const MenuOpenedEvent();
}

final class MenuClosedEvent extends MenuEvent {
  const MenuClosedEvent();
}

class MenuItem {
  MenuItem();

  static MenuItem? createWithLabelAndType(String label, MenuItemType type) =>
      null;

  int addListener(void Function(MenuEvent event) listener) => 0;

  void removeListener(int id) {}

  void dispose() {}
}

class Menu {
  Menu();

  static Menu? create() => null;

  void addItem(MenuItem item) {}

  void addSeparator() {}

  void dispose() {}
}

sealed class TrayIconEvent {
  const TrayIconEvent();
}

final class TrayIconClickedEvent extends TrayIconEvent {
  const TrayIconClickedEvent();
}

final class TrayIconRightClickedEvent extends TrayIconEvent {
  const TrayIconRightClickedEvent();
}

final class TrayIconDoubleClickedEvent extends TrayIconEvent {
  const TrayIconDoubleClickedEvent();
}

class TrayIcon {
  TrayIcon();

  static TrayIcon? create() => null;

  Image? icon;

  int addListener(void Function(TrayIconEvent event) listener) => 0;

  void removeListener(int id) {}

  void setTooltip(String tooltip) {}

  void setContextMenu(Menu? menu) {}

  void setVisible(bool visible) {}

  void setContextMenuTrigger(ContextMenuTrigger trigger) {}

  void openContextMenu() {}

  void dispose() {}
}
