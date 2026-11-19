import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/enums.dart';
import '../domain/problem.dart';

class DemoContent {
  DemoContent(this.problems);

  final List<DemoProblem> problems;

  static const assetPath = 'assets/data/demo_tutor_scripts.json';

  static Future<DemoContent> load(AssetBundle bundle) async {
    final raw = await bundle.loadString(assetPath);
    final json = jsonDecode(raw) as Map<String, dynamic>;
    final problems = (json['problems'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(DemoProblem.fromJson)
        .toList(growable: false);
    return DemoContent(problems);
  }

  DemoProblem? byId(String id) {
    for (final p in problems) {
      if (p.problem.id == id) return p;
    }
    return null;
  }
}

class DemoProblem {
  const DemoProblem({required this.problem, required this.script});

  factory DemoProblem.fromJson(Map<String, dynamic> json) => DemoProblem(
    problem: Problem.fromJson(json['problem'] as Map<String, dynamic>),
    script: json['tutor'] as Map<String, dynamic>,
  );

  final Problem problem;
  final Map<String, dynamic> script;

  Map<String, dynamic> get _summary =>
      script['summary'] as Map<String, dynamic>? ?? const {};

  String? get finalAnswer => _summary['finalAnswer'] as String?;

  List<String> get methodPoints =>
      (_summary['points'] as List<dynamic>? ?? const []).cast<String>();

  ErrorCause? get typicalErrorCause {
    final name = _summary['suggestedErrorCause'] as String?;
    return ErrorCause.values.where((e) => e.name == name).firstOrNull;
  }
}

final demoContentProvider = FutureProvider<DemoContent>(
  (ref) => DemoContent.load(rootBundle),
);
