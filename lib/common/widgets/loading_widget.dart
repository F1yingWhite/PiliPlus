import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LoadingWidget extends StatelessWidget {
  const LoadingWidget({
    super.key,
    this.msg = 'loading...',
    required this.progress,
  });

  ///loading msg
  final String msg;
  final RxDouble progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onSurfaceVariant = theme.colorScheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 20),
      decoration: BoxDecoration(
        color: theme.dialogTheme.backgroundColor,
        borderRadius: const BorderRadius.all(Radius.circular(15)),
        border: theme.colorScheme.surface == Colors.black
            ? Border.all(
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.22),
                width: 0.6,
              )
            : null,
      ),
      child: Column(
        spacing: 20,
        mainAxisSize: MainAxisSize.min,
        children: [
          //loading animation
          SizedBox.square(
            dimension: 40,
            child: RepaintBoundary(
              child: Obx(
                () => CircularProgressIndicator(
                  color: onSurfaceVariant,
                  strokeWidth: 3,
                  value: progress.value,
                ),
              ),
            ),
          ),
          //msg
          Text(msg, style: TextStyle(color: onSurfaceVariant)),
        ],
      ),
    );
  }
}
