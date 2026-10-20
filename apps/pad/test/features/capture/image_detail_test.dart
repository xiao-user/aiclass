import 'dart:typed_data';

import 'package:aiclass_pad/core/error/app_exception.dart';
import 'package:aiclass_pad/features/capture/data/image_pipeline.dart';
import 'package:aiclass_pad/features/capture/domain/capture_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  const pipeline = ImagePipeline();
  const full = Quad(Offset.zero, Offset(1, 0), Offset(1, 1), Offset(0, 1));

  Future<PreparedImage> prepare(Uint8List bytes) async {
    final prepared = await pipeline.prepare(bytes);
    addTearDown(prepared.source.dispose);
    return prepared;
  }

  test('源图只保留到拍题结束：释放会取消在途处理，旧句柄不能再读', () async {
    final prepared = await prepare(
      img.encodePng(img.Image(width: 160, height: 120)),
    );
    final processing = pipeline.process(prepared, full);
    final cancelled = expectLater(
      processing,
      throwsA(isA<CancelledException>()),
    );
    prepared.source.dispose();
    prepared.source.dispose();
    await cancelled;
    await expectLater(
      pipeline.process(prepared, full),
      throwsA(isA<CancelledException>()),
    );
    await expectLater(
      pipeline.rotateClockwise(prepared),
      throwsA(isA<CancelledException>()),
    );
  });

  test('无效图片返回应用异常，下一次准备仍能成功', () async {
    await expectLater(
      pipeline.prepare(Uint8List(8)),
      throwsA(isA<AppException>()),
    );
    final prepared = await prepare(
      img.encodePng(img.Image(width: 80, height: 64)),
    );
    expect((await pipeline.process(prepared, full)).width, 80);
  });

  for (final indexed in [false, true]) {
    test('${indexed ? '调色板' : 'RGBA'} PNG：透明纸面合成白底，半透明和不透明笔画仍在', () async {
      final photo = img.Image(
        width: 128,
        height: 96,
        numChannels: 4,
        withPalette: indexed,
      );
      if (indexed) {
        photo.palette!
          ..setRgba(0, 0, 0, 0, 0)
          ..setRgba(1, 30, 30, 30, 255)
          ..setRgba(2, 0, 0, 0, 128);
      }
      for (var y = 24; y < 72; y++) {
        for (var x = 24; x < 104; x++) {
          if (indexed) {
            photo.setPixelIndex(x, y, x < 64 ? 1 : 2);
          } else {
            photo.setPixelRgba(
              x,
              y,
              x < 64 ? 30 : 0,
              x < 64 ? 30 : 0,
              x < 64 ? 30 : 0,
              x < 64 ? 255 : 128,
            );
          }
        }
      }
      final raw = img.encodePng(photo);
      expect(img.decodePng(raw)!.hasPalette, indexed);
      final prepared = await prepare(raw);
      final processed = await pipeline.process(prepared, full, enhance: false);
      final result = img.decodeJpg(processed.bytes)!;
      expect(result.getPixel(8, 8).r, greaterThanOrEqualTo(250));
      expect(result.getPixel(40, 40).r, closeTo(30, 4));
      expect(result.getPixel(80, 40).r, closeTo(127, 4));
    });
  }

  for (final indexed in [false, true]) {
    test('${indexed ? '调色板 RGB' : '16 位 RGB'} PNG：正式源像素保留正确颜色和位置', () async {
      final photo = img.Image(
        width: 128,
        height: 96,
        format: indexed ? img.Format.uint8 : img.Format.uint16,
        withPalette: indexed,
      );
      if (indexed) {
        photo.palette!
          ..setRgb(0, 230, 220, 210)
          ..setRgb(1, 180, 40, 70);
      }
      for (var y = 0; y < photo.height; y++) {
        for (var x = 0; x < photo.width; x++) {
          final ink = x >= 24 && x < 104 && y >= 24 && y < 72;
          if (indexed) {
            photo.setPixelIndex(x, y, ink ? 1 : 0);
          } else {
            photo.setPixelRgb(
              x,
              y,
              (ink ? 180 : 230) * 257,
              (ink ? 40 : 220) * 257,
              (ink ? 70 : 210) * 257,
            );
          }
        }
      }
      final raw = img.encodePng(photo);
      final decoded = img.decodePng(raw)!;
      expect(decoded.hasPalette, indexed);
      if (!indexed) expect(decoded.bitsPerChannel, 16);
      final prepared = await prepare(raw);
      final result = img.decodeJpg(
        (await pipeline.process(prepared, full, enhance: false)).bytes,
      )!;
      final ink = result.getPixel(40, 40);
      expect(ink.r, closeTo(180, 4));
      expect(ink.g, closeTo(40, 4));
      expect(ink.b, closeTo(70, 4));
      expect(result.getPixel(8, 8).r, closeTo(230, 4));
    });
  }

  test('高分辨率照片：预览缩小，正式整页仍输出 3000，重新框题取回源图细点线', () async {
    const width = 3200, height = 1200;
    const left = 1232, top = 448, cropWidth = 256, cropHeight = 128;
    final photo = img.Image(width: width, height: height)
      ..clear(img.ColorRgb8(220, 220, 220));
    // 稀疏的细线、点、小上标，位于整页中一个很小的区域。
    for (var x = 24; x < 224; x++) {
      photo.setPixelRgb(left + x, top + 40, 150, 150, 150);
    }
    for (var y = 20; y < 100; y++) {
      photo.setPixelRgb(left + 72, top + y, 150, 150, 150);
      photo.setPixelRgb(left + 104 + y ~/ 2, top + y, 150, 150, 150);
    }
    photo.setPixelRgb(left + 51, top + 75, 150, 150, 150);
    photo.setPixelRgb(left + 190, top + 28, 150, 150, 150);
    photo.setPixelRgb(left + 191, top + 28, 150, 150, 150);
    final raw = img.encodePng(photo);
    final prepared = await prepare(raw);
    expect(prepared.width, ImagePipeline.previewMaxSide);
    expect(prepared.sourceWidth, width);
    expect(prepared.sourceHeight, height);

    final page = await pipeline.process(prepared, full, enhance: false);
    expect(page.width, 3000);
    expect(page.height, 1125);
    expect(img.decodeJpg(page.bytes)!.width, 3000);

    const quad = Quad(
      Offset(left / width, top / height),
      Offset((left + cropWidth) / width, top / height),
      Offset((left + cropWidth) / width, (top + cropHeight) / height),
      Offset(left / width, (top + cropHeight) / height),
    );
    final cropped = await pipeline.process(
      prepared,
      quad,
      enhance: false,
      filterDisplay: true,
    );
    expect(cropped.width, cropWidth);
    expect(cropped.height, cropHeight);
    // 对照从源图直接裁取、只编码一次的结果：预览 JPEG 没有混进正式链路。
    final reference = img.copyCrop(
      photo,
      x: left,
      y: top,
      width: cropWidth,
      height: cropHeight,
    );
    expect(
      cropped.bytes,
      orderedEquals(
        img.encodeJpg(reference, quality: ImagePipeline.uploadJpegQuality),
      ),
    );
    final display = img.decodeJpg(cropped.displayBytes!)!;
    expect(display.width, cropWidth);
    expect(display.height, cropHeight);
    expect(display.getPixel(51, 75).r, lessThan(150), reason: '孤立的小数点仍清晰');
    expect(display.getPixel(190, 28).r, lessThan(150), reason: '小上标仍清晰');
    for (var x = 30; x < 220; x++) {
      expect(display.getPixel(x, 40).r, lessThan(155), reason: '1 像素分数线不断');
    }
    expect(display.getPixel(30, 45).r, greaterThan(245));
  });

  test('手动旋转：四个方向都裁同一区域、输出对应方向；转一圈没有累计压缩', () async {
    const width = 360, height = 240;
    final photo = img.Image(width: width, height: height)
      ..clear(img.ColorRgb8(225, 220, 205));
    for (var y = 48; y < 144; y++) {
      for (var x = 60; x < 188; x++) {
        final v = (x * 11 + y * 17) % 160 + 30;
        photo.setPixelRgb(x, y, v, v ~/ 2, 220 - v ~/ 3);
      }
    }
    var prepared = await prepare(img.encodePng(photo));
    final initial = prepared;
    var quad = const Quad(
      Offset(60 / width, 48 / height),
      Offset(188 / width, 48 / height),
      Offset(188 / width, 144 / height),
      Offset(60 / width, 144 / height),
    );
    final region = img.copyCrop(photo, x: 60, y: 48, width: 128, height: 96);
    for (var rotation = 0; rotation < 4; rotation++) {
      final processed = await pipeline.process(prepared, quad, enhance: false);
      final expected = img.copyRotate(region, angle: rotation * 90);
      expect(processed.width, expected.width);
      expect(processed.height, expected.height);
      expect(
        processed.bytes,
        orderedEquals(
          img.encodeJpg(expected, quality: ImagePipeline.uploadJpegQuality),
        ),
        reason: '旋转 $rotation 次后仍从同一区域的源像素一次取样',
      );
      final rotated = await pipeline.rotateClockwise(prepared);
      expect(rotated.source, same(initial.source));
      prepared = rotated;
      quad = quad.rotatedClockwise();
    }
    expect(prepared.bytes, orderedEquals(initial.bytes));
    expect(prepared.width, initial.width);
    expect(prepared.height, initial.height);
    expect(prepared.rotation, 0);
  });

  test('EXIF 转正与焦距：缩小的预览和正式源图方向一致，90° 旋转不改变比例', () async {
    final photo = img.Image(width: 2800, height: 700)
      ..clear(img.ColorRgb8(220, 220, 220));
    img.fillRect(
      photo,
      x1: 0,
      y1: 0,
      x2: 350,
      y2: 175,
      color: img.ColorRgb8(180, 30, 40),
    );
    photo.exif.imageIfd.orientation = 6;
    photo.exif.exifIfd[0xA405] = 24;
    final raw = img.encodeJpg(photo, quality: 95);
    final prepared = await prepare(raw);
    expect(prepared.sourceWidth, 700);
    expect(prepared.sourceHeight, 2800);
    expect(prepared.width, 480);
    expect(prepared.height, 1920);
    final output = await pipeline.process(prepared, full, enhance: false);
    expect(output.width, 700);
    expect(output.height, 2800);
    final image = img.decodeJpg(output.bytes)!;
    final color = image.getPixel(650, 100);
    expect(color.r - color.g, greaterThan(100));

    final rotated = await pipeline.rotateClockwise(prepared);
    final turned = await pipeline.process(rotated, full, enhance: false);
    expect(turned.width, output.height);
    expect(turned.height, output.width);
    expect(rotated.focalLength, prepared.focalLength);
  });

  test('正式处理不依赖预览 JPEG：预览无法解码也能从源像素取图', () async {
    final source = img.Image(width: 80, height: 64)
      ..clear(img.ColorRgb8(30, 100, 160));
    final original = await prepare(img.encodePng(source));
    final prepared = PreparedImage(
      bytes: Uint8List(1),
      width: original.width,
      height: original.height,
      source: original.source,
      sourceWidth: original.sourceWidth,
      sourceHeight: original.sourceHeight,
    );
    final result = await pipeline.process(prepared, full, enhance: false);
    expect(
      result.bytes,
      orderedEquals(
        img.encodeJpg(source, quality: ImagePipeline.uploadJpegQuality),
      ),
    );
  });
}
