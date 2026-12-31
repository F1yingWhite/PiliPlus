import 'dart:io';
import 'dart:typed_data';

import 'package:PiliPlus/common/widgets/image_viewer/gallery_viewer.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/models/common/image_preview_type.dart';
import 'package:PiliPlus/models_new/article/article_info/data.dart';
import 'package:PiliPlus/pages/common/common_list_controller.dart';
import 'package:PiliPlus/pages/common/multi_select/base.dart';
import 'package:PiliPlus/pages/search/controller.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';

// Minimal valid 1x1 transparent PNG bytes for deterministic offline image tests.
final Uint8List _kTransparentPngBytes = Uint8List.fromList(const <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

class _FakeItem with MultiSelectData {
  _FakeItem(this.id);

  final String id;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is _FakeItem && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => '_FakeItem($id)';
}

class _FakeMultiSelectController
    extends CommonListController<List<_FakeItem>, _FakeItem>
    with
        CommonMultiSelectMixin<_FakeItem>,
        DeleteItemMixin<List<_FakeItem>, _FakeItem> {
  int reloadCount = 0;

  @override
  Future<LoadingState<List<_FakeItem>>> customGetData() async =>
      const Success<List<_FakeItem>>(<_FakeItem>[]);

  @override
  Future<void> onReload() async {
    reloadCount++;
  }

  @override
  void onRemove() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late File imageFile1;
  late File imageFile2;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp(
      'piliplus-wave-t-p0-fixes-test-',
    );
    Hive.init(tempDir.path);
    GStorage.regAdapter();
    GStorage.setting = await Hive.openBox('setting');
    GStorage.video = await Hive.openBox('video');
    GStorage.localCache = await Hive.openBox('localCache');

    imageFile1 = File('${tempDir.path}/img1.png')
      ..writeAsBytesSync(_kTransparentPngBytes);
    imageFile2 = File('${tempDir.path}/img2.png')
      ..writeAsBytesSync(_kTransparentPngBytes);
  });

  tearDownAll(() async {
    await Hive.close();
    if (tempDir.existsSync()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('ArticleInfoData.fromJson', () {
    test('parses like: 1 with stats.like: 500 as user liked', () {
      final data = ArticleInfoData.fromJson(const <String, dynamic>{
        'like': 1,
        'favorite': true,
        'title': 'Wave T article',
        'stats': <String, dynamic>{
          'like': 500,
          'favorite': 42,
          'reply': 15,
          'share': 7,
        },
        'origin_image_urls': <String>['https://example.com/a.png'],
      });

      expect(data.like, 1);
      expect(data.favorite, isTrue);
      expect(data.stats?.like, 500);
      expect(data.stats?.favorite, 42);
      expect(data.title, 'Wave T article');
      expect(data.originImageUrls, const <String>['https://example.com/a.png']);
    });

    test(
      'parses like: 0 with stats.like: 1 as NOT liked even when total likes is 1',
      () {
        final data = ArticleInfoData.fromJson(const <String, dynamic>{
          'like': 0,
          'favorite': false,
          'stats': <String, dynamic>{
            'like': 1,
            'favorite': 0,
            'reply': 0,
            'share': 0,
          },
        });

        expect(data.like, 0);
        expect(data.stats?.like, 1);
        expect(data.favorite, isFalse);
      },
    );

    test('handles missing like and stats fields cleanly', () {
      final data = ArticleInfoData.fromJson(const <String, dynamic>{
        'title': 'Minimal',
      });

      expect(data.like, isNull);
      expect(data.stats, isNull);
      expect(data.title, 'Minimal');
    });
  });

  group('MultiSelectBase / DeleteItemMixin.afterDelete', () {
    late _FakeMultiSelectController controller;

    setUp(() {
      controller = _FakeMultiSelectController();
    });

    tearDown(() {
      controller.onClose();
    });

    test(
      'does NOT wipe refreshed list [B, C] when removeList {A, D} has same length',
      () async {
        final itemA = _FakeItem('A');
        final itemB = _FakeItem('B');
        final itemC = _FakeItem('C');
        final itemD = _FakeItem('D');

        controller.loadingState.value = Success<List<_FakeItem>?>(<_FakeItem>[
          itemB,
          itemC,
        ]);
        controller.enableMultiSelect.value = true;
        controller.rxCount.value = 2;

        await controller.afterDelete(<_FakeItem>{itemA, itemD});

        expect(controller.loadingState.value.dataOrNull, <_FakeItem>[
          itemB,
          itemC,
        ]);
        expect(controller.reloadCount, 0);
        expect(controller.enableMultiSelect.value, isFalse);
        expect(controller.checkedCount, 0);
      },
    );

    test(
      'removes only overlapping item B and preserves C for single-item and multi-item sets',
      () async {
        final itemA = _FakeItem('A');
        final itemB = _FakeItem('B');
        final itemC = _FakeItem('C');

        // Single-item removeList overlapping [B]
        controller.loadingState.value = Success<List<_FakeItem>?>(<_FakeItem>[
          itemB,
          itemC,
        ]);
        controller.enableMultiSelect.value = true;
        controller.rxCount.value = 1;

        await controller.afterDelete(<_FakeItem>{itemB});

        expect(controller.loadingState.value.dataOrNull, <_FakeItem>[itemC]);
        expect(controller.reloadCount, 0);
        expect(controller.enableMultiSelect.value, isFalse);
        expect(controller.checkedCount, 0);

        // Multi-item removeList {A, B} overlapping only B on [B, C]
        controller.loadingState.value = Success<List<_FakeItem>?>(<_FakeItem>[
          itemB,
          itemC,
        ]);
        controller.enableMultiSelect.value = true;
        controller.rxCount.value = 2;

        await controller.afterDelete(<_FakeItem>{itemA, itemB});

        expect(controller.loadingState.value.dataOrNull, <_FakeItem>[itemC]);
        expect(controller.reloadCount, 0);
        expect(controller.enableMultiSelect.value, isFalse);
        expect(controller.checkedCount, 0);
      },
    );

    test(
      'triggers onReload only when all items are removed and isEnd is false',
      () async {
        final itemB = _FakeItem('B');
        final itemC = _FakeItem('C');

        controller.loadingState.value = Success<List<_FakeItem>?>(<_FakeItem>[
          itemB,
          itemC,
        ]);
        controller.isEnd = false;
        controller.enableMultiSelect.value = true;
        controller.rxCount.value = 2;

        await controller.afterDelete(<_FakeItem>{itemB, itemC});

        expect(controller.loadingState.value.dataOrNull, isEmpty);
        expect(controller.reloadCount, 1);
        expect(controller.enableMultiSelect.value, isFalse);
        expect(controller.checkedCount, 0);
      },
    );

    test(
      'exits multi-select cleanly when loadingState has no data',
      () async {
        controller.loadingState.value = LoadingState<List<_FakeItem>?>.loading();
        controller.enableMultiSelect.value = true;
        controller.rxCount.value = 1;

        await controller.afterDelete(<_FakeItem>{_FakeItem('A')});

        expect(controller.reloadCount, 0);
        expect(controller.enableMultiSelect.value, isFalse);
        expect(controller.checkedCount, 0);
      },
    );
  });

  group('GalleryViewer index clamping and empty sources safety', () {
    List<SourceModel> twoLocalSources() => <SourceModel>[
      SourceModel(sourceType: SourceType.fileImage, url: imageFile1.path),
      SourceModel(sourceType: SourceType.fileImage, url: imageFile2.path),
    ];

    testWidgets('clamps initIndex: -1 safely to index 0 without RangeError', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalleryViewer(
              quality: 100,
              sources: twoLocalSources(),
              initIndex: -1,
              hideSystemBar: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('1/2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    });

    testWidgets('clamps initIndex: 99 safely to last index without RangeError', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GalleryViewer(
              quality: 100,
              sources: twoLocalSources(),
              initIndex: 99,
              hideSystemBar: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('2/2'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    });

    testWidgets('mounts empty sources list cleanly without crashing', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: GalleryViewer(
              quality: 100,
              sources: <SourceModel>[],
              initIndex: 5,
              hideSystemBar: false,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.text('0/0'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 350));
    });
  });

  group('SSearchController with searchSuggestion disabled', () {
    setUp(() async {
      Get.reset();
      await GStorage.setting.clear();
      await GStorage.setting.putAll(const <String, Object>{
        SettingBoxKey.searchSuggestion: false,
        SettingBoxKey.enableHotKey: false,
        SettingBoxKey.enableSearchRcmd: false,
        SettingBoxKey.recordSearchHistory: false,
      });
    });

    tearDown(() async {
      Get.reset();
      await GStorage.setting.clear();
    });

    testWidgets(
      'does not crash when receiving back result true with searchSuggestion == false',
      (tester) async {
        const tag = 'wave_t_search_test';
        late SSearchController searchController;
        var resultPageMounted = false;

        await tester.pumpWidget(
          GetMaterialApp(
            initialRoute: '/search',
            getPages: <GetPage<dynamic>>[
              GetPage<void>(
                name: '/search',
                page: () {
                  searchController = Get.put(
                    SSearchController(tag),
                    tag: tag,
                  );
                  return Scaffold(
                    body: TextField(
                      controller: searchController.controller,
                      focusNode: searchController.searchFocusNode,
                    ),
                  );
                },
              ),
              GetPage<void>(
                name: '/searchResult',
                page: () {
                  resultPageMounted = true;
                  return Scaffold(
                    body: TextButton(
                      onPressed: () => Get.back(result: true),
                      child: const Text('Return true'),
                    ),
                  );
                },
              ),
            ],
          ),
        );
        await tester.pumpAndSettle();

        expect(searchController.searchSuggestion, isFalse);

        // Typing & clearing with searchSuggestion == false must not touch
        // uninitialized searchSuggestList or debounce controller.
        searchController.onChange('flutter');
        searchController.controller.text = 'flutter';
        searchController.onClear();
        expect(searchController.controller.text, isEmpty);

        // Submit keyword, navigate to /searchResult, then pop with result: true.
        searchController.controller.text = 'flutter';
        await searchController.submit();
        await tester.pumpAndSettle();

        expect(resultPageMounted, isTrue);
        expect(find.text('Return true'), findsOneWidget);

        await tester.tap(find.text('Return true'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Return true'), findsNothing);

        // Also verify onClickKeyword followed by back(result: true).
        resultPageMounted = false;
        searchController.onClickKeyword('dart');
        await tester.pumpAndSettle();
        expect(resultPageMounted, isTrue);

        await tester.tap(find.text('Return true'));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  });
}
