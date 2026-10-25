/// 只规范展示分隔符，不改写识别内容或发送给 Agent 的原始文字。
String circleMathSource(String source) {
  final delimited = source
      .replaceAllMapped(
        RegExp(r'\\\[(.*?)\\\]', dotAll: true),
        (m) => '\$\$${m[1]}\$\$',
      )
      .replaceAllMapped(
        RegExp(r'\\\((.*?)\\\)', dotAll: true),
        (m) => '\$${m[1]}\$',
      );
  String normalizeLines(String part) => part
      .split('\n')
      .map((line) {
        final text = line.trim();
        if (text.isEmpty || text.contains(r'$')) return line;
        final allowed = RegExp(
          r'^[0-9A-Za-z\s\\{}\[\]().,+\-*/=<>^_|:;%×÷−√≤≥παβθ]+$',
        );
        final words = text.replaceAll(RegExp(r'\\[A-Za-z]+'), '');
        final math = RegExp(
          r'\\[A-Za-z]+|[=<>^_+*/×÷−√≤≥]|\d\s*-|^-?\d+(?:[.,]\d+)?$',
        );
        if (allowed.hasMatch(text) &&
            math.hasMatch(text) &&
            !RegExp(r'[A-Za-z]{3,}').hasMatch(words)) {
          return '\$\$$text\$\$';
        }
        return line;
      })
      .join('\n');
  final result = StringBuffer();
  var end = 0;
  for (final match in RegExp(
    r'\$\$[\s\S]*?\$\$|\$[^$]*?\$',
  ).allMatches(delimited)) {
    result.write(normalizeLines(delimited.substring(end, match.start)));
    result.write(match[0]);
    end = match.end;
  }
  result.write(normalizeLines(delimited.substring(end)));
  return result.toString();
}
