import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:material_ui/material_ui.dart';

class CustomToast extends StatelessWidget {
  const CustomToast(this.msg, {super.key});

  final String msg;

  static double toastOpacity = Pref.defaultToastOp;

  @override
  Widget build(BuildContext context) {
    final colorScheme = ColorScheme.of(context);
    return ViewSafeArea.bottom(
      minBottom: 30,
      child: Semantics(
        liveRegion: true,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 24),
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const .symmetric(horizontal: 17, vertical: 10),
          decoration: BoxDecoration(
            color: colorScheme.primaryContainer.withValues(alpha: toastOpacity),
            borderRadius: const .all(.circular(20)),
          ),
          child: Text(
            msg,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onPrimaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

class LoadingWidget extends StatelessWidget {
  const LoadingWidget(this.msg, {super.key});

  ///loading msg
  final String msg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final onSurfaceVariant = colorScheme.onSurfaceVariant;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const .symmetric(horizontal: 30, vertical: 20),
        decoration: BoxDecoration(
          color:
              theme.dialogTheme.backgroundColor ??
              colorScheme.surfaceContainerHigh,
          borderRadius: const .all(.circular(15)),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.2),
            width: 0.5,
          ),
        ),
        child: Column(
          spacing: 20,
          mainAxisSize: .min,
          children: [
            //loading animation
            RepaintBoundary(
              child: CircularProgressIndicator(
                semanticsLabel: msg,
                strokeWidth: 3,
                valueColor: AlwaysStoppedAnimation(onSurfaceVariant),
              ),
            ),
            //msg
            Text(
              msg,
              textAlign: TextAlign.center,
              style: TextStyle(color: onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class NotifyWarning extends StatelessWidget {
  const NotifyWarning(this.msg, {super.key});

  final String msg;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final onSurfaceVariant = colorScheme.onSurfaceVariant;
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          borderRadius: const .all(.circular(8)),
          color:
              theme.dialogTheme.backgroundColor ??
              colorScheme.surfaceContainerHigh,
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.2),
            width: 0.5,
          ),
        ),
        padding: const .symmetric(horizontal: 20, vertical: 10),
        child: Column(
          spacing: 5,
          mainAxisSize: .min,
          children: [
            Icon(
              Icons.warning_amber_rounded,
              size: 22,
              color: onSurfaceVariant,
            ),
            Text(
              msg,
              textAlign: TextAlign.center,
              style: TextStyle(color: onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
