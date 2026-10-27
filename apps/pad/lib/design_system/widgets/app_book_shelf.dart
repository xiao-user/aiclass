import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:forui/forui.dart';

import '../feedback/app_feedback.dart';
import '../motion/book_geometry.dart';
import '../motion/book_motion.dart';
import '../motion/spring.dart';
import '../tokens.dart';
import '../tokens/book.dart';
import '../window_size.dart';
import 'app_book_cover.dart';
import 'app_book_object.dart';

@immutable
class AppShelfBook {
  const AppShelfBook({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.color,
    this.note,
  });
  final String id, title, subtitle;
  final AppBookColor color;

  /// 封面上题数下面的一行小字（例如"2 道待复习"）；没有就不显示，封面保持最简。
  final String? note;
}

/// 单一滚动位置驱动书列。手势、惯性、吸附和打断由 PageView 处理。
/// 仅管理布局、选择与导航，实体与材质交给 AppBookObject。
class AppBookShelf extends StatefulWidget {
  const AppBookShelf({
    super.key,
    required this.books,
    required this.onOpen,
    required this.positionLabel,
    this.initialIndex = 0,
    this.focusHint,
  });

  final List<AppShelfBook> books;
  final Future<void> Function(int index) onOpen;
  final String Function(int current, int total) positionLabel;

  /// 第一次显示时在中央的那本（之后由用户滑动和返回位置决定）。
  final int initialIndex;

  /// 读屏朗读给"还没在中央的书"的提示（点一下是移到中间，再点一下才进入）；null 不朗读。
  final String? focusHint;

  @override
  State<AppBookShelf> createState() => _AppBookShelfState();
}

class _AppBookShelfState extends State<AppBookShelf> {
  PageController? _controller;
  double? _fraction;
  late int _index = widget.initialIndex.clamp(
    0,
    math.max(0, widget.books.length - 1),
  );

  /// 正在按住的那本。只通知对应那本的重绘，不重建整排书。
  final _pressed = ValueNotifier<int?>(null);
  int? _focusTarget;
  bool _opening = false;

  /// 每本书的布局盒子（找"手指落在哪本书上"用）和书槽宽度（最近一次布局）。
  final _volumeKeys = <int, GlobalKey>{};
  double _slot = 0;

  @override
  void dispose() {
    _controller?.dispose();
    _pressed.dispose();
    super.dispose();
  }

  void _configure(double fraction) {
    if (_fraction != null && (_fraction! - fraction).abs() < .0001) return;
    final old = _controller;
    _focusTarget = null;
    _index = _index.clamp(0, widget.books.length - 1);
    _controller = PageController(
      initialPage: _index,
      viewportFraction: fraction,
      keepPage: false,
    );
    _fraction = fraction;
    // PageView 先卸载旧位置，随后释放旧控制器；旋转时以科目索引恢复。
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
  }

  void _move(int delta) {
    final controller = _controller;
    if (controller == null || !controller.hasClients || _opening) return;
    final target = ((controller.page ?? _index.toDouble()).round() + delta)
        .clamp(0, widget.books.length - 1);
    _focus(target);
  }

  void _focus(int target) {
    final controller = _controller!;
    _focusTarget = context.reduceMotion ? null : target;
    if (context.reduceMotion) {
      controller.jumpToPage(target);
    } else {
      controller.animateToPage(
        target,
        duration: AppBookMotion.duration,
        curve: AppBookMotion.curve,
      );
    }
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollUpdateNotification &&
        notification.dragDetails != null &&
        (notification.scrollDelta ?? 0).abs() > 0) {
      // 真正拖动可接管镜头；聚焦期间的轻点不会取消聚焦或误进页面。
      _focusTarget = null;
    } else if (notification is ScrollEndNotification && _focusTarget != null) {
      final target = _focusTarget!;
      if (((_controller?.page ?? target.toDouble()) - target).abs() < .001) {
        _focusTarget = null;
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _focusTarget == target) _focus(target);
        });
      }
    }
    return false;
  }

  /// 点一本书：在中央（或刚滑到中央、还在回弹）就进入，否则先聚焦过去。
  ///
  /// 聚焦的书一到位就能点进去，不必等 1.5 s 的回弹和尾段走完（那段时间肉眼已经静止）；
  /// 但它还在飞的时候不进入（先看它到位），聚焦途中点别的书也不理（连点同一个位置不会把书追着滑走）。
  /// 书在动的时候触摸到不了书自己（见 [_tapThroughMotion]），点击从那里转进来。
  Future<void> _enter(int index) async {
    if (_opening) return;
    final page = _controller?.page ?? _index.toDouble();
    final target = _focusTarget;
    if (target != null && target != index) return;
    final reachable =
        page.round() == index &&
        (page - index).abs() < AppBookMetrics.enterReach;
    if (!reachable) {
      // 目标书还在飞：等它到位；惯性滑行中：不改目标
      if (target == index ||
          _controller?.position.isScrollingNotifier.value == true) {
        return;
      }
      _pressed.value = null;
      _focus(index);
      return;
    }
    _pressed.value = null;
    _focusTarget = null;
    setState(() => _opening = true);
    try {
      await widget.onOpen(index);
    } finally {
      if (mounted) {
        // 在返回过渡期间直接恢复被点击科目，不播放书本的独立过场。
        setState(() {
          _index = index;
          _opening = false;
        });
        if (_controller?.hasClients ?? false) _controller!.jumpToPage(index);
      }
    }
  }

  /// Scrollable 在书飞行（点击聚焦）或滑行（拖动松手）时不让里面的东西接收触摸：
  /// 手指按下只会"按住"滚动，书自己的点击到不了。而"追着飞来的那本书再点一下就进去"
  /// 正是要在这时候生效，所以在 Scrollable 外面再接一次点按，用和绘制同一份几何
  /// 找手指下的那一本。书能自己接收时（静止、空隙）它们先赢，这里不会重复触发。
  void _tapThroughMotion(TapUpDetails details) {
    final controller = _controller;
    if (_opening || controller == null || !controller.hasClients) return;
    final page = controller.page ?? _index.toDouble();
    final nearest = [for (var i = 0; i < widget.books.length; i++) i]
      ..sort((a, b) => (a - page).abs().compareTo((b - page).abs()));
    for (final index in nearest) {
      final box = _volumeKeys[index]?.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached) continue;
      final geometry = AppBookGeometry(
        size: box.size,
        distance: index - page,
        cameraOffset: (index - page) * _slot,
        reduceMotion: context.reduceMotion,
      );
      if (geometry.contains(box.globalToLocal(details.globalPosition))) {
        _enter(index);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.books.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final minimum = context.scaled(AppBookMetrics.minStageHeight);
        final content = SizedBox(
          height: math.max(
            minimum,
            constraints.maxHeight.isFinite
                ? math.min(
                    constraints.maxHeight,
                    context.scaled(AppBookMetrics.maxStageHeight),
                  )
                : minimum,
          ),
          child: Focus(
            // 书列是这一页唯一的主操作区：进来就能用方向键（外接键盘）
            autofocus: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent || event is KeyRepeatEvent) {
                if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
                  _move(1);
                  return KeyEventResult.handled;
                }
                if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
                  _move(-1);
                  return KeyEventResult.handled;
                }
              }
              return KeyEventResult.ignored;
            },
            child: Semantics(
              key: const ValueKey('book-shelf-navigation'),
              value: widget.positionLabel(_index + 1, widget.books.length),
              increasedValue: _index < widget.books.length - 1
                  ? widget.positionLabel(_index + 2, widget.books.length)
                  : null,
              decreasedValue: _index > 0
                  ? widget.positionLabel(_index, widget.books.length)
                  : null,
              onIncrease: _index < widget.books.length - 1 && !_opening
                  ? () => _move(1)
                  : null,
              onDecrease: _index > 0 && !_opening ? () => _move(-1) : null,
              child: LayoutBuilder(
                builder: (context, stage) {
                  final height = math.min(
                    stage.maxHeight - AppSpacing.xxl * 2,
                    context.scaled(AppBookMetrics.maxStageHeight),
                  );
                  final preferredWidth = math.min(
                    context.windowSize == WindowSizeClass.medium
                        ? math.min(
                            context.scaled(AppBookMetrics.width),
                            stage.maxWidth * AppBookMetrics.portraitWidthShare,
                          )
                        : context.scaled(AppBookMetrics.width),
                    height * AppBookMetrics.aspectRatio,
                  );
                  final slot = math.min(
                    preferredWidth + AppBookMetrics.gap,
                    stage.maxWidth * AppBookMetrics.maxViewportFraction,
                  );
                  _configure(slot / stage.maxWidth);
                  _slot = slot;
                  final controller = _controller!;
                  final bookWidth = slot - AppBookMetrics.gap;
                  final bookHeight = bookWidth / AppBookMetrics.aspectRatio;
                  return GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    excludeFromSemantics: true,
                    onTapUp: _tapThroughMotion,
                    child: NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: PageView.builder(
                        key: const ValueKey('book-shelf-pages'),
                        pageSnapping: false,
                        clipBehavior: Clip.none,
                        controller: controller,
                        physics: context.reduceMotion
                            ? const PageScrollPhysics(
                                parent: ClampingScrollPhysics(),
                              )
                            : const _BookScrollPhysics(
                                parent: ClampingScrollPhysics(),
                              ),
                        allowImplicitScrolling: true,
                        onPageChanged: (index) {
                          setState(() => _index = index);
                          // 书滑过中点就"嗒"一下（和图谱选点、选项块同一个选中反馈）
                          context.feedback.fire(FeedbackEvent.select);
                        },
                        itemCount: widget.books.length,
                        itemBuilder: (context, index) {
                          final book = widget.books[index];
                          return AnimatedBuilder(
                            animation: Listenable.merge([controller, _pressed]),
                            child: SizedBox(
                              width: bookWidth,
                              height: bookHeight,
                              child: Semantics(
                                selected: index == _index,
                                child: FTappable.static(
                                  key: ValueKey('shelf-book-${book.id}'),
                                  behavior: HitTestBehavior.opaque,
                                  semanticsLabel: [
                                    book.title,
                                    book.subtitle,
                                    ?book.note,
                                  ].join('，'),
                                  // 还没在中央的书：点一下只是移到中间，读屏要先说一声
                                  semanticsHint: index == _index
                                      ? null
                                      : widget.focusHint,
                                  excludeSemantics: true,
                                  onPress: _opening
                                      ? null
                                      : () => _enter(index),
                                  onVariantChange: (previous, current) {
                                    final pressed = current.contains(
                                      FTappableVariant.pressed,
                                    );
                                    if (mounted &&
                                        pressed !=
                                            previous.contains(
                                              FTappableVariant.pressed,
                                            )) {
                                      if (pressed) {
                                        _pressed.value = index;
                                      } else if (_pressed.value == index) {
                                        _pressed.value = null;
                                      }
                                    }
                                  },
                                  builder: (context, variants, _) =>
                                      AppBookCover(
                                        title: book.title,
                                        subtitle: book.subtitle,
                                        note: book.note,
                                        color: book.color,
                                      ),
                                ),
                              ),
                            ),
                            builder: (context, child) {
                              final page =
                                  controller.hasClients &&
                                      controller.position.hasContentDimensions
                                  ? controller.page ?? _index.toDouble()
                                  : _index.toDouble();
                              final distance = index - page;
                              return Center(
                                child: SizedBox(
                                  key: _volumeKeys.putIfAbsent(
                                    index,
                                    GlobalKey.new,
                                  ),
                                  width: bookWidth,
                                  height: bookHeight,
                                  child: AppBookObject(
                                    key: ValueKey('shelf-volume-${book.id}'),
                                    width: bookWidth,
                                    height: bookHeight,
                                    color: book.color,
                                    distance: distance,
                                    cameraOffset: distance * slot,
                                    pressed: _pressed.value == index,
                                    onOpen: _opening
                                        ? null
                                        : () => _enter(index),
                                    child: child!,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        return constraints.maxHeight.isFinite && minimum > constraints.maxHeight
            ? SingleChildScrollView(child: content)
            : Center(child: content);
      },
    );
  }
}

/// 沿用分页的目标规则，手指释放后用指定曲线吸附。
class _BookScrollPhysics extends PageScrollPhysics {
  const _BookScrollPhysics({super.parent});

  @override
  _BookScrollPhysics applyTo(ScrollPhysics? ancestor) =>
      _BookScrollPhysics(parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    if (position is! PageMetrics ||
        position.outOfRange ||
        (velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final page = position.page!;
    final tolerance = toleranceFor(position);
    final targetPage =
        (page +
                (velocity < -tolerance.velocity
                    ? -.5
                    : velocity > tolerance.velocity
                    ? .5
                    : 0))
            .roundToDouble();
    final slot = position.viewportDimension * position.viewportFraction;
    final target = (position.pixels + (targetPage - page) * slot).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return AppBookSnapSimulation(
      start: position.pixels,
      end: target,
      velocity: velocity,
    );
  }
}
