import 'package:math_expressions/math_expressions.dart';

import '../../domain/tutor_protocol.dart';

/// 模拟服务判断学生作答是否正确。正式环境由网关用题库答案和计算工具判断。
sealed class AnswerSpec {
  const AnswerSpec();

  /// 脚本中的写法：`{"choice": "b"}`、`{"number": 96, "tolerance": 0.01}`、
  /// `{"text": ["进价"]}`、`{"any": true}`。
  factory AnswerSpec.fromJson(Map<String, dynamic> json) {
    if (json.containsKey('choice')) {
      return ChoiceAnswer({(json['choice'] as String).toLowerCase()});
    }
    if (json.containsKey('choices')) {
      return ChoiceAnswer({
        for (final c in (json['choices'] as List<dynamic>).cast<String>())
          c.toLowerCase(),
      });
    }
    if (json.containsKey('number')) {
      return NumberAnswer(
        (json['number'] as num).toDouble(),
        tolerance: (json['tolerance'] as num?)?.toDouble() ?? 1e-6,
      );
    }
    if (json.containsKey('text')) {
      return TextAnswer((json['text'] as List<dynamic>).cast<String>());
    }
    return const AnyAnswer();
  }

  /// 这条输入能不能拿来判断（例如期望数字，学生却输入了一句话）。
  bool canEvaluate(StudentInput input);

  bool matches(StudentInput input);
}

final class ChoiceAnswer extends AnswerSpec {
  const ChoiceAnswer(this.keys);

  final Set<String> keys;

  @override
  bool canEvaluate(StudentInput input) =>
      input is ChoiceInput ||
      (input is TextInput && RegExp(r'^[A-Fa-f]$').hasMatch(input.text.trim()));

  @override
  bool matches(StudentInput input) => switch (input) {
    ChoiceInput(:final key) => keys.contains(key.toLowerCase()),
    TextInput(:final text) => keys.contains(text.trim().toLowerCase()),
    _ => false,
  };
}

final class NumberAnswer extends AnswerSpec {
  const NumberAnswer(this.value, {this.tolerance = 1e-6});

  final double value;
  final double tolerance;

  @override
  bool canEvaluate(StudentInput input) => switch (input) {
    NumberInput(:final value) => _numericAttempt(value).recognized,
    TextInput(:final text) => _numericAttempt(text).recognized,
    _ => false,
  };

  @override
  bool matches(StudentInput input) {
    final n = _numberOf(input);
    return n != null && (n - value).abs() <= tolerance;
  }

  static double? _numberOf(StudentInput input) => switch (input) {
    NumberInput(:final value) => parseStudentNumber(value),
    TextInput(:final text) => parseStudentNumber(text),
    _ => null,
  };
}

final class TextAnswer extends AnswerSpec {
  const TextAnswer(this.accepted);

  final List<String> accepted;

  @override
  bool canEvaluate(StudentInput input) => input is TextInput;

  @override
  bool matches(StudentInput input) {
    if (input is! TextInput) return false;
    final text = _normalize(input.text);
    if (RegExp('不是|不等于|不知道|不懂|不确定|为什么').hasMatch(text)) return false;
    return accepted.any((a) => text.contains(_normalize(a)));
  }
}

/// 任何非空回答都算完成（例如"用自己的话说说题意"）。
final class AnyAnswer extends AnswerSpec {
  const AnyAnswer();

  @override
  bool canEvaluate(StudentInput input) =>
      input is TextInput || input is NumberInput;

  @override
  bool matches(StudentInput input) => switch (input) {
    TextInput(:final text) => text.trim().isNotEmpty,
    NumberInput(:final value) => value.trim().isNotEmpty,
    _ => false,
  };
}

/// 数值或经校验的四则计算；等式链每段都必须一致。
double? parseStudentNumber(String raw) => _numericAttempt(raw).value;

({bool recognized, double? value}) _numericAttempt(String raw) {
  final text = _normalize(raw).replaceAll(
    RegExp(r'(?:[米厘分毫千公里元角度个人块平方立升克秒时天岁次本件只条张辆顷吨斤]+|cm|mm|km|kg|m|g|s|h)$'),
    '',
  );
  if (text.isEmpty || text.length > 200) {
    return (recognized: false, value: null);
  }
  var parts = text.split('=');
  if (parts.length > 1 && RegExp(r'^[a-z]$').hasMatch(parts.first)) {
    parts = parts.sublist(1);
  }
  if (parts.length > 8) return (recognized: false, value: null);
  final values = parts.map(_scalarNumber).toList();
  if (values.any((v) => v == null)) return (recognized: false, value: null);
  final result = values.last!;
  if (values.any(
    (v) => (v! - result).abs() > 1e-9 * (result.abs() > 1 ? result.abs() : 1),
  )) {
    return (recognized: true, value: null);
  }
  return (recognized: true, value: result);
}

double? _scalarNumber(String raw) {
  final text = raw
      .replaceAll('×', '*')
      .replaceAll('÷', '/')
      .replaceAll('·', '*');
  if (!RegExp(r'^[0-9.+*/^()\-]+$').hasMatch(text)) return null;
  try {
    final expression = GrammarParser().parse(text);
    final result = RealEvaluator(ContextModel()).evaluate(expression);
    return result.isFinite ? result.toDouble() : null;
  } on Object {
    return null;
  }
}

String _normalize(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.trim().runes) {
    // 全角 ASCII（！到～）转半角
    if (rune >= 0xFF01 && rune <= 0xFF5E) {
      buffer.writeCharCode(rune - 0xFEE0);
    } else if (rune == 0x2212 || rune == 0x2014) {
      buffer.write('-');
    } else if (rune == 0x3002) {
      buffer.write('.');
    } else if (rune != 0x20 && rune != 0x3000) {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString().toLowerCase();
}
