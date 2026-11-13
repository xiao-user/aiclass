import 'dart:math';

const _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// 帧 ID：ULID（前 10 位毫秒时间，后 16 位随机）。
String ulid(DateTime now, Random random) {
  var time = now.millisecondsSinceEpoch;
  final head = List<String>.filled(10, '0');
  for (var i = 9; i >= 0; i--) {
    head[i] = _crockford[time % 32];
    time ~/= 32;
  }
  final tail = List<String>.generate(16, (_) => _crockford[random.nextInt(32)]);
  return head.join() + tail.join();
}

/// UUID v4（submissionId、installId）。
String uuidV4(Random random) {
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}
