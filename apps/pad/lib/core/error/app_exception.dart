import 'package:dio/dio.dart';

/// 应用内统一的异常类型。
///
/// 数据层把各种底层错误（网络、插件、解析）转换成 [AppException]，
/// 界面层只需要处理这一种类型，并通过 `l10n.errorMessage(e)` 转成给学生看的文字。
sealed class AppException implements Exception {
  const AppException(this.debugMessage, {this.cause});

  /// 给开发者看的信息，不直接展示给学生。
  final String debugMessage;
  final Object? cause;

  /// 是否值得提供「重试」。
  bool get retryable => false;

  @override
  String toString() => '$runtimeType: $debugMessage';

  static AppException from(Object error) {
    if (error is AppException) return error;
    if (error is DioException) return _fromDio(error);
    return UnknownException(error.toString(), cause: error);
  }

  static AppException _fromDio(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return RequestTimeoutException(e.message ?? 'timeout', cause: e);
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return NetworkException(e.message ?? 'network error', cause: e);
      case DioExceptionType.cancel:
        return CancelledException('cancelled', cause: e);
      case DioExceptionType.badResponse:
        final response = e.response;
        final status = response?.statusCode ?? 0;
        final code = _errorCode(response?.data);
        if (status == 401) {
          return UnauthorizedException('HTTP 401', cause: e);
        }
        if (status == 403 && code == 'content_blocked') {
          return ContentBlockedException('content blocked', cause: e);
        }
        if (status == 429) {
          final seconds = int.tryParse(
            response?.headers.value('retry-after') ?? '',
          );
          return RateLimitedException(
            'HTTP 429',
            retryAfter: seconds == null ? null : Duration(seconds: seconds),
            cause: e,
          );
        }
        return ServerException(
          'HTTP $status',
          statusCode: status,
          code: code,
          cause: e,
        );
    }
  }

  static String? _errorCode(Object? data) {
    if (data is Map<String, dynamic>) {
      final error = data['error'];
      if (error is Map<String, dynamic>) return error['code'] as String?;
    }
    return null;
  }
}

final class NetworkException extends AppException {
  const NetworkException(super.debugMessage, {super.cause});

  @override
  bool get retryable => true;
}

final class RequestTimeoutException extends AppException {
  const RequestTimeoutException(super.debugMessage, {super.cause});

  @override
  bool get retryable => true;
}

final class CancelledException extends AppException {
  const CancelledException(super.debugMessage, {super.cause});
}

final class UnauthorizedException extends AppException {
  const UnauthorizedException(super.debugMessage, {super.cause});
}

/// 内容安全审核拦截（学生输入或识别内容不合适）。
final class ContentBlockedException extends AppException {
  const ContentBlockedException(super.debugMessage, {super.cause});
}

final class RateLimitedException extends AppException {
  const RateLimitedException(
    super.debugMessage, {
    this.retryAfter,
    super.cause,
  });

  final Duration? retryAfter;

  @override
  bool get retryable => true;
}

final class ServerException extends AppException {
  const ServerException(
    super.debugMessage, {
    this.statusCode,
    this.code,
    super.cause,
  });

  final int? statusCode;
  final String? code;

  @override
  bool get retryable => (statusCode ?? 500) >= 500;
}

/// 图片里没有识别出题目。
final class RecognitionFailedException extends AppException {
  const RecognitionFailedException(super.debugMessage, {super.cause});
}

/// 要用的内容（比如一组练习的题）暂时取不到：换一组或稍后再试。
final class ContentUnavailableException extends AppException {
  const ContentUnavailableException(super.debugMessage, {super.cause});

  @override
  bool get retryable => true;
}

final class CameraUnavailableException extends AppException {
  const CameraUnavailableException(super.debugMessage, {super.cause});
}

final class PermissionDeniedException extends AppException {
  const PermissionDeniedException(super.debugMessage, {super.cause});
}

final class UnknownException extends AppException {
  const UnknownException(super.debugMessage, {super.cause});

  @override
  bool get retryable => true;
}
