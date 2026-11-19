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

  final String? note;
}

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

  final int initialIndex;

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

  final _pressed = ValueNotifier<int?>(null);
  int? _focusTarget;
  bool _opening = false;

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

  Future<void> _enter(int index) async {
    if (_opening) return;
    final page = _controller?.page ?? _index.toDouble();
    final target = _focusTarget;
    if (target != null && target != index) return;
    final reachable =
        page.round() == index &&
        (page - index).abs() < AppBookMetrics.enterReach;
    if (!reachable) {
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
        setState(() {
          _index = index;
          _opening = false;
        });
        if (_controller?.hasClients ?? false) _controller!.jumpToPage(index);
      }
    }
  }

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
