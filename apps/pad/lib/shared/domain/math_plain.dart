String mathToPlain(String text) {
  var s = text
      .replaceAll(r'\(', r'$')
      .replaceAll(r'\)', r'$')
      .replaceAll(r'\[', r'$')
      .replaceAll(r'\]', r'$')
      .replaceAll(r'$', '');
  s = s.replaceAllMapped(
    RegExp(r'\\(?:text|mathrm|mathbf|mathit|operatorname)\{([^{}]*)\}'),
    (m) => m[1]!,
  );
  s = s.replaceAll(RegExp(r'\\(?:left|right)(?![A-Za-z])'), '');
  s = s.replaceAllMapped(_operator, (m) => _operators[m[1]!]!);
  s = s.replaceAllMapped(_word, (m) => _words[m[1]!]!);
  s = s.replaceAll(r'\%', '%');
  s = s.replaceAll(RegExp(r'\^\s*\{?\s*°\s*\}?'), '°');

  for (var round = 0; round < 8; round++) {
    final before = s;
    s = _fractions(s);
    s = _roots(s);
    s = _powers(s);
    if (s == before) break;
  }

  s = s.replaceAll(r'\\', ' ').replaceAll(RegExp(r'\\[,;:! ]'), ' ');
  s = s.replaceAll('{', '').replaceAll('}', '');
  return s.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

String _fractions(String s) => s.replaceAllMapped(
  RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}'),
  (m) => '${_atom(m[1]!)}/${_atom(m[2]!)}',
);

String _roots(String s) {
  var out = s.replaceAllMapped(
    RegExp(r'\\sqrt\[(\d+)\]\{([^{}]*)\}'),
    (m) => '${_atom(m[2]!)}^(1/${m[1]})',
  );
  out = out.replaceAllMapped(RegExp(r'\\sqrt\{([^{}]*)\}'), (m) {
    final inner = m[1]!.trim();
    return _isNumberOrLetter(inner) ? '√$inner' : '√($inner)';
  });
  return out.replaceAllMapped(
    RegExp(r'\\sqrt\s*([0-9A-Za-z])'),
    (m) => '√${m[1]}',
  );
}

String _powers(String s) => s.replaceAllMapped(
  RegExp(r'\^\s*(?:\{([^{}]*)\}|(\\[A-Za-z]+|[A-Za-z0-9]))'),
  (m) {
    final exponent = (m[1] ?? m[2]!).trim();
    return switch (exponent) {
      '2' => '²',
      '3' => '³',
      _ when _isAtom(exponent) => '^$exponent',
      _ => '^($exponent)',
    };
  },
);

String _atom(String part) {
  final p = part.trim();
  return _isAtom(p) ? p : '($p)';
}

bool _isNumberOrLetter(String p) =>
    RegExp(r'^\d+(\.\d+)?$').hasMatch(p) || RegExp(r'^[A-Za-zπ]$').hasMatch(p);

bool _isAtom(String p) =>
    RegExp(r'^[-−+]?\d+(\.\d+)?$').hasMatch(p) ||
    RegExp(r'^[A-Za-zπ]$').hasMatch(p) ||
    RegExp(r'^[A-Za-z0-9][²³]$').hasMatch(p) ||
    RegExp(r'^√(?:\d+(?:\.\d+)?|[A-Za-z])$').hasMatch(p) ||
    RegExp(r'^\d+(?:\.\d+)?°$').hasMatch(p) ||
    RegExp(r'^\([^()]*\)$').hasMatch(p);

final _operator = RegExp(
  '[ \\t]*\\\\(${_operators.keys.join('|')})(?![A-Za-z])[ \\t]*',
);

final _word = RegExp('\\\\(${_words.keys.join('|')})(?![A-Za-z])');

const _operators = <String, String>{
  'times': '×',
  'div': '÷',
  'cdot': '×',
  'pm': '±',
  'mp': '∓',
  'leq': '≤',
  'leqslant': '≤',
  'le': '≤',
  'geq': '≥',
  'geqslant': '≥',
  'ge': '≥',
  'neq': '≠',
  'ne': '≠',
  'approx': '≈',
  'pi': 'π',
  'circ': '°',
  'degree': '°',
  'infty': '∞',
  'angle': '∠',
  'triangle': '△',
  'perp': '⊥',
  'parallel': '∥',
};

const _words = <String, String>{
  'because': '∵',
  'therefore': '∴',
  'quad': ' ',
  'qquad': ' ',
  'cdots': '…',
  'ldots': '…',
  'dots': '…',
};
