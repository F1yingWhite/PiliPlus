import 'package:PiliPlus/common/widgets/loading_widget/http_error.dart';
import 'package:PiliPlus/common/widgets/loading_widget/loading_widget.dart';
import 'package:PiliPlus/common/widgets/scaffold/simple_scaffold.dart';
import 'package:PiliPlus/common/widgets/view_sliver_safe_area.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/pages/log_table/controller.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/extension/widget_ext.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class LogPage<T> extends StatefulWidget {
  const LogPage({super.key});

  @override
  State<LogPage<T>> createState() => _LogPageState<T>();
}

class _LogPageState<T> extends State<LogPage<T>> {
  late final LogController<dynamic, T>? _controller;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    _controller = args is LogController<dynamic, T>
        ? Get.put<LogController<dynamic, T>>(args)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return SimpleScaffold(
        appBar: AppBar(),
        body: const HttpError(isSliver: false),
      );
    }
    return SimpleScaffold(
      appBar: AppBar(title: Text(controller.title)),
      body: CustomScrollView(
        slivers: [
          ViewSliverSafeArea.horizontal(
            bottom: true,
            minLeft: 10,
            minRight: 10,
            sliver: Obx(
              () => _buildBody(controller, controller.loadingState.value),
            ),
          ),
        ],
      ).constraintWidth(constraints: const BoxConstraints(maxWidth: 680)),
    );
  }

  Widget _buildBody(
    LogController<dynamic, T> controller,
    LoadingState<List<T>?> loadingState,
  ) {
    return switch (loadingState) {
      Loading() => linearLoading,
      Success(:final response) =>
        response != null && response.isNotEmpty
            ? Builder(
                builder: (context) {
                  final theme = Theme.of(context);
                  final colorScheme = theme.colorScheme;
                  final outline = colorScheme.outline.withValues(alpha: 0.1);
                  final divider = Divider(height: 1, color: outline);
                  final sliverDivider = SliverToBoxAdapter(child: divider);
                  final dividerV = VerticalDivider(width: 1, color: outline);
                  return SliverMainAxisGroup(
                    slivers: [
                      sliverDivider,
                      SliverToBoxAdapter(
                        child: ColoredBox(
                          color: colorScheme.surface == Colors.black
                              ? colorScheme.surfaceContainerHigh
                              : colorScheme.onInverseSurface,
                          child: _item(
                            controller,
                            controller.header,
                            dividerV,
                            theme,
                            isHeader: true,
                          ),
                        ),
                      ),
                      sliverDivider,
                      SliverList.separated(
                        itemCount: response.length,
                        addAutomaticKeepAlives: false,
                        itemBuilder: (context, index) => _item(
                          controller,
                          response[index],
                          dividerV,
                          theme,
                        ),
                        separatorBuilder: (context, index) => divider,
                      ),
                      sliverDivider,
                    ],
                  );
                },
              )
            : HttpError(onReload: controller.onReload),
      Error(:final errMsg) => HttpError(
        errMsg: errMsg,
        onReload: controller.onReload,
      ),
    };
  }

  Widget _item(
    LogController<dynamic, T> controller,
    T item,
    Widget divider,
    ThemeData theme, {
    bool isHeader = false,
  }) {
    Widget text(int flex, String text) => Expanded(
      flex: flex,
      child: Padding(
        padding: isHeader
            ? const EdgeInsets.symmetric(vertical: 6)
            : const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: isHeader
                ? TextStyle(fontSize: 13, fontWeight: theme.bold)
                : const TextStyle(fontSize: 13),
          ),
        ),
      ),
    );

    Widget content = Row(
      children: [
        divider,
        for (final (i, j) in controller.getFlexAndText(item)) ...[
          text(i, j),
          divider,
        ],
      ],
    );
    return IntrinsicHeight(
      child: isHeader ? content : SelectionArea(child: content),
    );
  }
}
