import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';

@immutable
class BoardWriteProgress {
  const BoardWriteProgress(this.progress, this.showPen);

  final double progress;
  final bool showPen;
}

/// 在完整排版上显现板书，笔尖跟随可见内容的末尾，不参与文字换行。
/// 进度由播放器传入；组件没有自己的计时器，暂停和重看不会产生第二条时间轴。
class BoardWriting extends MultiChildRenderObjectWidget {
  BoardWriting({
    super.key,
    required Widget child,
    required this.progress,
    required this.showPen,
    required this.formula,
    this.writing,
  }) : super(
         children: [
           child,
           Image.asset(
             'assets/art/explain-pencil.png',
             width: AppSizes.explainPencilWidth,
             height: AppSizes.explainPencilHeight,
             fit: BoxFit.fill,
             cacheWidth: 256,
             excludeFromSemantics: true,
           ),
         ],
       );

  final double progress;
  final bool showPen;
  final bool formula;
  final ValueListenable<BoardWriteProgress>? writing;

  @override
  RenderBoardWriting createRenderObject(BuildContext context) =>
      RenderBoardWriting(progress, showPen, formula, writing);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderBoardWriting renderObject,
  ) {
    renderObject.update(progress, showPen, formula, writing);
  }
}

class _BoardWritingParentData extends ContainerBoxParentData<RenderBox> {}

class RenderBoardWriting extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BoardWritingParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BoardWritingParentData> {
  RenderBoardWriting(
    this._staticProgress,
    this._staticShowPen,
    this._formula,
    this._writing,
  );

  double _staticProgress;
  bool _staticShowPen;
  bool _formula;
  ValueListenable<BoardWriteProgress>? _writing;

  double get _progress => _writing?.value.progress ?? _staticProgress;
  bool get _showPen => _writing?.value.showPen ?? _staticShowPen;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _writing?.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _writing?.removeListener(markNeedsPaint);
    super.detach();
  }

  // 该透明 PNG 的实际笔尖位于画布的 (35%, 73%)，不能以图片外框对齐文字。
  static const _tip = Offset(
    AppSizes.explainPencilWidth * 0.35,
    AppSizes.explainPencilHeight * 0.73,
  );

  Offset _cursor = Offset.zero;

  /// 笔尖在本组件坐标系中的位置，供几何验收使用。
  Offset get cursorOffset => _cursor;

  void update(
    double progress,
    bool showPen,
    bool formula,
    ValueListenable<BoardWriteProgress>? writing,
  ) {
    if (_writing != writing) {
      if (attached) _writing?.removeListener(markNeedsPaint);
      _writing = writing;
      if (attached) _writing?.addListener(markNeedsPaint);
    }
    _staticProgress = progress;
    _staticShowPen = showPen;
    _formula = formula;
    markNeedsPaint();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BoardWritingParentData) {
      child.parentData = _BoardWritingParentData();
    }
  }

  // 只预留笔身向右伸出的空间；笔不会作为一个字挤到下一行。
  BoxConstraints _bodyConstraints(BoxConstraints constraints) =>
      constraints.deflate(const EdgeInsets.only(right: AppSpacing.xl));

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final body = firstChild!.getDryLayout(_bodyConstraints(constraints));
    return constraints.constrain(Size(body.width + AppSpacing.xl, body.height));
  }

  @override
  void performLayout() {
    final body = firstChild!;
    body.layout(_bodyConstraints(constraints), parentUsesSize: true);
    lastChild!.layout(
      const BoxConstraints.tightFor(
        width: AppSizes.explainPencilWidth,
        height: AppSizes.explainPencilHeight,
      ),
    );
    size = constraints.constrain(
      Size(body.size.width + AppSpacing.xl, body.size.height),
    );
  }

  RenderParagraph? _paragraph(RenderObject object) {
    if (object is RenderParagraph) return object;
    RenderParagraph? found;
    object.visitChildren((child) => found ??= _paragraph(child));
    return found;
  }

  /// 文字按字形簇显现；行内公式使用真实占位框，不切开 LaTeX 源码。
  ({Path clip, Offset cursor}) _textGeometry(RenderParagraph paragraph) {
    final text = paragraph.text.toPlainText(includeSemanticsLabels: false);
    final chars = text.characters.toList();
    final count = (chars.length * _progress.clamp(0.0, 1.0)).floor();
    final end = chars.take(count).join().length;
    final origin = paragraph.localToGlobal(Offset.zero, ancestor: this);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: end),
      boxHeightStyle: ui.BoxHeightStyle.max,
    );
    final clip = Path();
    for (final box in boxes) {
      clip.addRect(box.toRect().shift(origin));
    }
    final caret = paragraph.getOffsetForCaret(
      TextPosition(offset: end, affinity: TextAffinity.upstream),
      Rect.zero,
    );
    // 首行的基线偏移可平移到当前行，避免把笔尖对齐到字体上方。
    final baseline =
        paragraph.getDistanceToBaseline(TextBaseline.alphabetic) ??
        paragraph.size.height;
    return (clip: clip, cursor: origin + caret + Offset(0, baseline));
  }

  @override
  Rect get paintBounds => super.paintBounds.expandToInclude(
    _showPen
        ? (_cursor - _tip) &
              const Size(
                AppSizes.explainPencilWidth,
                AppSizes.explainPencilHeight,
              )
        : Rect.zero,
  );

  @override
  void paint(PaintingContext context, Offset offset) {
    final body = firstChild!;
    // 独立公式整体排版后沿水平方向显现，分式/根号始终使用正确的数学排版。
    final paragraph = _formula ? null : _paragraph(body);
    final geometry = paragraph == null
        ? (
            clip: Path()
              ..addRect(
                Rect.fromLTWH(
                  0,
                  0,
                  body.size.width * _progress.clamp(0.0, 1.0),
                  body.size.height,
                ),
              ),
            cursor: Offset(
              body.size.width * _progress.clamp(0.0, 1.0),
              body.getDistanceToBaseline(TextBaseline.alphabetic) ??
                  body.size.height * 0.8,
            ),
          )
        : _textGeometry(paragraph);
    _cursor = geometry.cursor;
    if (_progress >= 1) {
      context.paintChild(body, offset);
    } else if (_progress > 0) {
      context.pushClipPath(
        needsCompositing,
        offset,
        Offset.zero & size,
        geometry.clip,
        (context, offset) => context.paintChild(body, offset),
      );
    }
    if (_showPen) context.paintChild(lastChild!, offset + _cursor - _tip);
  }
}
