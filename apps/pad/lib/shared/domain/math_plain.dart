/// 把网关转写出来的 LaTeX 化成键盘上能打出来的写法（草稿纸识别，docs/product/features/tutor.md「草稿纸识别」）。
///
/// 转写的文字要放进输入框，由学生核对、修改：`$\frac{1}{2}$` 对学生没有意义，`1/2` 才是他们会打的。
/// 目标写法是练习和讲题的判分本来就认的那一套（网关 `normalize_math`）：`/`、`√`、`²`、`×`、`÷`、`π`。
/// 不认识的命令原样保留，不丢字。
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
  // `x^{\circ}`、`30^\circ` 的度数符号：不带指数记号
  s = s.replaceAll(RegExp(r'\^\s*\{?\s*°\s*\}?'), '°');

  // 分式、根号、乘方可以互相嵌套（根号里有分式，指数是分式……）：由里向外反复替换到不再变
  for (var round = 0; round < 8; round++) {
    final before = s;
    s = _fractions(s);
    s = _roots(s);
    s = _powers(s);
    if (s == before) break;
  }

  s = s.replaceAll(r'\\', ' ').replaceAll(RegExp(r'\\[,;:! ]'), ' ');
  // 只剩分组用的花括号：去掉
  s = s.replaceAll('{', '').replaceAll('}', '');
  return s.replaceAll(RegExp(r'[ \t]+'), ' ').trim();
}

/// `\frac{a}{b}` → `a/b`；分子分母不是一个整体（有运算符、空格）时加括号。
String _fractions(String s) => s.replaceAllMapped(
  RegExp(r'\\[dt]?frac\{([^{}]*)\}\{([^{}]*)\}'),
  (m) => '${_atom(m[1]!)}/${_atom(m[2]!)}',
);

/// `\sqrt{x}` → `√x`（x 是一个数或一个字母）或 `√(…)`；`\sqrt[3]{x}` → `x^(1/3)`。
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

/// `x^{2}`、`x^2` → `x²`；别的指数写成 `x^n` / `x^(…)`。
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

/// 分式、根号里的一块：已经是一个整体（数、字母、带括号的）就原样，否则加括号。
String _atom(String part) {
  final p = part.trim();
  return _isAtom(p) ? p : '($p)';
}

bool _isNumberOrLetter(String p) =>
    RegExp(r'^\d+(\.\d+)?$').hasMatch(p) || RegExp(r'^[A-Za-zπ]$').hasMatch(p);

bool _isAtom(String p) =>
    // 数（可带正负号）、一个字母或 π
    RegExp(r'^[-−+]?\d+(\.\d+)?$').hasMatch(p) ||
    RegExp(r'^[A-Za-zπ]$').hasMatch(p) ||
    // 平方、立方，根号，度数
    RegExp(r'^[A-Za-z0-9][²³]$').hasMatch(p) ||
    RegExp(r'^√(?:\d+(?:\.\d+)?|[A-Za-z])$').hasMatch(p) ||
    RegExp(r'^\d+(?:\.\d+)?°$').hasMatch(p) ||
    // 一对括号包住的整体（里面没有别的括号）
    RegExp(r'^\([^()]*\)$').hasMatch(p);

/// 运算、关系符号（`\times`、`\leq`……）：命令前后的空白去掉（`a \leq b` → `a≤b`）。
/// 命令后面不能紧跟字母，`\le` 才不会吃掉 `\left`、`\newline` 里的 `\ne`；表里没有的命令不动。
final _operator = RegExp(
  '[ \\t]*\\\\(${_operators.keys.join('|')})(?![A-Za-z])[ \\t]*',
);

/// 像字一样的符号（`\because`、`\quad`）：前后的空白照旧。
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
