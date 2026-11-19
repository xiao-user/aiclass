import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../tokens.dart';

class HubEdgeFade extends SingleChildRenderObjectWidget {
  const HubEdgeFade({
    super.key,
    required Widget child,
    this.left = false,
    this.top = false,
    this.right = false,
    this.bottom = false,
    this.extent = AppSpacing.xxl,
  }) : super(child: child);

  final bool left, top, right, bottom;

  final double extent;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEdgeFade(
    left: left,
    top: top,
    right: right,
    bottom: bottom,
    extent: extent,
  );

  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderEdgeFade)
      ..left = left
      ..top = top
      ..right = right
      ..bottom = bottom
      ..extent = extent;
  }
}

class _FadeShader {
  Shader? _shader;
  double _length = -1;
  bool _start = false, _end = false;
  double _extent = -1;
  Axis? _axis;

  static const _clear = AppPalette.transparent;
  static const _solid = AppPalette.black;

  Shader of(
    Axis axis,
    Size size, {
    required bool start,
    required bool end,
    required double extent,
  }) {
    final length = axis == Axis.horizontal ? size.width : size.height;
    final cached = _shader;
    if (cached != null &&
        _axis == axis &&
        _length == length &&
        _start == start &&
        _end == end &&
        _extent == extent) {
      return cached;
    }
    cached?.dispose();
    final fraction = length <= 0 ? 0.0 : math.min(extent / length, 0.5);
    _axis = axis;
    _length = length;
    _start = start;
    _end = end;
    _extent = extent;
    return _shader = LinearGradient(
      begin: axis == Axis.horizontal
          ? Alignment.centerLeft
          : Alignment.topCenter,
      end: axis == Axis.horizontal
          ? Alignment.centerRight
          : Alignment.bottomCenter,
      colors: [start ? _clear : _solid, _solid, _solid, end ? _clear : _solid],
      stops: [0, start ? fraction : 0, end ? 1 - fraction : 1, 1],
    ).createShader(Offset.zero & size);
  }

  void dispose() {
    _shader?.dispose();
    _shader = null;
  }
}

class _RenderEdgeFade extends RenderProxyBox {
  _RenderEdgeFade({
    required this._left,
    required this._top,
    required this._right,
    required this._bottom,
    required this._extent,
  });

  bool _left, _top, _right, _bottom;
  double _extent;

  final _horizontalLayer = LayerHandle<ShaderMaskLayer>();
  final _verticalLayer = LayerHandle<ShaderMaskLayer>();
  final _horizontalShader = _FadeShader();
  final _verticalShader = _FadeShader();

  bool get _horizontal => _left || _right;
  bool get _vertical => _top || _bottom;

  @override
  bool get alwaysNeedsCompositing =>
      child != null && (_horizontal || _vertical);

  void _changed(bool wasComposited) {
    if (wasComposited != alwaysNeedsCompositing) {
      markNeedsCompositingBitsUpdate();
    }
    markNeedsPaint();
  }

  set left(bool value) {
    if (value == _left) return;
    final was = alwaysNeedsCompositing;
    _left = value;
    _changed(was);
  }

  set top(bool value) {
    if (value == _top) return;
    final was = alwaysNeedsCompositing;
    _top = value;
    _changed(was);
  }

  set right(bool value) {
    if (value == _right) return;
    final was = alwaysNeedsCompositing;
    _right = value;
    _changed(was);
  }

  set bottom(bool value) {
    if (value == _bottom) return;
    final was = alwaysNeedsCompositing;
    _bottom = value;
    _changed(was);
  }

  set extent(double value) {
    if (value == _extent) return;
    _extent = value;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) {
      _horizontalLayer.layer = null;
      _verticalLayer.layer = null;
      return;
    }

    void paintVertical(PaintingContext context, Offset offset) {
      if (!_vertical) {
        _verticalLayer.layer = null;
        context.paintChild(child, offset);
        return;
      }
      final layer = _verticalLayer.layer ??= ShaderMaskLayer();
      layer
        ..shader = _verticalShader.of(
          Axis.vertical,
          size,
          start: _top,
          end: _bottom,
          extent: _extent,
        )
        ..maskRect = offset & size
        ..blendMode = BlendMode.dstIn;
      context.pushLayer(layer, (c, o) => c.paintChild(child, o), offset);
    }

    if (!_horizontal) {
      _horizontalLayer.layer = null;
      paintVertical(context, offset);
      return;
    }
    final layer = _horizontalLayer.layer ??= ShaderMaskLayer();
    layer
      ..shader = _horizontalShader.of(
        Axis.horizontal,
        size,
        start: _left,
        end: _right,
        extent: _extent,
      )
      ..maskRect = offset & size
      ..blendMode = BlendMode.dstIn;
    context.pushLayer(layer, paintVertical, offset);
  }

  @override
  void dispose() {
    _horizontalLayer.layer = null;
    _verticalLayer.layer = null;
    _horizontalShader.dispose();
    _verticalShader.dispose();
    super.dispose();
  }
}
