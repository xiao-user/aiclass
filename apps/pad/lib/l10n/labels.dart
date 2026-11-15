import '../core/error/app_exception.dart';
import '../shared/domain/enums.dart';
import '../shared/domain/student_profile.dart';
import 'generated/app_localizations.dart';

/// 枚举、异常到界面文案的映射，集中在这里，页面代码不写 switch。
extension L10nLabels on AppLocalizations {
  String studentAvatarLabel(StudentAvatar avatar) => switch (avatar) {
    StudentAvatar.boyBlue || StudentAvatar.boySand => studentAvatarBoyBlue,
    StudentAvatar.girlSage || StudentAvatar.girlLilac => studentAvatarGirlSage,
  };

  String subjectLabel(Subject subject) => switch (subject) {
    Subject.math => subjectMath,
    Subject.chinese => subjectChinese,
    Subject.english => subjectEnglish,
    Subject.physics => subjectPhysics,
    Subject.chemistry => subjectChemistry,
    Subject.biology => subjectBiology,
    Subject.history => subjectHistory,
    Subject.geography => subjectGeography,
    Subject.morality => subjectMorality,
  };

  String gradeLabel(Grade grade) => switch (grade) {
    Grade.grade7 => gradeSeven,
    Grade.grade8 => gradeEight,
    Grade.grade9 => gradeNine,
  };

  String problemTypeLabel(ProblemType type) => switch (type) {
    ProblemType.choice => problemTypeChoice,
    ProblemType.fill => problemTypeFill,
    ProblemType.solve => problemTypeSolve,
  };

  String textbookLabel(TextbookEdition edition) => switch (edition) {
    TextbookEdition.pep => textbookPep,
    TextbookEdition.bnu => textbookBnu,
    TextbookEdition.ecnu => textbookEcnu,
    TextbookEdition.jsp => textbookJsp,
    TextbookEdition.zjep => textbookZjep,
    TextbookEdition.hkp => textbookHkp,
    TextbookEdition.other => textbookOther,
  };

  String errorCauseLabel(ErrorCause cause) => switch (cause) {
    ErrorCause.misread => errorCauseMisread,
    ErrorCause.concept => errorCauseConcept,
    ErrorCause.method => errorCauseMethod,
    ErrorCause.calculation => errorCauseCalculation,
    ErrorCause.careless => errorCauseCareless,
  };

  String strictnessLabel(HintStrictness strictness) => switch (strictness) {
    HintStrictness.lenient => strictnessLenient,
    HintStrictness.standard => strictnessStandard,
    HintStrictness.strict => strictnessStrict,
  };

  String strictnessDescription(HintStrictness strictness) =>
      switch (strictness) {
        HintStrictness.lenient => strictnessLenientDesc,
        HintStrictness.standard => strictnessStandardDesc,
        HintStrictness.strict => strictnessStrictDesc,
      };

  String dailyLimitLabel(int minutes) =>
      minutes == 0 ? parentDailyLimitUnlimited : minutesValue(minutes);

  /// 复习到期时间：今天 / 明天 / N 天后 / M月D日。
  String dueLabel(DateTime due, DateTime now) {
    final days = DateTime(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime(now.year, now.month, now.day)).inDays;
    if (days <= 0) return dueToday;
    if (days == 1) return dueTomorrow;
    if (days < 7) return dueInDays(days);
    return shortDate(due);
  }

  String shortDate(DateTime date) => monthDay(date.month, date.day);

  /// 复习预测图的横轴：今天、明天，之后显示星期。
  String forecastDayLabel(int offset, DateTime date) => switch (offset) {
    0 => dueToday,
    1 => dueTomorrow,
    _ => weekdayShort(date.weekday),
  };

  String weekdayShort(int weekday) => switch (weekday) {
    DateTime.monday => weekdayMon,
    DateTime.tuesday => weekdayTue,
    DateTime.wednesday => weekdayWed,
    DateTime.thursday => weekdayThu,
    DateTime.friday => weekdayFri,
    DateTime.saturday => weekdaySat,
    _ => weekdaySun,
  };

  /// 给学生看的错误说明：说清楚发生了什么，不暴露技术细节。
  String errorMessage(Object error) {
    final e = AppException.from(error);
    return switch (e) {
      NetworkException() => errorNetwork,
      RequestTimeoutException() => errorTimeout,
      ContentBlockedException() => errorContentBlocked,
      // 离解除限制还有一个多小时，说明是"今天的量用完了"，不是"稍等一下"
      RateLimitedException(:final retryAfter)
          when retryAfter != null && retryAfter >= const Duration(hours: 1) =>
        errorDailyLimit,
      RateLimitedException() => errorRateLimited,
      ContentUnavailableException() => errorContentUnavailable,
      UnauthorizedException() => errorUnauthorized,
      RecognitionFailedException() => errorRecognitionFailed,
      CameraUnavailableException() => errorCameraUnavailable,
      PermissionDeniedException() => errorPermissionDenied,
      ServerException() ||
      CancelledException() ||
      UnknownException() => errorGeneric,
    };
  }
}
