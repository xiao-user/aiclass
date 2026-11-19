import 'dart:math' as math;

import 'package:flutter/foundation.dart';

@immutable
class SpokenText {
  const SpokenText._(this.text, this._source);

  final String text;

  final List<int> _source;

  factory SpokenText.of(String say) {
    final runes = say.runes.toList();
    final out = StringBuffer();
    final source = <int>[];
    void put(String text, int at) {
      out.write(text);
      for (var k = 0; k < text.length; k++) {
        source.add(at);
      }
    }

    final formulas = formulaRanges(runes);
    var i = 0;
    while (i < runes.length) {
      final formula = formulas.where((r) => r.$1 == i).firstOrNull;
      if (formula != null) {
        final (start, end) = formula;
        final delimiter = _isDouble(runes, start) ? 2 : 1;
        final closed =
            end - delimiter >= start + delimiter &&
            runes.sublist(end - delimiter, end).every((r) => r == 0x24);
        final latex = String.fromCharCodes(
          runes.sublist(start + delimiter, closed ? end - delimiter : end),
        );
        final spoken = latexToSpeech(latex);
        for (var k = 0; k < spoken.length; k++) {
          out.write(spoken[k]);
          source.add(start + (k * (end - start) / spoken.length).floor());
        }
        i = end;
        continue;
      }
      final c = String.fromCharCode(runes[i]);
      if (c == r'\') {
        i += i + 1 < runes.length && runes[i + 1] == 0x24 ? 2 : 1;
        continue;
      }
      if (c == '*' && i + 1 < runes.length && runes[i + 1] == 0x2A) {
        i += 2;
        continue;
      }
      put(_plainSymbols[c] ?? c, i);
      i++;
    }
    source.add(runes.length);
    return SpokenText._(out.toString(), List.unmodifiable(source));
  }

  int sourceAt(int index) => _source[index.clamp(0, text.length)];

  int indexOf(int chars) {
    for (var i = 0; i < text.length; i++) {
      if (_source[i] >= chars) return i;
    }
    return text.length;
  }
}

const _plainSymbols = {
  '×': '乘',
  '÷': '除以',
  '≈': '约等于',
  '≠': '不等于',
  '≤': '小于等于',
  '≥': '大于等于',
  '∠': '角',
  '△': '三角形',
  '°': '度',
};

bool _isDouble(List<int> runes, int start) =>
    start + 1 < runes.length &&
    runes[start] == 0x24 &&
    runes[start + 1] == 0x24;

List<(int, int)> formulaRanges(List<int> runes) {
  final out = <(int, int)>[];
  var i = 0;
  while (i < runes.length) {
    if (runes[i] == 0x5C) {
      i += 2;
      continue;
    }
    if (runes[i] != 0x24) {
      i++;
      continue;
    }
    final delimiter = _isDouble(runes, i) ? 2 : 1;
    var k = i + delimiter;
    while (k < runes.length &&
        !(runes[k] == 0x24 &&
            (delimiter == 1 ||
                (k + 1 < runes.length && runes[k + 1] == 0x24)))) {
      k += runes[k] == 0x5C ? 2 : 1;
    }
    final end = math.min(k + delimiter, runes.length);
    out.add((i, end));
    i = end;
  }
  return out;
}

int explainSpokenSplit(String say, int chars) {
  final runes = say.runes.toList();
  if (chars <= 0) return 0;
  if (chars >= runes.length) return say.length;
  var split = chars;
  for (final (start, end) in formulaRanges(runes)) {
    if (start < split && split < end) {
      split = end;
      break;
    }
  }
  return String.fromCharCodes(runes.take(split)).length;
}

int explainResumeFrom(String say, int chars) {
  final runes = say.runes.toList();
  final limit = chars.clamp(0, runes.length);
  final formulas = formulaRanges(runes);
  for (var i = limit - 1; i >= 0; i--) {
    if (!_pauses.contains(String.fromCharCode(runes[i]))) continue;
    if (formulas.any((r) => r.$1 <= i && i < r.$2)) continue;
    return i + 1;
  }
  return 0;
}

const _pauses = {'，', '。', '；', '：', '！', '？', ',', ';', ':', '!', '?', '、'};

bool explainVoiceOnEntry({
  required bool parentAllows,
  required bool remembered,
  required bool quietHours,
  required bool screenReader,
}) => parentAllows && remembered && !quietHours && !screenReader;

String latexToSpeech(String latex) {
  final percent = latex.replaceAllMapped(
    RegExp(r'(\d+(?:\.\d+)?)\s*\\?%'),
    (m) => '百分之${m[1]}',
  );
  return _LatexReader(percent).read().trim();
}

const _symbols = {
  '+': '加',
  '=': '等于',
  '×': '乘',
  '·': '乘',
  '*': '乘',
  '÷': '除以',
  '/': '除以',
  '<': '小于',
  '>': '大于',
  '≤': '小于等于',
  '≥': '大于等于',
  '≠': '不等于',
  '≈': '约等于',
  '±': '正负',
  '∠': '角',
  '△': '三角形',
  '⊙': '圆',
  '∥': '平行于',
  '⊥': '垂直于',
  '≌': '全等于',
  '∽': '相似于',
  '∵': '因为',
  '∴': '所以',
  'π': '派',
  '°': '度',
  '′': '分',
  "'": '分',
  '″': '秒',
  ',': '，',
  '，': '，',
  ';': '；',
  ':': '比',
  '%': '百分号',
};

const _commands = {
  'times': '乘',
  'cdot': '乘',
  'div': '除以',
  'pm': '正负',
  'mp': '负正',
  'neq': '不等于',
  'ne': '不等于',
  'le': '小于等于',
  'leq': '小于等于',
  'leqslant': '小于等于',
  'ge': '大于等于',
  'geq': '大于等于',
  'geqslant': '大于等于',
  'lt': '小于',
  'gt': '大于',
  'approx': '约等于',
  'angle': '角',
  'triangle': '三角形',
  'odot': '圆',
  'parallel': '平行于',
  'perp': '垂直于',
  'cong': '全等于',
  'sim': '相似于',
  'because': '因为',
  'therefore': '所以',
  'pi': '派',
  'alpha': '阿尔法',
  'beta': '贝塔',
  'gamma': '伽马',
  'theta': '西塔',
  'infty': '无穷大',
  'in': '属于',
  'cup': '并',
  'cap': '交',
  'Rightarrow': '推出',
  'circ': '度',
  'degree': '度',
};

const _operators = {
  '加',
  '减',
  '负',
  '乘',
  '除以',
  '等于',
  '不等于',
  '小于',
  '大于',
  '小于等于',
  '大于等于',
  '约等于',
  '正负',
  '负正',
  '比',
  '，',
  '；',
  '推出',
  '属于',
};

class _LatexReader {
  _LatexReader(this.s);

  final String s;
  int i = 0;

  bool _afterValue = false;

  String read({bool group = false}) {
    final out = StringBuffer();
    while (i < s.length) {
      final c = s[i];
      if (c == '}') {
        i++;
        if (group) return out.toString();
        continue;
      }
      if (c == '{') {
        i++;
        out.write(read(group: true));
        continue;
      }
      if (c == r'\') {
        out.write(_command());
        continue;
      }
      if (c == '^') {
        i++;
        out.write(_power(_argument()));
        _afterValue = true;
        continue;
      }
      if (c == '_') {
        i++;
        out.write(_argument());
        continue;
      }
      if (c == '-' || c == '−') {
        i++;
        out.write(_afterValue ? '减' : '负');
        _afterValue = false;
        continue;
      }
      if (c == '|') {
        final close = s.indexOf('|', i + 1);
        if (close > i) {
          final inside = _LatexReader(s.substring(i + 1, close)).read();
          i = close + 1;
          out.write('$inside的绝对值');
          _afterValue = true;
          continue;
        }
        i++;
        continue;
      }
      final symbol = _symbols[c];
      if (symbol != null) {
        i++;
        out.write(symbol);
        _afterValue = !_operators.contains(symbol);
        continue;
      }
      if (' ()[]\t\n'.contains(c)) {
        i++;
        if (c == ')' || c == ']') _afterValue = true;
        continue;
      }
      out.write(c);
      i++;
      _afterValue = true;
    }
    return out.toString();
  }

  void _skipSpaces() {
    while (i < s.length && s[i] == ' ') {
      i++;
    }
  }

  String _argument() {
    _skipSpaces();
    if (i >= s.length) return '';
    if (s[i] == '{') {
      i++;
      return read(group: true);
    }
    if (s[i] == r'\') return _command();
    return s[i++];
  }

  String _power(String exponent) => switch (exponent) {
    '' => '',
    '2' => '的平方',
    '3' => '的立方',
    '度' => '度',
    _ => '的$exponent次方',
  };

  String _command() {
    i++;
    if (i >= s.length) return '';
    final name = RegExp('[A-Za-z]+').matchAsPrefix(s, i);
    if (name == null) {
      i++;
      return '';
    }
    i = name.end;
    switch (name[0]!) {
      case 'frac' || 'dfrac' || 'tfrac':
        final top = _argument();
        final bottom = _argument();
        _afterValue = true;
        return '$bottom分之$top';
      case 'sqrt':
        String? index;
        _skipSpaces();
        if (i < s.length && s[i] == '[') {
          final close = s.indexOf(']', i);
          if (close > i) {
            index = _LatexReader(s.substring(i + 1, close)).read();
            i = close + 1;
          }
        }
        final radicand = _argument();
        _afterValue = true;
        return index == null ? '根号$radicand' : '$index次根号$radicand';
      case 'text' ||
          'mathrm' ||
          'textbf' ||
          'mathbf' ||
          'boldsymbol' ||
          'overline' ||
          'underline' ||
          'operatorname':
        final inside = _argument();
        _afterValue = true;
        return inside;
      case 'widehat' || 'overparen' || 'wideparen' || 'overgroup':
        final arc = _argument();
        _afterValue = true;
        return '弧$arc';
      case 'left' || 'right':
        if (i < s.length) i += s[i] == r'\' ? 2 : 1;
        return '';
      default:
        final word = _commands[name[0]!];
        if (word == null) return '';
        _afterValue = !_operators.contains(word);
        return word;
    }
  }
}
