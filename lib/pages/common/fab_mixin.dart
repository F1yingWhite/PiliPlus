import 'package:material_ui/material_ui.dart';

mixin BaseFabMixin<T extends StatefulWidget> on State<T>, TickerProvider {
  late bool _isFabVisible = true;
  CurvedAnimation? _fabCurvedAnimation;
  AnimationController get fabAnimationCtr;
  Animation<Offset> get fabAnimation;

  static final _fabOffsetTween = Tween<Offset>(
    begin: Offset.zero,
    end: const Offset(0.0, 1.0),
  );

  AnimationController _initController() {
    return AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      reverseDuration: const Duration(milliseconds: 180),
    );
  }

  Animation<Offset> _initAnimation() {
    _fabCurvedAnimation?.dispose();
    final curved = _fabCurvedAnimation = CurvedAnimation(
      parent: fabAnimationCtr,
      curve: Curves.easeInCubic,
      reverseCurve: Curves.easeOutCubic,
    );
    return curved.drive(_fabOffsetTween);
  }

  void _disposeCurvedAnimation() {
    _fabCurvedAnimation?.dispose();
    _fabCurvedAnimation = null;
  }

  void showFab() {
    if (!_isFabVisible) {
      _isFabVisible = true;
      fabAnimationCtr.reverse();
    }
  }

  void hideFab() {
    if (_isFabVisible) {
      _isFabVisible = false;
      fabAnimationCtr.forward();
    }
  }

  Widget fabAnimWrapper({required Widget child}) {
    return NotificationListener<UserScrollNotification>(
      onNotification: onNotification,
      child: child,
    );
  }

  bool onNotification(UserScrollNotification notification) {
    switch (notification.direction) {
      case .forward:
        showFab();
      case .reverse:
        hideFab();
      default:
    }
    return false;
  }
}

mixin FabMixin<T extends StatefulWidget> on BaseFabMixin<T> {
  @override
  late final AnimationController fabAnimationCtr;
  @override
  late final Animation<Offset> fabAnimation;

  @override
  void initState() {
    super.initState();
    fabAnimationCtr = _initController();
    fabAnimation = _initAnimation();
  }

  @override
  void dispose() {
    _disposeCurvedAnimation();
    fabAnimationCtr.dispose();
    super.dispose();
  }
}

mixin LazyFabMixin<T extends StatefulWidget> on BaseFabMixin<T> {
  AnimationController? _fabAnimationCtr;
  Animation<Offset>? _fabAnimation;

  @override
  AnimationController get fabAnimationCtr =>
      _fabAnimationCtr ??= _initController();
  @override
  Animation<Offset> get fabAnimation => _fabAnimation ??= _initAnimation();

  @override
  void dispose() {
    _disposeCurvedAnimation();
    _fabAnimationCtr?.dispose();
    super.dispose();
  }
}
