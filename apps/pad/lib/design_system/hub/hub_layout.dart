import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../motion/pop_in.dart';
import '../tokens.dart';
import '../window_size.dart';

/// 枢纽页的留白（docs/product/06-hub-style.md 第 3.1 节）：一处给出，壳和页面都从这里取，不自己写数字。
///
/// 外边距 ≥ 块间隙 ≥ 块内边距：外圈比内圈松，块才像摆在画框里（有空间感，不挤）。
/// 横向和块间隙只看窗口宽度（compact 单列、本来就紧，各收一级）；**竖向再看窗口高度**：
/// 窗口够高（≥ [AppSizes.hubRoomyHeight]）用宽松档，顶带到第一排块、最后一排块到坞各 32；
/// 更矮的窗口（华为 1176 × 706、iPad mini 1133 × 744）收回一档各 24，才装得下七年级 12 章的网格。
/// 档位由窗口高度决定，不是内容多少：留白不为了多装内容而压缩。
@immutable
class HubInsets {
  const HubInsets._({
    required this.horizontal,
    required this.gap,
    required this.top,
    required this.bottom,
  });

  /// 左右边距：舞台、顶带、页面里自己排的筛选行都用它，标题和块的左边缘对齐。
  final double horizontal;

  /// 块与块之间的间隙（横竖一致，主推块与小块之间也是）。
  final double gap;

  /// 顶带到第一排块的距离。
  final double top;

  /// 最后一排块到坞的距离；坞到屏幕底边也留这么多（有底部安全区时取较大者）。
  final double bottom;

  /// 舞台的四周边距。
  EdgeInsets get stage =>
      EdgeInsets.fromLTRB(horizontal, top, horizontal, bottom);

  /// 当前窗口的留白（按窗口的宽和高取档）。
  static HubInsets of(BuildContext context) =>
      resolve(MediaQuery.sizeOf(context));

  /// 纯函数版：给窗口大小，返回这个窗口的留白（方便测试）。
  static HubInsets resolve(Size window) {
    final size = WindowSizeClass.fromWidth(window.width);
    final roomy = window.height >= AppSizes.hubRoomyHeight;
    if (size.isCompact) {
      return HubInsets._(
        horizontal: AppSpacing.l,
        gap: AppSpacing.l,
        top: roomy ? AppSpacing.l : AppSpacing.m,
        bottom: roomy ? AppSpacing.xl : AppSpacing.l,
      );
    }
    return HubInsets._(
      horizontal: AppSpacing.xxl,
      gap: AppSpacing.xl,
      top: roomy ? AppSpacing.xxl : AppSpacing.xl,
      bottom: roomy ? AppSpacing.xxl : AppSpacing.xl,
    );
  }
}

/// 马赛克排好之后每个块的位置。
@immutable
class HubMosaicLayout {
  const HubMosaicLayout({
    required this.hero,
    required this.cells,
    required this.height,
    required this.scrolls,
  });

  /// 主推块的位置；没有主推块是 null。
  final Rect? hero;

  /// 小块的位置，顺序和传入的块一致。
  final List<Rect> cells;

  /// 内容的总高度：舞台装得下时等于舞台高度；装不下时是块保持最小高度所需要的高度。
  final double height;

  /// 舞台装不下，要滚动（兜底）。
  final bool scrolls;
}

/// 横屏枢纽的主次组合：集中主任务或左右概览。
enum HubMosaicArrangement { overview, centered }

/// 排马赛克（纯函数，不碰界面，方便测试）。规则见 docs/product/06-hub-style.md 第 3.3 节。
///
/// - 横屏（expanded 及以上）：centered 主任务居中、入口分布左右；overview 主任务在左，
///   只有一两张副卡时主区约 2/3 宽，更多副卡或宽度不足时采用 5/12 的两区网格；
///   块数是奇数时第一块占两格。右边放不下一整排（每格至少 [minCellWidth]）时，
///   主推块先让出宽度（最窄 [minHeroWidth]），还不够才少放一列、多放一行
/// - 竖屏（medium）：上边是主推块（约占 1/3 高），下边是两列的小块
/// - compact：单列，按顺序叠放
///
/// 舞台高度小于"每块的最小高度 × 行数 + 间隙"时 [HubMosaicLayout.scrolls] 为真，
/// 块保持最小高度、总高度变大。
HubMosaicLayout layoutMosaic({
  required Size area,
  required WindowSizeClass window,
  required int count,
  required bool hasHero,
  HubMosaicArrangement arrangement = HubMosaicArrangement.overview,
  double gap = AppSpacing.xl,
  double minBlock = AppSizes.hubBlockMinHeight,
  double minHero = AppSizes.hubHeroMinHeight,
  double minHeroWidth = AppSizes.hubHeroMinWidth,
  double minCellWidth = AppSizes.hubCellMinWidth,
}) {
  final width = area.width;
  final available = area.height.isFinite ? area.height : 0.0;

  HubMosaicLayout done(Rect? hero, List<Rect> cells, double height) =>
      HubMosaicLayout(
        hero: hero,
        cells: cells,
        height: height,
        scrolls: height > available + 0.5 && available > 0,
      );

  if (window.atLeastExpanded) {
    if (hasHero && arrangement == HubMosaicArrangement.centered && count >= 4) {
      final rightCount = count - 2;
      final rightCols = (rightCount / 2).ceil();
      final rightMin = rightCols * minCellWidth + gap * (rightCols - 1);
      final minimum = minHeroWidth + minCellWidth + rightMin + gap * 2;
      if (width >= minimum) {
        final heroWidth = math.min(
          math.max(minHeroWidth, (width - gap * 2) / 3),
          width - gap * 2 - minCellWidth - rightMin,
        );
        final sideRoom = width - gap * 2 - heroWidth;
        final rightWidth = math.max(sideRoom / 2, rightMin);
        final leftWidth = sideRoom - rightWidth;
        final height = math.max(
          available,
          math.max(minHero, minBlock * 2 + gap),
        );
        final centerLeft = leftWidth + gap;
        final rightLeft = centerLeft + heroWidth + gap;
        return done(Rect.fromLTWH(centerLeft, 0, heroWidth, height), [
          ..._fillGrid(Rect.fromLTWH(0, 0, leftWidth, height), 2, 2, 1, gap),
          ..._fillGrid(
            Rect.fromLTWH(rightLeft, 0, rightWidth, height),
            rightCount,
            2,
            rightCols,
            gap,
          ),
        ], height);
      }
    }
    var rows = count <= 1 ? 1 : 2;
    var cols = count == 0 ? 0 : (count / rows).ceil();
    var heroWidth = hasHero
        ? count == 0
              ? width
              : (width - gap) * (count <= 2 ? 2 / 3 : 5 / 12)
        : 0.0;
    if (hasHero && count > 0) {
      // 右边放不下一整排小块：主推块先让出一点宽度，免得为了几 dp 多出一行、把舞台撑得滚动
      final wanted = cols * minCellWidth + gap * (cols - 1);
      final room = width - gap - wanted;
      if (room < heroWidth) {
        heroWidth = math.min(heroWidth, math.max(room, minHeroWidth));
      }
    }
    final gridLeft = hasHero ? heroWidth + gap : 0.0;
    final gridWidth = width - gridLeft;
    if (count > 0 &&
        (gridWidth - gap * (cols - 1)) / cols < minCellWidth - 0.01) {
      cols = math.max(1, ((gridWidth + gap) / (minCellWidth + gap)).floor());
      cols = math.min(cols, count);
      rows = (count / cols).ceil();
    }
    final gridMin = count == 0 ? 0.0 : rows * minBlock + gap * (rows - 1);
    final needed = math.max(hasHero ? minHero : 0.0, gridMin);
    final height = math.max(available, needed);
    return done(
      hasHero ? Rect.fromLTWH(0, 0, heroWidth, height) : null,
      _fillGrid(
        Rect.fromLTWH(gridLeft, 0, gridWidth, height),
        count,
        rows,
        cols,
        gap,
      ),
      height,
    );
  }

  if (window == WindowSizeClass.medium) {
    final cols = width < 2 * minCellWidth + gap ? 1 : 2;
    final rows = count == 0 ? 0 : (count / cols).ceil();
    final gridMin = rows == 0 ? 0.0 : rows * minBlock + gap * (rows - 1);
    final heroMin = hasHero ? minHero : 0.0;
    final between = hasHero && count > 0 ? gap : 0.0;
    final height = math.max(available, heroMin + between + gridMin);
    var heroHeight = 0.0;
    if (hasHero) {
      heroHeight = count == 0
          ? height
          : ((height - gap) / 3)
                .clamp(minHero, math.max(minHero, height - gap - gridMin))
                .toDouble();
    }
    final gridTop = hasHero && count > 0 ? heroHeight + gap : 0.0;
    return done(
      hasHero ? Rect.fromLTWH(0, 0, width, heroHeight) : null,
      _fillGrid(
        Rect.fromLTWH(0, gridTop, width, height - gridTop),
        count,
        rows,
        cols,
        gap,
      ),
      height,
    );
  }

  // compact：单列
  final items = count + (hasHero ? 1 : 0);
  final needed =
      (hasHero ? minHero : 0.0) +
      count * minBlock +
      gap * math.max(0, items - 1);
  final height = math.max(available, needed);
  final extra = height - needed;
  // 多出来的高度，主推块拿三成，其余平分
  final heroHeight = hasHero
      ? minHero + (count == 0 ? extra : extra * 0.3)
      : 0.0;
  final cellHeight = count == 0
      ? 0.0
      : minBlock + (hasHero ? extra * 0.7 : extra) / count;
  var top = 0.0;
  Rect? hero;
  if (hasHero) {
    hero = Rect.fromLTWH(0, 0, width, heroHeight);
    top = heroHeight + gap;
  }
  final cells = <Rect>[];
  for (var i = 0; i < count; i++) {
    cells.add(Rect.fromLTWH(0, top, width, cellHeight));
    top += cellHeight + gap;
  }
  return done(hero, cells, height);
}

/// 把 [count] 个块排进 [rows] × [cols] 的格子：从左到右、从上到下；
/// 多出来的格子让第一块吃掉（横向占几格）。
List<Rect> _fillGrid(Rect area, int count, int rows, int cols, double gap) {
  if (count == 0 || rows == 0 || cols == 0) return const [];
  final cellWidth = (area.width - gap * (cols - 1)) / cols;
  final cellHeight = (area.height - gap * (rows - 1)) / rows;
  final extra = rows * cols - count;
  final firstSpan = math.min(cols, 1 + extra);
  final cells = <Rect>[];
  for (var row = 0; row < rows; row++) {
    var col = 0;
    while (col < cols && cells.length < count) {
      final span = row == 0 && col == 0 ? firstSpan : 1;
      cells.add(
        Rect.fromLTWH(
          area.left + col * (cellWidth + gap),
          area.top + row * (cellHeight + gap),
          cellWidth * span + gap * (span - 1),
          cellHeight,
        ),
      );
      col += span;
    }
  }
  return cells;
}

/// 等大的块网格的行列数：在放得下（每块不小于 [minCellWidth] × [minCellHeight]）的方案里，
/// 取每块的长宽比最接近 [targetAspect] 的；放不下就按宽度定列数，行数照需要（会滚动）。
({int rows, int cols}) chooseGrid({
  required int count,
  required Size area,
  double gap = AppSpacing.xl,
  double minCellWidth = AppSizes.hubCellMinWidth,
  double minCellHeight = AppSizes.hubCellMinHeight,
  double targetAspect = 1.3,
}) {
  if (count <= 0) return (rows: 0, cols: 0);
  ({int rows, int cols})? best;
  var bestScore = double.infinity;
  for (var rows = 1; rows <= count; rows++) {
    final cols = (count / rows).ceil();
    // 最后一行不能是空的
    if ((rows - 1) * cols >= count) continue;
    final cellWidth = (area.width - gap * (cols - 1)) / cols;
    final cellHeight = (area.height - gap * (rows - 1)) / rows;
    if (cellWidth < minCellWidth || cellHeight < minCellHeight) continue;
    final score =
        (math.log(cellWidth / cellHeight) - math.log(targetAspect)).abs() +
        (rows * cols - count) * 0.05;
    if (score < bestScore) {
      bestScore = score;
      best = (rows: rows, cols: cols);
    }
  }
  if (best != null) return best;
  final cols = math.min(
    count,
    math.max(1, ((area.width + gap) / (minCellWidth + gap)).floor()),
  );
  return (rows: (count / cols).ceil(), cols: cols);
}

/// 枢纽页的舞台：一个可选的主推块 + 若干小块，排成一屏装得下的马赛克。
///
/// 块的位置和大小由 [layoutMosaic] 算；装得下时不滚动，装不下（compact、"特大"字号）才滚动。
/// 每个块错开入场（[StaggerIn]）。放进 `Expanded` 里用。
class HubMosaic extends StatelessWidget {
  const HubMosaic({
    super.key,
    this.hero,
    this.blocks = const [],
    this.shortcuts = const [],
    this.arrangement = HubMosaicArrangement.overview,
    this.minBlockHeight = AppSizes.hubBlockMinHeight,
  });

  final HubMosaicArrangement arrangement;
  final double minBlockHeight;

  /// 主推块（整个页面唯一的行动胶囊所在）。
  final Widget? hero;

  /// 小块，最多 6 个。
  final List<Widget> blocks;

  /// 独立快捷卡横排；窄窗口换行，与主舞台共用滚动兜底。
  final List<Widget> shortcuts;

  /// 一屏最多放几个小块。
  static const int maxBlocks = 6;

  @override
  Widget build(BuildContext context) {
    assert(blocks.length <= maxBlocks, '一屏最多 $maxBlocks 个小块，多的要下沉到二级页');
    final window = context.windowSize;
    final insets = HubInsets.of(context);
    final padding = insets.stage;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.max(0.0, constraints.maxWidth - padding.horizontal);
        final columns = math.max(
          1,
          math.min(
            shortcuts.length,
            ((width + insets.gap) /
                    (context.scaled(AppSizes.hubCellMinWidth) + insets.gap))
                .floor(),
          ),
        );
        final rows = (shortcuts.length / columns).ceil();
        final shortcutHeight = context.scaled(AppSizes.hubShortcutMinHeight);
        final footerHeight = rows == 0
            ? 0.0
            : rows * shortcutHeight + (rows - 1) * insets.gap;
        final between = shortcuts.isEmpty ? 0.0 : insets.gap;
        final available = constraints.maxHeight - padding.vertical;
        final layout = layoutMosaic(
          area: Size(width, math.max(0.0, available - footerHeight - between)),
          window: window,
          count: blocks.length,
          hasHero: hero != null,
          arrangement: arrangement,
          gap: insets.gap,
          minBlock: context.scaled(minBlockHeight),
          minHero: context.scaled(AppSizes.hubHeroMinHeight),
        );
        final stage = Padding(
          padding: padding,
          child: SizedBox(
            height: layout.height + between + footerHeight,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < shortcuts.length; i++)
                  Positioned(
                    left: (i % columns) * ((width + insets.gap) / columns),
                    top:
                        layout.height +
                        between +
                        (i ~/ columns) * (shortcutHeight + insets.gap),
                    width: (width - (columns - 1) * insets.gap) / columns,
                    height: shortcutHeight,
                    child: StaggerIn(index: i, child: shortcuts[i]),
                  ),
                if (hero != null && layout.hero != null)
                  Positioned.fromRect(
                    rect: layout.hero!,
                    child: StaggerIn(index: 0, child: hero!),
                  ),
                for (var i = 0; i < blocks.length; i++)
                  Positioned.fromRect(
                    rect: layout.cells[i],
                    child: StaggerIn(
                      index: i + (hero == null ? 0 : 1),
                      child: blocks[i],
                    ),
                  ),
              ],
            ),
          ),
        );
        return layout.height + between + footerHeight > available + 0.5
            ? SingleChildScrollView(child: stage)
            : stage;
      },
    );
  }
}

/// 枢纽页里等大的块网格（章节）：行列数由 [chooseGrid] 按舞台大小定。
class HubGrid extends StatelessWidget {
  const HubGrid({
    super.key,
    required this.children,
    this.padding,
    this.minCellHeight = AppSizes.hubCellMinHeight,
    this.minCellWidth = AppSizes.hubCellMinWidth,
  });

  final List<Widget> children;
  final EdgeInsets? padding;
  final double minCellHeight, minCellWidth;

  @override
  Widget build(BuildContext context) {
    final insets = HubInsets.of(context);
    final padding = this.padding ?? insets.stage;
    return LayoutBuilder(
      builder: (context, constraints) {
        final area = Size(
          constraints.maxWidth - padding.horizontal,
          constraints.maxHeight - padding.vertical,
        );
        final gap = insets.gap;
        final minHeight = context.scaled(minCellHeight);
        final available = area.height.isFinite ? area.height : 0.0;
        final shape = chooseGrid(
          count: children.length,
          area: Size(area.width, available),
          gap: gap,
          minCellHeight: minHeight,
          minCellWidth: context.scaled(minCellWidth),
        );
        if (shape.cols == 0) return const SizedBox.shrink();
        final needed = shape.rows * minHeight + gap * (shape.rows - 1);
        final height = math.max(available, needed);
        final cellWidth = (area.width - gap * (shape.cols - 1)) / shape.cols;
        final cellHeight = (height - gap * (shape.rows - 1)) / shape.rows;
        final stage = Padding(
          padding: padding,
          child: SizedBox(
            height: height,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = 0; i < children.length; i++)
                  Positioned(
                    left: (i % shape.cols) * (cellWidth + gap),
                    top: (i ~/ shape.cols) * (cellHeight + gap),
                    width: cellWidth,
                    height: cellHeight,
                    child: StaggerIn(index: i, child: children[i]),
                  ),
              ],
            ),
          ),
        );
        return needed > available + 0.5 && available > 0
            ? SingleChildScrollView(child: stage)
            : stage;
      },
    );
  }
}
