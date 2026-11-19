import '../core/error/app_exception.dart';
import '../shared/domain/enums.dart';
import '../shared/domain/student_profile.dart';
import 'generated/app_localizations.dart';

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

  String errorMessage(Object error) {
    final e = AppException.from(error);
    return switch (e) {
      NetworkException() => errorNetwork,
      RequestTimeoutException() => errorTimeout,
      ContentBlockedException() => errorContentBlocked,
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
