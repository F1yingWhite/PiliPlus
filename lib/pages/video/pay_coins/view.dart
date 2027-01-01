/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:async' show Timer;
import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/scroll_physics.dart'
    show tabBarScrollPhysics;
import 'package:PiliPlus/common/widgets/simple_visibility.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/pages/common/publish/publish_route.dart';
import 'package:PiliPlus/utils/colors.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/size_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox, BoxHitTestResult;
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

part 'layout.dart';

typedef OnPayCoin = Function(int coin, bool coinWithLike);

class PayCoinsPage extends StatefulWidget {
  const PayCoinsPage({
    super.key,
    required this.onPayCoin,
    required this.hasCoin,
    required this.hasCopyright,
  });

  final OnPayCoin onPayCoin;
  final bool hasCoin;
  final bool hasCopyright;

  @override
  State<PayCoinsPage> createState() => _PayCoinsPageState();

  static final _fadeTween = CurveTween(curve: Curves.easeOutCubic);
  static final _fadeReverseTween = CurveTween(curve: Curves.easeInCubic);

  static void toPayCoinsPage({
    required OnPayCoin onPayCoin,
    required bool hasCoin,
    required bool hasCopyright,
  }) {
    Get.key.currentState?.push(
      PublishRoute(
        pageBuilder: (buildContext, animation, secondaryAnimation) {
          return PayCoinsPage(
            onPayCoin: onPayCoin,
            hasCoin: hasCoin,
            hasCopyright: hasCopyright,
          );
        },
        transitionDuration: const Duration(milliseconds: 225),
        transitionBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation.drive(
              animation.status == AnimationStatus.reverse
                  ? _fadeReverseTween
                  : _fadeTween,
            ),
            child: child,
          );
        },
      ),
    );
  }
}

class _PayCoinsPageState extends State<PayCoinsPage>
    with TickerProviderStateMixin {
  late final _hasCopyright = widget.hasCopyright;
  late bool _isPaying = false;
  PageController? _controller;
  late final ValueNotifier<bool> _coinWithLike = ValueNotifier(
    Pref.coinWithLike,
  );
  late final ValueNotifier<int> _pageIndex = ValueNotifier(0);

  late final AnimationController _slide22Controller;
  late final Animation<Offset> _slide22Anim;
  late final AnimationController _scale22Controller;
  late final AnimationController _coinController;
  late final Animation<Offset> _coinSlideAnim;
  late final Animation<double> _coinFadeAnim;
  late final AnimationController _boxAnimController;
  late final Animation<Offset> _boxAnim;

  Timer? _timer;
  late final ValueNotifier<int> _thunderIndex = ValueNotifier(-1);
  static const List<String> _thunderImages = [
    Assets.thunder1,
    Assets.thunder2,
    Assets.thunder3,
  ];
  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  final num? _coins = GlobalData().coins;

  bool _canPay(int index) {
    if (index == 1 && widget.hasCoin) {
      return false;
    }
    if (_coins == null || _coins >= 1 + index) {
      return true;
    }
    return false;
  }

  String _getPayImage(int index, bool canPay) {
    if (!canPay) {
      return Assets.notEnough;
    }
    return index == 0 ? Assets.mario : Assets.gunSister;
  }

  Color _getPayFilter(int index) =>
      _canPay(index) ? Colors.transparent : Colours.black40;

  @override
  void initState() {
    super.initState();
    if (_hasCopyright) {
      _controller = PageController(viewportFraction: 0.30);
    }

    _slide22Controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 50),
    );
    _slide22Anim = _slide22Controller.drive(
      Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.2),
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    );
    _scale22Controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 50),
      lowerBound: 1.0,
      upperBound: 1.1,
    );
    _coinController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _coinSlideAnim = _coinController.drive(
      Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -2.0),
      ).chain(
        CurveTween(
          curve: const Interval(0.0, 2 / 3, curve: Curves.easeOutCubic),
        ),
      ),
    );
    _coinFadeAnim = _coinController.drive(
      Tween<double>(
        begin: 1.0,
        end: 0.0,
      ).chain(
        CurveTween(curve: const Interval(2 / 3, 1.0, curve: Curves.easeIn)),
      ),
    );
    _boxAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 50),
    );
    _boxAnim = _boxAnimController.drive(
      Tween<Offset>(
        begin: Offset.zero,
        end: const Offset(0.0, -0.2),
      ).chain(CurveTween(curve: Curves.easeOutCubic)),
    );

    WidgetsBinding.instance.addPostFrameCallback(_scale);
  }

  @override
  void dispose() {
    _cancelTimer();
    _slide22Controller.dispose();
    _scale22Controller.dispose();
    _coinController.dispose();
    _boxAnimController.dispose();
    _controller?.dispose();
    _coinWithLike.dispose();
    _pageIndex.dispose();
    _thunderIndex.dispose();
    super.dispose();
  }

  void _scale([_]) {
    if (!mounted) return;
    _scale22Controller.forward().whenComplete(() {
      if (!mounted) return;
      _scale22Controller.reverse();
    });
  }

  void _onScroll(int index) {
    if (_isPaying) return;
    if (_controller case final ctr? when ctr.hasClients) {
      ctr.animateToPage(
        index,
        duration: const Duration(milliseconds: 200),
        curve: Curves.ease,
      );
    }
    _scale();
  }

  @override
  Widget build(BuildContext context) {
    Widget child = Column(
      mainAxisSize: .min,
      crossAxisAlignment: .start,
      children: [
        if (_hasCopyright)
          Stack(
            clipBehavior: .none,
            alignment: .center,
            children: [
              Padding(
                padding: const .symmetric(horizontal: 28),
                child: SizedBox(
                  height: 100,
                  child: PageView(
                    physics: _isPaying
                        ? const NeverScrollableScrollPhysics()
                        : tabBarScrollPhysics,
                    controller: _controller,
                    onPageChanged: (index) {
                      if (_isPaying) return;
                      feedBackSelection();
                      _scale();
                      _pageIndex.value = index;
                    },
                    children: List.generate(
                      2,
                      (index) {
                        return ListenableBuilder(
                          listenable: _controller!,
                          builder: (context, child) {
                            double factor = index == 0 ? 1 : 0;
                            final page =
                                _controller!.positions.length == 1 &&
                                    _controller!.position.hasContentDimensions
                                ? _controller!.page
                                : null;
                            if (page != null) {
                              factor = (1 - (page - index).abs()).clamp(
                                0.0,
                                1.0,
                              );
                            }
                            return ValueListenableBuilder<int>(
                              valueListenable: _pageIndex,
                              builder: (context, pageIndex, child) {
                                if (pageIndex != index && _isPaying) {
                                  return const SizedBox.shrink();
                                }
                                return _buildCoinWidget(index, factor);
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ),
              ),
              Align(
                alignment: .centerLeft,
                child: ValueListenableBuilder<int>(
                  valueListenable: _pageIndex,
                  builder: (context, index, child) {
                    if (_isPaying) {
                      return const SizedBox.shrink();
                    }
                    return Semantics(
                      button: true,
                      label: '减少硬币',
                      enabled: index != 0,
                      child: Tooltip(
                        message: '减少硬币',
                        child: GestureDetector(
                          onTap: index == 0 ? null : () => _onScroll(0),
                          behavior: .opaque,
                          child: SizedBox(
                            width: 40,
                            height: 44,
                            child: Align(
                              alignment: .centerLeft,
                              child: Padding(
                                padding: const .only(left: 12),
                                child: Image.asset(
                                  width: 16,
                                  height: 28,
                                  index == 0
                                      ? Assets.leftDisable
                                      : Assets.left,
                                  cacheWidth: 16.cacheSize(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              Align(
                alignment: .centerRight,
                child: ValueListenableBuilder<int>(
                  valueListenable: _pageIndex,
                  builder: (context, index, child) {
                    if (_isPaying) {
                      return const SizedBox.shrink();
                    }
                    return Semantics(
                      button: true,
                      label: '增加硬币',
                      enabled: index != 1,
                      child: Tooltip(
                        message: '增加硬币',
                        child: GestureDetector(
                          behavior: .opaque,
                          onTap: index == 1 ? null : () => _onScroll(1),
                          child: SizedBox(
                            width: 40,
                            height: 44,
                            child: Align(
                              alignment: .centerRight,
                              child: Padding(
                                padding: const .only(right: 12),
                                child: Image.asset(
                                  width: 16,
                                  height: 28,
                                  index == 1
                                      ? Assets.rightDisable
                                      : Assets.right,
                                  cacheWidth: 16.cacheSize(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          )
        else
          Center(
            child: SizedBox(
              height: 100,
              child: _buildCoinWidget(0, 1),
            ),
          ),
        const SizedBox(height: 25),
        if (_hasCopyright)
          GestureDetector(
            behavior: .opaque,
            onHorizontalDragStart: (e) {
              _isHorizontal = true;
              _onDragDown(e);
            },
            onHorizontalDragUpdate: _onDragUpdate,
            onHorizontalDragEnd: _onDragEnd,
            onHorizontalDragCancel: _onDragEnd,
            child: Center(
              child: ValueListenableBuilder<int>(
                valueListenable: _pageIndex,
                builder: (context, index, child) => _build22(index),
              ),
            ),
          )
        else
          Center(child: _build22(_pageIndex.value)),
        if (_coins != null || widget.hasCoin) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              '${_coins != null ? '硬币余额：${math.max(0.0, _coins.toDouble().toPrecision(1))}' : ''}${widget.hasCoin ? '${_coins != null ? '，' : ''}已投1枚硬币' : ''}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),
        Stack(
          clipBehavior: .none,
          alignment: .centerLeft,
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _coinWithLike,
              builder: (context, coinWithLike, child) => Semantics(
                checked: coinWithLike,
                label: '同时点赞',
                child: GestureDetector(
                  onTap: () {
                    final newVal = !coinWithLike;
                    _coinWithLike.value = newVal;
                    GStorage.setting.put(
                      SettingBoxKey.coinWithLike,
                      newVal,
                    );
                  },
                  behavior: .opaque,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Padding(
                      padding: const .symmetric(horizontal: 12, vertical: 8),
                      child: Row(
                        mainAxisSize: .min,
                        children: [
                          Icon(
                            coinWithLike
                                ? Icons.check_box_outlined
                                : Icons.check_box_outline_blank,
                            size: 20,
                            color: Colors.white,
                          ),
                          const Text(
                            ' 同时点赞',
                            style: TextStyle(color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Center(
              child: Semantics(
                button: true,
                label: '关闭',
                child: Tooltip(
                  message: '关闭',
                  child: GestureDetector(
                    onTap: Get.back,
                    behavior: .opaque,
                    child: SizedBox.square(
                      dimension: 40,
                      child: Center(
                        child: Image.asset(
                          Assets.panelClose,
                          width: 30,
                          height: 30,
                          cacheWidth: 30.cacheSize(context),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        const ViewSafeArea.bottom(),
      ],
    );
    if (_hasCopyright) {
      child = Stack(
        clipBehavior: .none,
        alignment: .bottomCenter,
        children: [
          ValueListenableBuilder<int>(
            valueListenable: _thunderIndex,
            builder: (context, index, child) {
              return SimpleVisibility(
                visible: index != -1 && index != 3,
                child: Image.asset(
                  _thunderImages[index.clamp(0, 2)],
                  cacheWidth: math
                      .min(525.0, MediaQuery.widthOf(context))
                      .cacheSize(context),
                  gaplessPlayback: true,
                ),
              );
            },
          ),
          child,
        ],
      );
    }
    return _PayCoinsLayout(child: child);
  }

  Widget _buildCoinWidget(int index, double factor) {
    final clampedFactor = factor.clamp(0.0, 1.0);
    final filter = _getPayFilter(index);
    final boxSize = 70 + (clampedFactor * 30);
    final coinSize = 35 + (clampedFactor * 15);
    return Stack(
      alignment: .center,
      clipBehavior: .none,
      children: [
        SlideTransition(
          position: _boxAnim,
          child: Image.asset(
            Assets.payBox,
            color: filter,
            width: boxSize,
            height: boxSize,
            cacheWidth: 100.cacheSize(context),
            colorBlendMode: .srcATop,
          ),
        ),
        SlideTransition(
          position: _coinSlideAnim,
          child: FadeTransition(
            opacity: _coinFadeAnim,
            child: Image.asset(
              height: coinSize,
              width: coinSize,
              cacheWidth: 50.cacheSize(context),
              color: filter,
              colorBlendMode: .srcATop,
              index == 0 ? Assets.coinsOne : Assets.coinsTwo,
            ),
          ),
        ),
      ],
    );
  }

  Widget _build22(int index) {
    final canPay = _canPay(index);
    final payImg = _getPayImage(index, canPay);
    return GestureDetector(
      onTap: canPay ? _onPayCoin : null,
      onVerticalDragStart: canPay
          ? (e) {
              _isHorizontal = false;
              _onDragDown(e);
            }
          : null,
      onVerticalDragUpdate: canPay ? _onDragUpdate : null,
      onVerticalDragEnd: canPay ? _onDragEnd : null,
      onVerticalDragCancel: canPay ? _onDragEnd : null,
      behavior: .opaque,
      child: ScaleTransition(
        scale: _scale22Controller,
        child: SlideTransition(
          position: _slide22Anim,
          child: SizedBox(
            width: 110,
            height: 155,
            child: Image.asset(
              payImg,
              width: 110,
              height: 155,
              cacheWidth: 110.cacheSize(context),
            ),
          ),
        ),
      ),
    );
  }

  late bool _isHorizontal = true;
  DragStartDetails? _downPos;
  void _onDragDown(DragStartDetails detail) => _downPos = detail;
  void _onDragEnd([_]) => _downPos = null;
  void _onDragUpdate(DragUpdateDetails e) {
    if (_isPaying || _downPos == null) {
      return;
    }
    final offset = _isHorizontal
        ? (e.localPosition.dx - _downPos!.localPosition.dx).abs()
        : (e.localPosition.dy - _downPos!.localPosition.dy).abs();
    if (offset < 20) {
      return;
    }
    _downPos = null;
    if (_isHorizontal) {
      if (e.delta.dx > 0) {
        if (_pageIndex.value == 1) {
          _onScroll(0);
        }
      } else {
        if (_pageIndex.value == 0) {
          _onScroll(1);
        }
      }
    } else {
      if (e.delta.dy < 0) {
        _onPayCoin();
      }
    }
  }

  void _onPayCoin() {
    if (_isPaying || !mounted) return;
    final coin = _pageIndex.value + 1;
    feedBackMedium();
    setState(() {
      _isPaying = true;
    });
    _slide22Controller.forward().whenComplete(() {
      if (!mounted) return;
      _slide22Controller.reverse().whenComplete(() {
        if (!mounted) return;
        if (coin == 2) {
          _thunderIndex.value += 1;
          _timer ??= Timer.periodic(const Duration(milliseconds: 50 ~/ 3), (_) {
            if (!mounted) {
              _cancelTimer();
              return;
            }
            final index = _thunderIndex.value;
            if (index == _thunderImages.length) {
              _cancelTimer();
            } else {
              _thunderIndex.value = index + 1;
            }
          });
        }
        _boxAnimController.forward().whenComplete(() {
          if (!mounted) return;
          _boxAnimController.reverse();
        });
        _coinController.forward().whenComplete(() {
          if (!mounted) return;
          Get.back();
          widget.onPayCoin(coin, _coinWithLike.value);
        });
      });
    });
  }
}
