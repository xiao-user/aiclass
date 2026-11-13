/// 二维码里的加入链接（F 第 2 节）：`aiclass-room://join?v=1&h=…&p=…&l=…&t=…&f=…`。
final class JoinLink {
  const JoinLink({
    required this.hosts,
    required this.port,
    required this.lessonId,
    required this.joinToken,
    required this.fingerprint,
  });

  /// 大屏的本机地址，依次尝试。
  final List<String> hosts;
  final int port;
  final String lessonId;

  /// 本节口令（≥ 128 位随机数）。
  final String joinToken;

  /// 大屏证书的 SHA-256（base64url）：只认这一张证书。
  final String fingerprint;

  static final _lesson = RegExp(r'^les_[A-Za-z0-9]{12,32}$');
  static final _token = RegExp(r'^[A-Za-z0-9_-]{22,64}$');
  static final _fingerprint = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static final _host = RegExp(r'^[0-9a-zA-Z.\-:]+$');

  /// 解析扫到的文字；不是加入链接返回 null。
  static JoinLink? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'aiclass-room' || uri.host != 'join') return null;
    final q = uri.queryParameters;
    if (q['v'] != '1') return null;
    final hosts = (q['h'] ?? '').split(',').where((h) => h.isNotEmpty && _host.hasMatch(h)).toList();
    final port = int.tryParse(q['p'] ?? '');
    final lessonId = q['l'] ?? '';
    final joinToken = q['t'] ?? '';
    final fingerprint = q['f'] ?? '';
    if (hosts.isEmpty || port == null || port <= 0 || port > 65535) return null;
    if (!_lesson.hasMatch(lessonId) || !_token.hasMatch(joinToken) || !_fingerprint.hasMatch(fingerprint)) {
      return null;
    }
    return JoinLink(hosts: hosts, port: port, lessonId: lessonId, joinToken: joinToken, fingerprint: fingerprint);
  }
}
