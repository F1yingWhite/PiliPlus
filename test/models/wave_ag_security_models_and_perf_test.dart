import 'package:PiliPlus/http/api.dart';
import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:PiliPlus/models/dynamics/article_content_model.dart' as article;
import 'package:PiliPlus/models/dynamics/vote_model.dart';
import 'package:PiliPlus/models/member/info.dart';
import 'package:PiliPlus/models/user/danmaku_block.dart';
import 'package:PiliPlus/models/user/info.dart';
import 'package:PiliPlus/models/video/play/url.dart' show Volume;
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/triple_widget.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/ugc_intro_layout.dart';
import 'package:PiliPlus/utils/accounts/api_type.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart' show Player;

class _AudioNormHost with AudioNormalizationMixin {}

class _FakePlayer implements Player {
  final List<(String, String)> properties = <(String, String)>[];
  final List<double> volumes = <double>[];

  @override
  bool get disposed => false;

  @override
  Future<void> setProperty(String name, String value) async {
    properties.add((name, value));
  }

  @override
  Future<void> setVolume(double volume, {bool synchronized = true}) async {
    volumes.add(volume);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _TrackingAnimation extends Animation<double> {
  _TrackingAnimation(this._value);

  double _value;
  final List<VoidCallback> _listeners = <VoidCallback>[];
  int addCount = 0;
  int removeCount = 0;

  @override
  double get value => _value;

  set value(double v) {
    _value = v;
    for (final listener in List<VoidCallback>.of(_listeners)) {
      listener();
    }
  }

  int get listenerCount => _listeners.length;

  @override
  AnimationStatus get status => AnimationStatus.forward;

  @override
  void addListener(VoidCallback listener) {
    addCount++;
    _listeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    if (_listeners.remove(listener)) {
      removeCount++;
    }
  }

  @override
  void addStatusListener(AnimationStatusListener listener) {}

  @override
  void removeStatusListener(AnimationStatusListener listener) {}
}

void main() {
  group('1. Account Security (ApiType.loginApi)', () {
    test(
      'loginApi contains Api.safeCenterSecVerify and Api.webExchangeCookie',
      () {
        expect(ApiType.loginApi, contains(Api.safeCenterSecVerify));
        expect(ApiType.loginApi, contains(Api.webExchangeCookie));
      },
    );
  });

  group('2. AudioNormalization', () {
    test(
      'parse handles non-numeric and malformed loudnorm segments cleanly while preserving numeric keys',
      () {
        final volume = Volume(
          measuredI: -12,
          measuredLra: 7,
          measuredTp: -1,
          measuredThreshold: -22,
          targetOffset: 0.5,
          targetI: -16,
          targetTp: -1.5,
        );

        final parsed = AudioNormalization.parse(
          volume,
          'loudnorm=I=-14:linear=true:dual_mono=true:malformed::',
        );

        expect(parsed, startsWith('loudnorm='));
        expect(parsed, contains('I=-14:'));
        expect(parsed, contains('LRA=11:'));
        expect(parsed, contains('TP=-1.5:'));
        expect(parsed, contains('offset=0.5:'));

        final trimmed = AudioNormalization.parse(
          volume,
          'loudnorm= I = -15 : a=b=c : TP = -2.5 :',
        );
        expect(trimmed, contains('I=-15:'));
        expect(trimmed, contains('TP=-2.5:'));
      },
    );

    test(
      'boost audio filter handles double.infinity, 0.5, 1.0, and double.nan without throwing UnsupportedError',
      () async {
        final host = _AudioNormHost();
        final player = _FakePlayer();

        // First apply > 1.0 boost so we verify subsequent non-boost inputs clear 'af'.
        await host.setVolumeCapped(player, 2.0);
        expect(player.properties, hasLength(1));
        expect(player.properties.last.$1, 'af');
        expect(
          player.properties.last.$2,
          startsWith('alimiter=level_in='),
        );
        expect(player.volumes.last, 100.0);

        // double.infinity must return null from _boostAf (no UnsupportedError) and clear 'af'.
        await host.setVolumeCapped(player, double.infinity);
        expect(player.properties.last, ('af', ''));

        // Re-apply boost, then verify 1.0 clears 'af' and sets volume to 100.0.
        await host.setVolumeCapped(player, 2.0);
        expect(player.properties.last.$2, startsWith('alimiter=level_in='));

        await host.setVolumeCapped(player, 1.0);
        expect(player.properties.last, ('af', ''));
        expect(player.volumes.last, 100.0);

        // 0.5 must not set an alimiter boost filter and sets volume to 50.0.
        final propCountBeforeHalf = player.properties.length;
        await host.setVolumeCapped(player, 0.5);
        expect(player.properties, hasLength(propCountBeforeHalf));
        expect(player.volumes.last, 50.0);

        // Null player returns null cleanly.
        expect(host.setVolumeCapped(null, 0.5), isNull);

        // In debug mode setVolumeCapped guards `assert(volume >= 0)` before _boostAf;
        // verify double.nan never escapes as UnsupportedError.
        expect(
          () => host.setVolumeCapped(player, double.nan),
          throwsAssertionError,
        );
      },
    );
  });

  group('3. Legacy Models defensive parsing', () {
    test(
      'VoteInfo.fromSeparatedJson handles null vote_info and filters bad my_votes entries',
      () {
        final vote = VoteInfo.fromSeparatedJson(<String, dynamic>{
          'vote_info': null,
          'my_votes': <dynamic>['bad', 1],
        });

        expect(vote.myVotes, <int>[1]);
        expect(vote.options, isEmpty);
        expect(vote.joinNum, 0);

        final phpEmpty = VoteInfo.fromSeparatedJson(<String, dynamic>{
          'vote_info': <dynamic>[],
          'my_votes': <dynamic>['bad', '2', 1, null],
        });
        expect(phpEmpty.myVotes, <int>[2, 1]);
      },
    );

    test(
      'MemberInfoModel.fromJson handles null vip and PHP-style [] maps',
      () {
        final member = MemberInfoModel.fromJson(<String, dynamic>{
          'mid': 1,
          'name': 'x',
          'vip': null,
          'official': <dynamic>[],
          'live_room': <dynamic>[],
        });

        expect(member.mid, 1);
        expect(member.name, 'x');
        expect(member.vip, isNull);
        expect(member.official, isNull);
        expect(member.liveRoom, isNull);
      },
    );

    test(
      'UserInfoData.fromJson handles non-numeric next_exp and bad money',
      () {
        final user = UserInfoData.fromJson(<String, dynamic>{
          'level_info': <String, dynamic>{
            'current_level': 3,
            'next_exp': '--',
          },
          'money': 'bad',
        });

        expect(user.levelInfo, isNotNull);
        expect(user.levelInfo!.currentLevel, 3);
        expect(user.levelInfo!.nextExp, isNull);
        expect(user.money, isNull);

        final maxLevel = UserInfoData.fromJson(<String, dynamic>{
          'level_info': <String, dynamic>{
            'current_level': 6,
            'current_exp': 28800,
            'next_exp': '--',
          },
        });
        expect(maxLevel.levelInfo!.nextExp, 28800);
      },
    );

    test(
      'ArticleContentModel color parsing handles CSS vars and rgb strings safely',
      () {
        final content = article.ArticleContentModel.fromJson(<String, dynamic>{
          'text': <String, dynamic>{
            'nodes': <dynamic>[
              <String, dynamic>{
                'word': <String, dynamic>{
                  'words': 'a',
                  'color': 'var(x)',
                  'dark_color': 'var(--bg)',
                },
              },
              <String, dynamic>{
                'word': <String, dynamic>{
                  'words': 'b',
                  'color': 'var(--c, #1a2B3c)',
                  'dark_color': 'rgb(1,2,3)',
                },
              },
              <String, dynamic>{
                'word': <String, dynamic>{
                  'words': 'c',
                  'color': 123,
                  'dark_color': '',
                },
              },
            ],
          },
        });

        final nodes = content.text?.nodes;
        expect(nodes, isNotNull);
        expect(nodes, hasLength(3));

        expect(nodes![0].word?.color, isNull);
        expect(nodes[0].word?.darkColor, isNull);

        expect(nodes[1].word?.color, 0xFF1A2B3C);
        expect(nodes[1].word?.darkColor, isNull);

        expect(nodes[2].word?.color, isNull);
        expect(nodes[2].word?.darkColor, isNull);
      },
    );

    test(
      'DanmakuBlockDataModel.fromJson skips malformed rules and keeps valid rule',
      () {
        final data = DanmakuBlockDataModel.fromJson(<String, dynamic>{
          'rule': <dynamic>[
            null,
            <String, dynamic>{'id': null, 'type': 0, 'filter': 'x'},
            <String, dynamic>{'id': 1, 'type': 0, 'filter': 'ok'},
          ],
        });

        expect(data.rule, hasLength(1));
        expect(data.rule.single.id, 1);
        expect(data.rule.single.type, 0);
        expect(data.rule.single.filter, 'ok');
        expect(data.rule1, isEmpty);
        expect(data.rule2, isEmpty);
      },
    );
  });

  group('4. UGC Intro Widgets', () {
    testWidgets(
      'TripleWidget cleanly swaps animation listener on widget update and repaints without errors',
      (WidgetTester tester) async {
        final anim1 = _TrackingAnimation(0.0);
        final anim2 = _TrackingAnimation(0.25);

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: TripleWidget(
                size: 32,
                color: const Color(0xFF00A1D6),
                animation: anim1,
                child: const SizedBox.square(dimension: 32),
              ),
            ),
          ),
        );

        final renderArc = tester.renderObject<RenderArc>(
          find.byType(TripleWidget),
        );
        expect(renderArc.isRepaintBoundary, isTrue);
        expect(renderArc.animation, same(anim1));
        expect(anim1.listenerCount, 1);
        expect(anim2.listenerCount, 0);

        anim1.value = 0.5;
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Swap to anim2 on widget update.
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: TripleWidget(
                size: 32,
                color: const Color(0xFF00A1D6),
                animation: anim2,
                child: const SizedBox.square(dimension: 32),
              ),
            ),
          ),
        );

        expect(renderArc.animation, same(anim2));
        expect(anim1.listenerCount, 0);
        expect(anim1.removeCount, 1);
        expect(anim2.listenerCount, 1);
        expect(renderArc.debugNeedsPaint, isFalse);

        // Mutating detached anim1 must not schedule repaint.
        anim1.value = 0.9;
        expect(renderArc.debugNeedsPaint, isFalse);

        // Mutating attached anim2 must schedule repaint and paint cleanly.
        anim2.value = 0.75;
        expect(renderArc.debugNeedsPaint, isTrue);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(renderArc.debugNeedsPaint, isFalse);

        // Unmounting must remove the listener from anim2.
        await tester.pumpWidget(const SizedBox.shrink());
        expect(anim2.listenerCount, 0);
      },
    );

    testWidgets(
      'UgcIntroLayout lays out cleanly at narrow width (maxWidth: 4.0) without negative BoxConstraints assertion',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 4.0,
                height: 200.0,
                child: CustomScrollView(
                  slivers: <Widget>[
                    SliverUgcIntro(
                      child: UgcIntroLayout(
                        isPortrait: false,
                        user: SizedBox(height: 24),
                        body: SizedBox(height: 36),
                        actions: SizedBox(height: 28),
                        season: SizedBox(height: 20),
                        part: SizedBox(height: 16),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final narrowSize = tester.getSize(find.byType(UgcIntroLayout));
        expect(narrowSize.width, 4.0);
        expect(narrowSize.height.isFinite, isTrue);
        expect(narrowSize.height, greaterThan(0));

        // Also verify landscape wide layout where isHorizontal == true.
        await tester.pumpWidget(
          const Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 800.0,
                height: 400.0,
                child: CustomScrollView(
                  slivers: <Widget>[
                    SliverUgcIntro(
                      child: UgcIntroLayout(
                        isPortrait: false,
                        user: SizedBox(key: ValueKey<String>('user'), height: 24),
                        body: SizedBox(height: 36),
                        actions: SizedBox(
                          key: ValueKey<String>('actions'),
                          height: 28,
                        ),
                        season: null,
                        part: null,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        expect(tester.takeException(), isNull);
        final userSize = tester.getSize(find.byKey(const ValueKey<String>('user')));
        final actionsSize = tester.getSize(
          find.byKey(const ValueKey<String>('actions')),
        );
        expect(userSize.width, closeTo(395.0, 1e-6));
        expect(actionsSize.width, closeTo(395.0, 1e-6));
      },
    );
  });
}
