import 'dart:async';

import 'package:material_ui/material_ui.dart';

class BackwardSeekIndicator extends StatefulWidget {
  final ValueChanged<Duration> onSubmitted;
  final Duration duration;

  const BackwardSeekIndicator({
    super.key,
    required this.onSubmitted,
    required this.duration,
  });

  @override
  State<BackwardSeekIndicator> createState() => BackwardSeekIndicatorState();
}

class BackwardSeekIndicatorState extends State<BackwardSeekIndicator>
    with SingleTickerProviderStateMixin {
  static const _arcRadius = BorderRadius.horizontal(
    right: Radius.circular(160),
  );

  late Duration duration;
  late final AnimationController _animCtr;
  late final CurvedAnimation _fadeAnim;
  late final Animation<double> _scaleAnim;

  Timer? timer;
  bool _isDismissing = false;

  @override
  void initState() {
    super.initState();
    duration = widget.duration;
    _animCtr = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
      reverseDuration: const Duration(milliseconds: 160),
    );
    _fadeAnim = CurvedAnimation(
      parent: _animCtr,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    _scaleAnim = Tween<double>(begin: 0.90, end: 1.0).animate(_fadeAnim);
    _animCtr.forward();
    _scheduleDismiss();
  }

  void _scheduleDismiss() {
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 450), _dismiss);
  }

  Future<void> _dismiss() async {
    if (!mounted || _isDismissing) return;
    _isDismissing = true;
    await _animCtr.reverse();
    if (mounted && _isDismissing) {
      widget.onSubmitted(duration);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    timer = null;
    _fadeAnim.dispose();
    _animCtr.dispose();
    super.dispose();
  }

  void increment() {
    if (_isDismissing) {
      _isDismissing = false;
      _animCtr.forward();
    }
    _scheduleDismiss();
    setState(() {
      duration += widget.duration;
    });
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: ScaleTransition(
        scale: _scaleAnim,
        alignment: Alignment.centerLeft,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: _arcRadius,
            splashColor: const Color(0x44FFFFFF),
            onTap: increment,
            child: Container(
              decoration: const BoxDecoration(
                borderRadius: _arcRadius,
                gradient: LinearGradient(
                  colors: [
                    Color(0x55141416),
                    Color(0x1A141416),
                  ],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
              ),
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xCC141416),
                  borderRadius: const BorderRadius.all(Radius.circular(20)),
                  border: Border.all(
                    color: const Color(0x24FFFFFF),
                    width: 0.8,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.fast_rewind_rounded,
                      size: 24.0,
                      color: Colors.white,
                    ),
                    const SizedBox(height: 4.0),
                    Text(
                      '快退${duration.inSeconds}秒',
                      style: const TextStyle(
                        fontSize: 12.0,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
