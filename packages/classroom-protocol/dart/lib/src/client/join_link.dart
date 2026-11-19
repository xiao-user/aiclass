final class JoinLink {
  const JoinLink({
    required this.hosts,
    required this.port,
    required this.lessonId,
    required this.joinToken,
    required this.fingerprint,
  });

  final List<String> hosts;
  final int port;
  final String lessonId;

  final String joinToken;

  final String fingerprint;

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
    if (q['v'] != '1') return null;
    final hosts = (q['h'] ?? '')
        .split(',')
        .where((h) => h.isNotEmpty && _host.hasMatch(h))
        .toList();
    final port = int.tryParse(q['p'] ?? '');
    final lessonId = q['l'] ?? '';
    final joinToken = q['t'] ?? '';
    final fingerprint = q['f'] ?? '';
    if (hosts.isEmpty || port == null || port <= 0 || port > 65535) return null;
    if (!_lesson.hasMatch(lessonId) ||
        !_token.hasMatch(joinToken) ||
        !_fingerprint.hasMatch(fingerprint)) {
      return null;
    }
    return JoinLink(
      hosts: hosts,
      port: port,
      lessonId: lessonId,
      joinToken: joinToken,
      fingerprint: fingerprint,
    );
  }
}
