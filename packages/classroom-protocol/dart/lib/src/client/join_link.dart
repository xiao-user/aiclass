final class JoinLink {
  const JoinLink({
    required this.hosts,
    required this.port,
    required this.lessonId,
    required this.joinToken,
    required this.fingerprint,
    this.publicTls = false,
  });

  final List<String> hosts;
  final int port;
  final String lessonId;

  final String joinToken;

  final String fingerprint;
  final bool publicTls;

  String get bindingScope => publicTls
      ? Uri(scheme: 'https', host: hosts.single, port: port).origin
      : fingerprint;

  static final _lesson = RegExp(r'^les_[A-Za-z0-9]{12,32}$');
  static final _token = RegExp(r'^[A-Za-z0-9_-]{22,64}$');
  static final _fingerprint = RegExp(r'^[A-Za-z0-9_-]{43}$');
  static final _host = RegExp(r'^[0-9a-zA-Z.\-:]+$');

  static JoinLink? parse(String text) {
    final uri = Uri.tryParse(text.trim());
    if (uri == null || uri.scheme != 'aiclass-room' || uri.host != 'join') {
      return null;
    }
    final q = uri.queryParameters;
    final lessonId = q['l'] ?? '';
    final joinToken = q['t'] ?? '';
    if (!_lesson.hasMatch(lessonId) || !_token.hasMatch(joinToken)) return null;
    if (q['v'] == '2') {
      final origin = Uri.tryParse(q['o'] ?? '');
      if (origin == null ||
          origin.scheme != 'https' ||
          origin.host.isEmpty ||
          origin.userInfo.isNotEmpty ||
          origin.path.isNotEmpty ||
          origin.hasQuery ||
          origin.hasFragment ||
          origin.port <= 0 ||
          origin.port > 65535) {
        return null;
      }
      return JoinLink(
        hosts: [origin.host],
        port: origin.port,
        lessonId: lessonId,
        joinToken: joinToken,
        fingerprint: '',
        publicTls: true,
      );
    }
    if (q['v'] != '1') return null;
    final hosts = (q['h'] ?? '')
        .split(',')
        .where((h) => h.isNotEmpty && _host.hasMatch(h))
        .toList();
    final port = int.tryParse(q['p'] ?? '');
    final fingerprint = q['f'] ?? '';
    if (hosts.isEmpty || port == null || port <= 0 || port > 65535) return null;
    if (!_fingerprint.hasMatch(fingerprint)) return null;
    return JoinLink(
      hosts: hosts,
      port: port,
      lessonId: lessonId,
      joinToken: joinToken,
      fingerprint: fingerprint,
    );
  }
}
