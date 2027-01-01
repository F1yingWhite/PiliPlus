import 'dart:async';
import 'dart:math' as math;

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
    this._data,
    double uiScale = 1.0,
    this._currentPanelType = ChatBottomPanelType.none,
  }) : _uiScale = uiScale > 0 ? uiScale : 1.0;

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
        prevType: prevType,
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
  static const Duration _kHoldTimeout = Duration(milliseconds: 450);

  bool _keyboardWasVisible = false;
  bool _dismissedWhileHeld = false;
  double _heldKeyboardHeight = 0.0;
  Timer? _holdTimer;
  ChatBottomPanelType? _pendingSyncType;
  int _panelEpoch = 0;
  bool _suppressNextFocusSync = false;
  double _lastScaledInset = 0.0;

  void _bumpPanelEpoch() {
    _panelEpoch++;
    _pendingSyncType = null;
  }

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
      _bumpPanelEpoch();
      _suppressNextFocusSync = false;
      _clearHeldKeyboardHeight();
      oldWidget.controller._detach(this);
      widget.controller._attach(this);
    }
    if (!identical(oldWidget.inputFocusNode, widget.inputFocusNode)) {
      _suppressNextFocusSync = false;
      oldWidget.inputFocusNode.removeListener(_onFocusChanged);
      widget.inputFocusNode.addListener(_onFocusChanged);
    }
  }

  @override
  void dispose() {
    _clearHeldKeyboardHeight();
    widget.inputFocusNode.removeListener(_onFocusChanged);
    widget.controller._detach(this);
    super.dispose();
  }

  void _holdKeyboardHeight() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _dismissedWhileHeld = false;
    final cachedHeight = widget.controller.keyboardHeight;
    if (cachedHeight <= 0) {
      _heldKeyboardHeight = 0.0;
      return;
    }
    _heldKeyboardHeight = cachedHeight;
    _holdTimer = Timer(_kHoldTimeout, () {
      _holdTimer = null;
      if (!mounted || _heldKeyboardHeight <= 0) return;
      final shouldSyncNone =
          _lastScaledInset <= 0 &&
          (_dismissedWhileHeld || !widget.inputFocusNode.hasFocus) &&
          widget.controller.currentPanelType == ChatBottomPanelType.keyboard;
      _heldKeyboardHeight = 0.0;
      _dismissedWhileHeld = false;
      if (shouldSyncNone) {
        _schedulePanelSync(ChatBottomPanelType.none);
      }
      setState(() {});
    });
  }

  void _clearHeldKeyboardHeight() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _heldKeyboardHeight = 0.0;
    _dismissedWhileHeld = false;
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
    final shouldHide =
        widget.inputFocusNode.hasFocus ||
        _keyboardWasVisible ||
        _lastScaledInset > 0;
    if (widget.inputFocusNode.hasFocus) {
      widget.inputFocusNode.unfocus();
    }
    if (!shouldHide) return;
    try {
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    } catch (_) {}
  }

  void _onFocusChanged() {
    if (!mounted) return;
    if (_suppressNextFocusSync) {
      _suppressNextFocusSync = false;
      if (widget.inputFocusNode.hasFocus) {
        return;
      }
    }
    if (widget.inputFocusNode.hasFocus &&
        widget.controller.currentPanelType != ChatBottomPanelType.keyboard) {
      _bumpPanelEpoch();
      final prevType = widget.controller.currentPanelType;
      if (prevType == ChatBottomPanelType.other) {
        _holdKeyboardHeight();
      } else {
        _clearHeldKeyboardHeight();
      }
      widget.controller._currentPanelType = ChatBottomPanelType.keyboard;
      widget.controller._data = null;
      widget.controller._keepKeyboardHeight = false;
      widget.onPanelTypeChange?.call(ChatBottomPanelType.keyboard, null);
      setState(() {});
    }
  }

  void _onControllerUpdatePanelType({
    required ChatBottomPanelType prevType,
    required ChatBottomPanelType type,
    required T? data,
    required bool changed,
    required ChatBottomHandleFocus forceHandleFocus,
  }) {
    if (!mounted) return;
    _bumpPanelEpoch();
    _suppressNextFocusSync = false;

    final willShowKeyboard = switch (forceHandleFocus) {
      ChatBottomHandleFocus.requestFocus => true,
      ChatBottomHandleFocus.unfocus => false,
      ChatBottomHandleFocus.none => type == ChatBottomPanelType.keyboard,
    };

    if (willShowKeyboard) {
      if (type == ChatBottomPanelType.keyboard) {
        if (prevType == ChatBottomPanelType.other) {
          _holdKeyboardHeight();
        } else if (prevType == ChatBottomPanelType.none) {
          _clearHeldKeyboardHeight();
        }
      } else {
        _clearHeldKeyboardHeight();
        if (forceHandleFocus == ChatBottomHandleFocus.requestFocus &&
            !widget.inputFocusNode.hasFocus) {
          _suppressNextFocusSync = true;
        }
      }
      _showKeyboard();
    } else {
      _clearHeldKeyboardHeight();
      _hideKeyboard();
    }

    if (changed) {
      widget.onPanelTypeChange?.call(type, data);
    }
    setState(() {});
  }

  void _schedulePanelSync(ChatBottomPanelType nextType) {
    final alreadyScheduledForEpoch = _pendingSyncType != null;
    _pendingSyncType = nextType;
    if (alreadyScheduledForEpoch) return;
    final capturedEpoch = _panelEpoch;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _panelEpoch != capturedEpoch) return;
      final targetType = _pendingSyncType;
      _pendingSyncType = null;
      if (targetType == null) return;
      if (widget.controller.currentPanelType == targetType) return;
      if (targetType != ChatBottomPanelType.keyboard) {
        _clearHeldKeyboardHeight();
      }
      widget.controller._currentPanelType = targetType;
      if (targetType == ChatBottomPanelType.keyboard ||
          targetType == ChatBottomPanelType.none) {
        widget.controller._data = null;
      }
      widget.controller._keepKeyboardHeight = false;
      widget.onPanelTypeChange?.call(targetType, null);
      setState(() {});
    });
  }

  Widget _buildKeyboardBox(double rawHeight) {
    double height = rawHeight;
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
  }

  @override
  Widget build(BuildContext context) {
    final rawInset = MediaQuery.viewInsetsOf(context).bottom;
    final scaledInset = rawInset > 0 ? rawInset : 0.0;

    if (scaledInset > 0) {
      _dismissedWhileHeld = false;
      if (_heldKeyboardHeight > 0 &&
          scaledInset >= _heldKeyboardHeight - 1.0) {
        _clearHeldKeyboardHeight();
      }
      if (_heldKeyboardHeight <= 0 && scaledInset >= _lastScaledInset) {
        widget.controller.updateKeyboardHeight(scaledInset);
      }
      _keyboardWasVisible = true;
      if (widget.inputFocusNode.hasFocus &&
          scaledInset > _lastScaledInset &&
          widget.controller.currentPanelType != ChatBottomPanelType.keyboard) {
        _schedulePanelSync(ChatBottomPanelType.keyboard);
      }
    } else if (_keyboardWasVisible) {
      _keyboardWasVisible = false;
      if (widget.controller.currentPanelType == ChatBottomPanelType.keyboard) {
        if (_heldKeyboardHeight <= 0) {
          _schedulePanelSync(ChatBottomPanelType.none);
        } else {
          _dismissedWhileHeld = true;
        }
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
        final safeBottom =
            widget.safeAreaBottom ?? MediaQuery.viewPaddingOf(context).bottom;
        if (scaledInset > 0 && widget.inputFocusNode.hasFocus) {
          return _buildKeyboardBox(math.max(scaledInset, safeBottom));
        }
        if (safeBottom <= 0) {
          return const SizedBox.shrink();
        }
        return ColoredBox(
          color: widget.panelBgColor,
          child: SizedBox(width: double.infinity, height: safeBottom),
        );
      case ChatBottomPanelType.keyboard:
        final safeBottom =
            widget.safeAreaBottom ?? MediaQuery.viewPaddingOf(context).bottom;
        final rawHeight = _heldKeyboardHeight > 0
            ? math.max(scaledInset, _heldKeyboardHeight)
            : scaledInset;
        return _buildKeyboardBox(math.max(rawHeight, safeBottom));
      case ChatBottomPanelType.other:
        final child =
            widget.otherPanelWidget?.call(widget.controller.data) ??
            const SizedBox.shrink();
        return ColoredBox(color: widget.panelBgColor, child: child);
    }
  }
}
