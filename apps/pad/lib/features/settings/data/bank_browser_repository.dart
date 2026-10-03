import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/problem.dart';

/// 题库浏览的筛选条件（开发者选项，ai-protocol.md 4.10）。
class BankFilter {
  const BankFilter({this.grade, this.type, this.figures, this.text = ''});

  final Grade? grade;
  final ProblemType? type;

  /// true 只要带配图的题，false 只要不带的，null 不限。
  final bool? figures;

  /// 题号（`cmm-4215`，片段也行）或题干里的文字。
  final String text;

  bool get isDefault =>
      grade == null && type == null && figures == null && text.isEmpty;

  BankFilter withGrade(Grade? value) =>
      BankFilter(grade: value, type: type, figures: figures, text: text);

  BankFilter withType(ProblemType? value) =>
      BankFilter(grade: grade, type: value, figures: figures, text: text);

  BankFilter withFigures(bool? value) =>
      BankFilter(grade: grade, type: type, figures: value, text: text);

  BankFilter withText(String value) =>
      BankFilter(grade: grade, type: type, figures: figures, text: value);

  @override
  bool operator ==(Object other) =>
      other is BankFilter &&
      other.grade == grade &&
      other.type == type &&
      other.figures == figures &&
      other.text == text;

  @override
  int get hashCode => Object.hash(grade, type, figures, text);
}

/// 题库里符合条件的一页：[total] 是符合条件的总数。
class BankPage {
  const BankPage({required this.total, required this.problems});

  final int total;
  final List<Problem> problems;
}

/// 翻网关的题库（只有开发环境的网关开放）。拿到的题目和识题结果是同一种对象，没有标准答案。
abstract interface class BankBrowserRepository {
  Future<BankPage> browse(
    BankFilter filter, {
    int offset = 0,
    required int limit,
  });
}

class RemoteBankBrowserRepository implements BankBrowserRepository {
  RemoteBankBrowserRepository(this._dio);

  final Dio _dio;

  @override
  Future<BankPage> browse(
    BankFilter filter, {
    int offset = 0,
    required int limit,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/v1/problems/bank',
        queryParameters: {
          if (filter.grade != null) 'grade': filter.grade!.name,
          if (filter.type != null) 'type': filter.type!.name,
          if (filter.figures != null) 'figures': filter.figures,
          if (filter.text.trim().isNotEmpty) 'q': filter.text.trim(),
          'offset': offset,
          'limit': limit,
        },
      );
      final data = response.data!;
      return BankPage(
        total: data['total'] as int,
        problems: [
          for (final json in data['problems'] as List<dynamic>)
            Problem.fromJson(json as Map<String, dynamic>),
        ],
      );
    } on DioException catch (error) {
      throw AppException.from(error);
    }
  }
}

final bankBrowserRepositoryProvider = Provider<BankBrowserRepository>(
  (ref) => RemoteBankBrowserRepository(ref.watch(dioProvider)),
);
