import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:material_ui/material_ui.dart';

class VideoCardHSkeleton extends StatelessWidget {
  const VideoCardHSkeleton({super.key, this.skeleton = true});

  final bool skeleton;

  @override
  Widget build(BuildContext context) {
    final color = Skeleton.blockColor(ColorScheme.of(context));
    final barDecoration = BoxDecoration(
      color: color,
      borderRadius: const BorderRadius.all(Radius.circular(4)),
    );
    final child = Padding(
      padding: const .symmetric(horizontal: Style.safeSpace, vertical: 5),
      child: Row(
        crossAxisAlignment: .start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: Style.mdRadius,
            ),
            child: const SizedBox(width: 160, height: 110),
          ),
          Expanded(
            child: Padding(
              padding: const .fromLTRB(10, 4, 6, 4),
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Container(
                    decoration: barDecoration,
                    width: 200,
                    height: 13,
                    margin: const .only(bottom: 5),
                  ),
                  Container(
                    decoration: barDecoration,
                    width: 150,
                    height: 13,
                  ),
                  const Spacer(),
                  Container(
                    decoration: barDecoration,
                    width: 100,
                    height: 13,
                    margin: const .only(bottom: 5),
                  ),
                  Row(
                    spacing: 8,
                    children: [
                      Container(
                        decoration: barDecoration,
                        width: 40,
                        height: 13,
                      ),
                      Container(
                        decoration: barDecoration,
                        width: 40,
                        height: 13,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (skeleton) return Skeleton(child: child);
    return child;
  }
}
