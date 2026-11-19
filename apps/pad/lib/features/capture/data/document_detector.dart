import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:image/image.dart' as img;

import '../domain/capture_models.dart';
import 'paper_edge_finder.dart';

class DocumentDetector {
  const DocumentDetector({this.workingSize = 512, this.allowPartial = true});

  final bool allowPartial;

  final int workingSize;

  static const int retrySize = 256;

  Quad? detect(img.Image image) {
    final small = _shrink(image, workingSize);
    final bases = [
      small,
      if (math.max(small.width, small.height) > retrySize)
        _shrink(small, retrySize),
    ];
    final searches = <PaperEdgeSearch>[];
    for (final basis in bases) {
      final search = const PaperEdgeFinder().search(basis);
      final corners = search.full().corners;
      if (corners != null) return _normalized(corners, basis);
      searches.add(search);
    }
    if (!allowPartial) return null;
    for (var i = 0; i < bases.length; i++) {
      final corners = searches[i].partial().corners;
      if (corners != null) return _normalized(corners, bases[i]);
    }
    return null;
  }

  static img.Image _shrink(img.Image image, int size) {
    final scale = size / math.max(image.width, image.height);
    if (scale >= 1) return image;
    return img.copyResize(
      image,
      width: math.max(1, (image.width * scale).round()),
      height: math.max(1, (image.height * scale).round()),
      interpolation: img.Interpolation.average,
    );
  }

  static Quad _normalized(List<Offset> corners, img.Image basis) {
    final w = basis.width;
    final h = basis.height;
    Offset normalized(Offset p) => Offset(
      ((p.dx + 0.5) / w).clamp(0.0, 1.0),
      ((p.dy + 0.5) / h).clamp(0.0, 1.0),
    );
    return Quad(
      normalized(corners[0]),
      normalized(corners[1]),
      normalized(corners[2]),
      normalized(corners[3]),
    );
  }
}
