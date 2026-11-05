import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// 仅选择本机图片，不上传；取消不创建记录。
final mistakeAttachmentPickerProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    final image = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 2048,
      maxHeight: 2048,
      imageQuality: 90,
    );
    return image?.readAsBytes();
  },
);
