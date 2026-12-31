import 'package:PiliPlus/common/skeleton/skeleton.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:material_ui/material_ui.dart';

class SpaceOpusSkeleton extends StatefulWidget {
  const SpaceOpusSkeleton({super.key});

  @override
  State<SpaceOpusSkeleton> createState() => _SpaceOpusSkeletonState();
}

class _SpaceOpusSkeletonState extends State<SpaceOpusSkeleton> {
  late final double _aspectRatio;

  @override
  void initState() {
    super.initState();
    _aspectRatio = 1 / (0.68 + 0.82 * Utils.random.nextDouble());
  }

  @override
  Widget build(BuildContext context) {
    final surface = Skeleton.blockColor(ColorScheme.of(context));
    return Skeleton(
      child: Card(
        shape: const RoundedRectangleBorder(borderRadius: .all(.circular(6))),
        child: Column(
          crossAxisAlignment: .start,
          children: [
            AspectRatio(
              aspectRatio: _aspectRatio,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: const .vertical(top: .circular(6)),
                ),
              ),
            ),
            FractionallySizedBox(
              widthFactor: 0.7,
              alignment: .topLeft,
              child: Container(
                height: 10,
                color: surface,
                margin: const .all(10),
              ),
            ),
            Container(
              height: 10,
              color: surface,
              margin: const .only(left: 10, right: 10, bottom: 10),
            ),
          ],
        ),
      ),
    );
  }
}
