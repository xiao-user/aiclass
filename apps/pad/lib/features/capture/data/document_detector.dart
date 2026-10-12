import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:image/image.dart' as img;

import '../domain/capture_models.dart';
import 'paper_edge_finder.dart';

/// 在照片里找出纸张的四个角，作为整页矫正的四个角（capture.md「拍题流程」）。
///
/// 纯 Dart 实现，各平台（含鸿蒙）行为一致。找的是纸的四条边（[PaperEdgeFinder]）：
/// 白纸放在白桌面上、周围有其他东西、几张纸叠在一起时也能找到。
///
/// 先在长边 [workingSize] 的图上找，角点准；找不到时缩到长边 [retrySize] 再找一次：
/// 光线暗、噪点多、有点糊时，淡淡的纸边在大图上断断续续，小图上每个像素是更多像素的
/// 平均，噪点少了，纸边也连起来了。
///
/// 都找不到（纸占满了整张照片、照片里没有纸、纸边实在太淡）时返回 null，由调用方
/// 框整张照片：宁可不框，也不乱框。以前找边失败时改找"最亮的一块"，白纸放在白桌面上时
/// 会把整张桌面框进去（离纸张四角差 35%～40%），所以去掉了。
class DocumentDetector {
  const DocumentDetector({this.workingSize = 512, this.allowPartial = true});

  /// 四角齐全的找不到时，再找只拍到一部分的纸。
  final bool allowPartial;

  /// 在这个尺寸（长边）上检测：角点误差 1 像素左右，也就是 0.2% 左右，速度足够快。
  final int workingSize;

  /// 第一次没找到时，缩到这个尺寸（长边）再找一次。
  static const int retrySize = 256;

  Quad? detect(img.Image image) {
    final small = _shrink(image, workingSize);
    final bases = [
      small,
      if (math.max(small.width, small.height) > retrySize)
        _shrink(small, retrySize),
    ];
    // 先找四个角都拍到的纸，大图、小图都找不到时，再找只拍到一部分的纸（边缘不用重算）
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

  /// [basis] 上的像素坐标换成 0～1。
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
