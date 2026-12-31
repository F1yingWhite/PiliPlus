import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

Widget selectMask(
  ColorScheme colorScheme,
  bool checked, {
  BorderRadiusGeometry borderRadius = Style.mdRadius,
}) {
  return AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: borderRadius,
      color: Colors.black.withValues(alpha: checked ? 0.6 : 0.0),
    ),
    child: AnimatedScale(
      scale: checked ? 1 : 0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeInOut,
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: colorScheme.surface.withValues(alpha: 0.8),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.done_all_outlined,
          color: colorScheme.primary,
          semanticLabel: '取消选择',
        ),
      ),
    ),
  );
}
