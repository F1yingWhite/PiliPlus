import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:material_ui/material_ui.dart';

class AppBarAni extends StatefulWidget {
  const AppBarAni({
    super.key,
    required this.child,
    required this.toolbarAnimCtr,
    required this.isTop,
    required this.isFullScreen,
    required this.removeSafeArea,
  });

  final Widget child;
  final AnimationController toolbarAnimCtr;
  final bool isTop;
  final bool isFullScreen;
  final bool removeSafeArea;

  @override
  State<AppBarAni> createState() => _AppBarAniState();
}

class _AppBarAniState extends State<AppBarAni> {
  static final Tween<Offset> _topTween = Tween<Offset>(
    begin: const Offset(0.0, -1.0),
    end: Offset.zero,
  );

  static const _topDecoration = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: <Color>[
      Colors.transparent,
      Color(0x88000000),
      Color(0xD9000000),
    ],
    stops: <double>[0.0, 0.55, 1.0],
  );

  static final Tween<Offset> _bottomTween = Tween<Offset>(
    begin: const Offset(0, 1.2),
    end: Offset.zero,
  );

  static const _bottomDecoration = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[
      Colors.transparent,
      Color(0x88000000),
      Color(0xD9000000),
    ],
    stops: <double>[0.0, 0.55, 1.0],
  );

  late CurvedAnimation _curvedAnim;
  late Animation<Offset> _slideAnim;
  late bool _isDismissed;

  void _onAnimStatusChanged(AnimationStatus status) {
    final dismissed = status == AnimationStatus.dismissed;
    if (dismissed != _isDismissed && mounted) {
      setState(() => _isDismissed = dismissed);
    }
  }

  void _initAnimations() {
    _isDismissed = widget.toolbarAnimCtr.status == AnimationStatus.dismissed;
    widget.toolbarAnimCtr.addStatusListener(_onAnimStatusChanged);
    _curvedAnim = CurvedAnimation(
      parent: widget.toolbarAnimCtr,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _slideAnim = _curvedAnim.drive(widget.isTop ? _topTween : _bottomTween);
  }

  @override
  void initState() {
    super.initState();
    _initAnimations();
  }

  @override
  void didUpdateWidget(covariant AppBarAni oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.toolbarAnimCtr != widget.toolbarAnimCtr) {
      oldWidget.toolbarAnimCtr.removeStatusListener(_onAnimStatusChanged);
      _curvedAnim.dispose();
      _initAnimations();
    } else if (oldWidget.isTop != widget.isTop) {
      _slideAnim = _curvedAnim.drive(widget.isTop ? _topTween : _bottomTween);
    }
  }

  @override
  void dispose() {
    widget.toolbarAnimCtr.removeStatusListener(_onAnimStatusChanged);
    _curvedAnim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      excluding: _isDismissed,
      child: IgnorePointer(
        ignoring: _isDismissed,
        child: SlideTransition(
          position: _slideAnim,
          child: FadeTransition(
            opacity: _curvedAnim,
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: widget.isTop ? _topDecoration : _bottomDecoration,
                ),
                child: widget.removeSafeArea
                    ? widget.child
                    : ViewSafeArea.only(
                        left: widget.isFullScreen,
                        right: widget.isFullScreen,
                        top: widget.isFullScreen && widget.isTop,
                        bottom: widget.isFullScreen && !widget.isTop,
                        child: widget.child,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
