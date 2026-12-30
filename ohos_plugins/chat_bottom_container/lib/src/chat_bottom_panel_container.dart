import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Active bottom panel mode managed by [ChatBottomPanelContainer].
///
/// Note: Intentionally named `ChatBottomPanelType` (without exporting a
/// conflicting `PanelType` symbol) to match upstream `chat_bottom_container`
/// and avoid colliding with host app panel enums.
enum ChatBottomPanelType { none, keyboard, other }

/// Optional focus override passed to
/// [ChatBottomPanelContainerController.updatePanelType].
enum ChatBottomHandleFocus { none, requestFocus, unfocus }

typedef ChatBottomOtherPanelWidgetBuilder<T> = Widget? Function(T? data);
typedef ChatBottomPanelTypeChangeCallback<T> = void Function(
  ChatBottomPanelType panelType,
  T? data,
);
typedef ChatBottomChangeKeyboardHeight = double Function(double keyboardHeight);
typedef ChatBottomCustomPanelContainer<T> = Widget Function(
  ChatBottomPanelType panelType,
  T? data,
);

/// Controller coordinating keyboard and custom bottom panels (emoji / more)
/// inside [ChatBottomPanelContainer].
class ChatBottomPanelContainerController<T> {
  ChatBottomPanelContainerController({
    T? data,
    double uiScale = 1.0,
    ChatBottomPanelType currentPanelType = ChatBottomPanelType.none,
  }) : _data = data,
       _uiScale = uiScale > 0 ? uiScale : 1.0,
       _currentPanelType = currentPanelType;

  ChatBottomPanelType _currentPanelType;
  T? _data;
  final double _uiScale;
  double _keyboardHeight = 0.0;
  bool _keepKeyboardHeight = false;

  _ChatBottomPanelContainerState<T>? _state;

  /// Current active bottom panel mode.
  ChatBottomPanelType get currentPanelType => _currentPanelType;

  /// Associated host-defined panel payload (e.g. `PanelType.emoji`).
  T? get data => _data;

  /// UI scale factor applied by host `ScaledWidgetsFlutterBinding` (if any).
  double get uiScale => _uiScale;

  /// Last observed soft keyboard height in scaled logical pixels (`0.0` until
  /// the keyboard has appeared at least once).
  double get keyboardHeight => _keyboardHeight;

  /// Whether keyboard height is currently retained while switching panels.
  bool get keepKeyboardHeight => _keepKeyboardHeight;

  void _attach(_ChatBottomPanelContainerState<T> state) {
    _state = state;
  }

  void _detach(_ChatBottomPanelContainerState<T> state) {
    if (identical(_state, state)) {
      _state = null;
    }
  }

  /// Switches the active panel to [type] with optional custom payload [data].
  void updatePanelType(
    ChatBottomPanelType type, {
    T? data,
    ChatBottomHandleFocus forceHandleFocus = ChatBottomHandleFocus.none,
  }) {
    final prevType = _currentPanelType;
    final prevData = _data;
    _currentPanelType = type;
    if (data != null || type != ChatBottomPanelType.other) {
      _data = data;
    }
    _keepKeyboardHeight =
        type == ChatBottomPanelType.other &&
        prevType == ChatBottomPanelType.keyboard;

    final state = _state;
    if (state != null) {
      state._onControllerUpdatePanelType(
        type: type,
        data: _data,
        changed: prevType != type || prevData != _data,
        forceHandleFocus: forceHandleFocus,
      );
    }
  }

  /// Updates the cached keyboard height directly (in scaled logical pixels).
  void updateKeyboardHeight(double height) {
    if (height > 0 && height != _keyboardHeight) {
      _keyboardHeight = height;
    }
  }
}

/// HarmonyOS-compatible bottom panel container driven by
/// `MediaQuery.viewInsetsOf(context).bottom`.
class ChatBottomPanelContainer<T> extends StatefulWidget {
  const ChatBottomPanelContainer({
    super.key,
    required this.controller,
    required this.inputFocusNode,
    this.otherPanelWidget,
    this.onPanelTypeChange,
    this.changeKeyboardPanelHeight,
    this.panelBgColor = const Color(0xFFF5F5F5),
    this.safeAreaBottom,
    this.customPanelContainer,
  });

  final ChatBottomPanelContainerController<T> controller;
  final FocusNode inputFocusNode;
  final ChatBottomOtherPanelWidgetBuilder<T>? otherPanelWidget;
  final ChatBottomPanelTypeChangeCallback<T>? onPanelTypeChange;
  final ChatBottomChangeKeyboardHeight? changeKeyboardPanelHeight;
  final Color panelBgColor;
  final double? safeAreaBottom;
  final ChatBottomCustomPanelContainer<T>? customPanelContainer;

  @override
  State<ChatBottomPanelContainer<T>> createState() =>
      _ChatBottomPanelContainerState<T>();
}

class _ChatBottomPanelContainerState<T>
    extends State<ChatBottomPanelContainer<T>> {
  bool _keyboardWasVisible = false;
  bool _pendingKeyboardOpen = false;
  bool _dismissSyncScheduled = false;
  double _lastScaledInset = 0.0;

  @override
  void initState() {
    super.initState();
    widget.controller._attach(this);
    widget.inputFocusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant ChatBottomPanelContainer<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller._detach(this);
      widget.controller._attach(this);
    }
    if (!identical(oldWidget.inputFocusNode, widget.inputFocusNode)) {
      oldWidget.inputFocusNode.removeListener(_onFocusChanged);
      widget.inputFocusNode.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    widget.inputFocusNode.removeListener(_onFocusChanged);
    widget.controller._detach(this);
    super.dispose();
  }

  void _showKeyboard() {
    if (!widget.inputFocusNode.hasFocus) {
      widget.inputFocusNode.requestFocus();
    }
    try {
      SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } catch (_) {}
  }

  void _hideKeyboard() {
    if (widget.inputFocusNode.hasFocus) {
      widget.inputFocusNode.unfocus();
    }
    try {
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    } catch (_) {}
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (widget.inputFocusNode.hasFocus &&
        widget.controller.currentPanelType != ChatBottomPanelType.keyboard) {
      _pendingKeyboardOpen = true;
      widget.controller._currentPanelType = ChatBottomPanelType.keyboard;
      widget.controller._keepKeyboardHeight = false;
      widget.onPanelTypeChange?.call(ChatBottomPanelType.keyboard, null);
      setState(() {});
    }
  }

  void _onControllerUpdatePanelType({
    required ChatBottomPanelType type,
    required T? data,
    required bool changed,
    required ChatBottomHandleFocus forceHandleFocus,
  }) {
    if (!mounted) return;

    switch (forceHandleFocus) {
      case ChatBottomHandleFocus.requestFocus:
        _pendingKeyboardOpen = true;
        _showKeyboard();
      case ChatBottomHandleFocus.unfocus:
        _pendingKeyboardOpen = false;
        _hideKeyboard();
      case ChatBottomHandleFocus.none:
        switch (type) {
          case ChatBottomPanelType.keyboard:
            _pendingKeyboardOpen = true;
            _showKeyboard();
          case ChatBottomPanelType.other:
          case ChatBottomPanelType.none:
            _pendingKeyboardOpen = false;
            _hideKeyboard();
        }
    }

    if (changed) {
      widget.onPanelTypeChange?.call(type, data);
    }
    setState(() {});
  }

  void _schedulePanelSync(ChatBottomPanelType nextType) {
    if (_dismissSyncScheduled) return;
    _dismissSyncScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _dismissSyncScheduled = false;
      if (!mounted) return;
      if (widget.controller.currentPanelType == nextType) return;
      widget.controller._currentPanelType = nextType;
      widget.controller._keepKeyboardHeight = false;
      widget.onPanelTypeChange?.call(nextType, null);
      setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final rawInset = MediaQuery.viewInsetsOf(context).bottom;
    final scaledInset = rawInset > 0 ? rawInset : 0.0;

    if (scaledInset > 0) {
      if (scaledInset >= _lastScaledInset) {
        widget.controller.updateKeyboardHeight(scaledInset);
      }
      _keyboardWasVisible = true;
      _pendingKeyboardOpen = false;
      if (widget.inputFocusNode.hasFocus &&
          scaledInset > _lastScaledInset &&
          widget.controller.currentPanelType != ChatBottomPanelType.keyboard) {
        _schedulePanelSync(ChatBottomPanelType.keyboard);
      }
    } else if (_keyboardWasVisible) {
      _keyboardWasVisible = false;
      if (widget.controller.currentPanelType == ChatBottomPanelType.keyboard &&
          !_pendingKeyboardOpen) {
        _schedulePanelSync(ChatBottomPanelType.none);
      }
    }
    _lastScaledInset = scaledInset;

    final panelType = widget.controller.currentPanelType;
    final customBuilder = widget.customPanelContainer;
    if (customBuilder != null) {
      return customBuilder(panelType, widget.controller.data);
    }

    switch (panelType) {
      case ChatBottomPanelType.none:
        final bottom =
            widget.safeAreaBottom ?? MediaQuery.viewPaddingOf(context).bottom;
        if (bottom <= 0) {
          return const SizedBox.shrink();
        }
        return ColoredBox(
          color: widget.panelBgColor,
          child: SizedBox(width: double.infinity, height: bottom),
        );
      case ChatBottomPanelType.keyboard:
        double height = scaledInset > 0
            ? scaledInset
            : (_pendingKeyboardOpen ? widget.controller.keyboardHeight : 0.0);
        if (widget.changeKeyboardPanelHeight != null) {
          height = widget.changeKeyboardPanelHeight!(height);
        }
        if (height <= 0) {
          return const SizedBox.shrink();
        }
        return ColoredBox(
          color: widget.panelBgColor,
          child: SizedBox(width: double.infinity, height: height),
        );
      case ChatBottomPanelType.other:
        final child =
            widget.otherPanelWidget?.call(widget.controller.data) ??
            const SizedBox.shrink();
        return ColoredBox(color: widget.panelBgColor, child: child);
    }
  }
}
