import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('zh')];

  /// No description provided for @appName.
  ///
  /// In zh, this message translates to:
  /// **'AI 学习机'**
  String get appName;

  /// No description provided for @aiGeneratedLabel.
  ///
  /// In zh, this message translates to:
  /// **'AI 生成'**
  String get aiGeneratedLabel;

  /// No description provided for @comingSoon.
  ///
  /// In zh, this message translates to:
  /// **'即将上线'**
  String get comingSoon;

  /// No description provided for @offlineBanner.
  ///
  /// In zh, this message translates to:
  /// **'网络已断开，错题本和复习可以继续使用'**
  String get offlineBanner;

  /// No description provided for @navLearn.
  ///
  /// In zh, this message translates to:
  /// **'首页'**
  String get navLearn;

  /// No description provided for @navMistakes.
  ///
  /// In zh, this message translates to:
  /// **'错题本'**
  String get navMistakes;

  /// No description provided for @navReview.
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get navReview;

  /// No description provided for @navMe.
  ///
  /// In zh, this message translates to:
  /// **'我的'**
  String get navMe;

  /// No description provided for @commonBack.
  ///
  /// In zh, this message translates to:
  /// **'返回'**
  String get commonBack;

  /// No description provided for @commonCancel.
  ///
  /// In zh, this message translates to:
  /// **'取消'**
  String get commonCancel;

  /// No description provided for @commonClose.
  ///
  /// In zh, this message translates to:
  /// **'关闭'**
  String get commonClose;

  /// No description provided for @commonCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起'**
  String get commonCollapse;

  /// No description provided for @commonDelete.
  ///
  /// In zh, this message translates to:
  /// **'删除'**
  String get commonDelete;

  /// No description provided for @commonDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get commonDone;

  /// No description provided for @commonExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开'**
  String get commonExpand;

  /// No description provided for @commonNext.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get commonNext;

  /// No description provided for @commonReset.
  ///
  /// In zh, this message translates to:
  /// **'清除筛选'**
  String get commonReset;

  /// No description provided for @commonRetry.
  ///
  /// In zh, this message translates to:
  /// **'重试'**
  String get commonRetry;

  /// No description provided for @commonSave.
  ///
  /// In zh, this message translates to:
  /// **'保存'**
  String get commonSave;

  /// No description provided for @commonSeeAll.
  ///
  /// In zh, this message translates to:
  /// **'查看全部'**
  String get commonSeeAll;

  /// No description provided for @commonUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get commonUndo;

  /// No description provided for @errorNetwork.
  ///
  /// In zh, this message translates to:
  /// **'网络好像断了，检查一下网络再试试'**
  String get errorNetwork;

  /// No description provided for @errorTimeout.
  ///
  /// In zh, this message translates to:
  /// **'等得有点久，再试一次吧'**
  String get errorTimeout;

  /// No description provided for @errorContentBlocked.
  ///
  /// In zh, this message translates to:
  /// **'这个问题我帮不了你，我们回到学习上吧'**
  String get errorContentBlocked;

  /// No description provided for @errorRateLimited.
  ///
  /// In zh, this message translates to:
  /// **'请求有点多，稍等一会儿再试'**
  String get errorRateLimited;

  /// No description provided for @errorDailyLimit.
  ///
  /// In zh, this message translates to:
  /// **'今天练得够多了，明天再来吧'**
  String get errorDailyLimit;

  /// No description provided for @errorContentUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'这组题暂时取不到，换一组试试'**
  String get errorContentUnavailable;

  /// No description provided for @errorUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'登录状态失效了，请重新登录'**
  String get errorUnauthorized;

  /// No description provided for @errorRecognitionFailed.
  ///
  /// In zh, this message translates to:
  /// **'这张图里好像没有找到题目，换个角度重拍试试'**
  String get errorRecognitionFailed;

  /// No description provided for @errorCameraUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'相机暂时用不了，可以从相册选择图片'**
  String get errorCameraUnavailable;

  /// No description provided for @errorPermissionDenied.
  ///
  /// In zh, this message translates to:
  /// **'需要相应的权限，可以在系统设置里开启'**
  String get errorPermissionDenied;

  /// No description provided for @errorGeneric.
  ///
  /// In zh, this message translates to:
  /// **'出了点问题，再试一次吧'**
  String get errorGeneric;

  /// No description provided for @gradeSeven.
  ///
  /// In zh, this message translates to:
  /// **'七年级'**
  String get gradeSeven;

  /// No description provided for @gradeEight.
  ///
  /// In zh, this message translates to:
  /// **'八年级'**
  String get gradeEight;

  /// No description provided for @gradeNine.
  ///
  /// In zh, this message translates to:
  /// **'九年级'**
  String get gradeNine;

  /// No description provided for @textbookPep.
  ///
  /// In zh, this message translates to:
  /// **'人教版'**
  String get textbookPep;

  /// No description provided for @textbookBnu.
  ///
  /// In zh, this message translates to:
  /// **'北师大版'**
  String get textbookBnu;

  /// No description provided for @textbookEcnu.
  ///
  /// In zh, this message translates to:
  /// **'华师大版'**
  String get textbookEcnu;

  /// No description provided for @textbookJsp.
  ///
  /// In zh, this message translates to:
  /// **'苏科版'**
  String get textbookJsp;

  /// No description provided for @textbookZjep.
  ///
  /// In zh, this message translates to:
  /// **'浙教版'**
  String get textbookZjep;

  /// No description provided for @textbookHkp.
  ///
  /// In zh, this message translates to:
  /// **'沪科版'**
  String get textbookHkp;

  /// No description provided for @textbookOther.
  ///
  /// In zh, this message translates to:
  /// **'其他'**
  String get textbookOther;

  /// No description provided for @errorCauseMisread.
  ///
  /// In zh, this message translates to:
  /// **'审题不清'**
  String get errorCauseMisread;

  /// No description provided for @errorCauseConcept.
  ///
  /// In zh, this message translates to:
  /// **'概念不清'**
  String get errorCauseConcept;

  /// No description provided for @errorCauseMethod.
  ///
  /// In zh, this message translates to:
  /// **'方法不会'**
  String get errorCauseMethod;

  /// No description provided for @errorCauseCalculation.
  ///
  /// In zh, this message translates to:
  /// **'计算失误'**
  String get errorCauseCalculation;

  /// No description provided for @errorCauseCareless.
  ///
  /// In zh, this message translates to:
  /// **'粗心'**
  String get errorCauseCareless;

  /// No description provided for @strictnessLenient.
  ///
  /// In zh, this message translates to:
  /// **'宽松'**
  String get strictnessLenient;

  /// No description provided for @strictnessStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get strictnessStandard;

  /// No description provided for @strictnessStrict.
  ///
  /// In zh, this message translates to:
  /// **'严格'**
  String get strictnessStrict;

  /// No description provided for @strictnessLenientDesc.
  ///
  /// In zh, this message translates to:
  /// **'任何级别的提示随时可以看。适合刚开始使用、容易有挫败感的孩子。'**
  String get strictnessLenientDesc;

  /// No description provided for @strictnessStandardDesc.
  ///
  /// In zh, this message translates to:
  /// **'推荐。先自己试一次，才能看下一级提示；完整讲解要自己尝试 2 次以后才能看。'**
  String get strictnessStandardDesc;

  /// No description provided for @strictnessStrictDesc.
  ///
  /// In zh, this message translates to:
  /// **'完整讲解要自己尝试 3 次以后才能看。适合基础较好、需要多动脑的孩子。'**
  String get strictnessStrictDesc;

  /// No description provided for @dueToday.
  ///
  /// In zh, this message translates to:
  /// **'今天'**
  String get dueToday;

  /// No description provided for @dueTomorrow.
  ///
  /// In zh, this message translates to:
  /// **'明天'**
  String get dueTomorrow;

  /// No description provided for @dueInDays.
  ///
  /// In zh, this message translates to:
  /// **'{days} 天后'**
  String dueInDays(int days);

  /// No description provided for @monthDay.
  ///
  /// In zh, this message translates to:
  /// **'{month}月{day}日'**
  String monthDay(int month, int day);

  /// No description provided for @weekdayMon.
  ///
  /// In zh, this message translates to:
  /// **'周一'**
  String get weekdayMon;

  /// No description provided for @weekdayTue.
  ///
  /// In zh, this message translates to:
  /// **'周二'**
  String get weekdayTue;

  /// No description provided for @weekdayWed.
  ///
  /// In zh, this message translates to:
  /// **'周三'**
  String get weekdayWed;

  /// No description provided for @weekdayThu.
  ///
  /// In zh, this message translates to:
  /// **'周四'**
  String get weekdayThu;

  /// No description provided for @weekdayFri.
  ///
  /// In zh, this message translates to:
  /// **'周五'**
  String get weekdayFri;

  /// No description provided for @weekdaySat.
  ///
  /// In zh, this message translates to:
  /// **'周六'**
  String get weekdaySat;

  /// No description provided for @weekdaySun.
  ///
  /// In zh, this message translates to:
  /// **'周日'**
  String get weekdaySun;

  /// No description provided for @minutesValue.
  ///
  /// In zh, this message translates to:
  /// **'{minutes} 分钟'**
  String minutesValue(int minutes);

  /// No description provided for @greetingMorning.
  ///
  /// In zh, this message translates to:
  /// **'早上好'**
  String get greetingMorning;

  /// No description provided for @greetingNoon.
  ///
  /// In zh, this message translates to:
  /// **'中午好'**
  String get greetingNoon;

  /// No description provided for @greetingAfternoon.
  ///
  /// In zh, this message translates to:
  /// **'下午好'**
  String get greetingAfternoon;

  /// No description provided for @greetingEvening.
  ///
  /// In zh, this message translates to:
  /// **'晚上好'**
  String get greetingEvening;

  /// No description provided for @homeGreeting.
  ///
  /// In zh, this message translates to:
  /// **'{greeting}，{name}'**
  String homeGreeting(String greeting, String name);

  /// No description provided for @homeTodayMinutes.
  ///
  /// In zh, this message translates to:
  /// **'今天已使用 {minutes} 分钟'**
  String homeTodayMinutes(int minutes);

  /// No description provided for @homeCaptureTitle.
  ///
  /// In zh, this message translates to:
  /// **'拍题问 AI'**
  String get homeCaptureTitle;

  /// No description provided for @homeCaptureSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'卡住的题拍下来，一步步带你做出来'**
  String get homeCaptureSubtitle;

  /// No description provided for @homeHandwrite.
  ///
  /// In zh, this message translates to:
  /// **'手写提问'**
  String get homeHandwrite;

  /// No description provided for @homeGallery.
  ///
  /// In zh, this message translates to:
  /// **'从相册导入'**
  String get homeGallery;

  /// No description provided for @homeContinueTitle.
  ///
  /// In zh, this message translates to:
  /// **'继续上次的讲题'**
  String get homeContinueTitle;

  /// No description provided for @homeContinueAction.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get homeContinueAction;

  /// No description provided for @homeRecentMistakes.
  ///
  /// In zh, this message translates to:
  /// **'最近的错题'**
  String get homeRecentMistakes;

  /// No description provided for @homeTodayTask.
  ///
  /// In zh, this message translates to:
  /// **'今日任务'**
  String get homeTodayTask;

  /// No description provided for @homeTaskCount.
  ///
  /// In zh, this message translates to:
  /// **'任务数：{count}'**
  String homeTaskCount(int count);

  /// No description provided for @homeWeeklyTitle.
  ///
  /// In zh, this message translates to:
  /// **'本周进步'**
  String get homeWeeklyTitle;

  /// No description provided for @homeWeeklySessions.
  ///
  /// In zh, this message translates to:
  /// **'讲完的题'**
  String get homeWeeklySessions;

  /// No description provided for @homeWeeklyIndependent.
  ///
  /// In zh, this message translates to:
  /// **'独立完成'**
  String get homeWeeklyIndependent;

  /// No description provided for @homeWeeklyMastered.
  ///
  /// In zh, this message translates to:
  /// **'新掌握知识点'**
  String get homeWeeklyMastered;

  /// No description provided for @homeTryTitle.
  ///
  /// In zh, this message translates to:
  /// **'试一试'**
  String get homeTryTitle;

  /// No description provided for @homeTrySubtitle.
  ///
  /// In zh, this message translates to:
  /// **'用一道例题，试试 AI 引导'**
  String get homeTrySubtitle;

  /// No description provided for @captureShutter.
  ///
  /// In zh, this message translates to:
  /// **'拍照'**
  String get captureShutter;

  /// No description provided for @captureTorch.
  ///
  /// In zh, this message translates to:
  /// **'补光'**
  String get captureTorch;

  /// No description provided for @captureFromGallery.
  ///
  /// In zh, this message translates to:
  /// **'从相册选择'**
  String get captureFromGallery;

  /// No description provided for @captureUseSample.
  ///
  /// In zh, this message translates to:
  /// **'使用示例题目（演示）'**
  String get captureUseSample;

  /// No description provided for @captureProcessing.
  ///
  /// In zh, this message translates to:
  /// **'正在处理图片…'**
  String get captureProcessing;

  /// No description provided for @captureRecognizing.
  ///
  /// In zh, this message translates to:
  /// **'正在识别题目…'**
  String get captureRecognizing;

  /// No description provided for @captureRecognizingSlow.
  ///
  /// In zh, this message translates to:
  /// **'题目有点长，马上就好…'**
  String get captureRecognizingSlow;

  /// No description provided for @captureHintPage.
  ///
  /// In zh, this message translates to:
  /// **'把整页拍进来'**
  String get captureHintPage;

  /// No description provided for @captureHintFound.
  ///
  /// In zh, this message translates to:
  /// **'已对准，可以拍了'**
  String get captureHintFound;

  /// No description provided for @captureHintHold.
  ///
  /// In zh, this message translates to:
  /// **'保持不动，马上自动扫描'**
  String get captureHintHold;

  /// No description provided for @captureAutoScan.
  ///
  /// In zh, this message translates to:
  /// **'自动扫描'**
  String get captureAutoScan;

  /// No description provided for @captureAutoScanOn.
  ///
  /// In zh, this message translates to:
  /// **'自动扫描已开：对准整页、拿稳就会自动拍'**
  String get captureAutoScanOn;

  /// No description provided for @captureAutoScanOff.
  ///
  /// In zh, this message translates to:
  /// **'自动扫描已关：对准以后按快门拍照'**
  String get captureAutoScanOff;

  /// No description provided for @capturePagePrivacy.
  ///
  /// In zh, this message translates to:
  /// **'整页会上传整张照片，用来把题目分开'**
  String get capturePagePrivacy;

  /// No description provided for @captureRecognizingPage.
  ///
  /// In zh, this message translates to:
  /// **'正在识别整页，会把每道题分开…'**
  String get captureRecognizingPage;

  /// No description provided for @cameraPermissionTitle.
  ///
  /// In zh, this message translates to:
  /// **'需要相机权限'**
  String get cameraPermissionTitle;

  /// No description provided for @cameraPermissionMessage.
  ///
  /// In zh, this message translates to:
  /// **'拍题需要使用相机，照片只用来识别题目。可以在系统设置中开启，或者先从相册选择图片。'**
  String get cameraPermissionMessage;

  /// No description provided for @cameraUnavailableTitle.
  ///
  /// In zh, this message translates to:
  /// **'当前设备没有可用的相机'**
  String get cameraUnavailableTitle;

  /// No description provided for @cameraUnavailableMessage.
  ///
  /// In zh, this message translates to:
  /// **'可以从相册选择题目图片，识别效果一样。'**
  String get cameraUnavailableMessage;

  /// No description provided for @cropTitle.
  ///
  /// In zh, this message translates to:
  /// **'框出这道题'**
  String get cropTitle;

  /// No description provided for @cropHint.
  ///
  /// In zh, this message translates to:
  /// **'拖动四个角，把题目框进来'**
  String get cropHint;

  /// No description provided for @cropRotate.
  ///
  /// In zh, this message translates to:
  /// **'旋转'**
  String get cropRotate;

  /// No description provided for @cropRetake.
  ///
  /// In zh, this message translates to:
  /// **'重拍'**
  String get cropRetake;

  /// No description provided for @cropConfirm.
  ///
  /// In zh, this message translates to:
  /// **'确认'**
  String get cropConfirm;

  /// No description provided for @solveQuestionName.
  ///
  /// In zh, this message translates to:
  /// **'第 {label} 题'**
  String solveQuestionName(String label);

  /// No description provided for @solveQuestionUnnumbered.
  ///
  /// In zh, this message translates to:
  /// **'第 {index} 道'**
  String solveQuestionUnnumbered(int index);

  /// No description provided for @solveTabDone.
  ///
  /// In zh, this message translates to:
  /// **'{name}，已讲完'**
  String solveTabDone(String name);

  /// No description provided for @solvePageImage.
  ///
  /// In zh, this message translates to:
  /// **'整页图片，点上面的题框可以选中一道题'**
  String get solvePageImage;

  /// No description provided for @solveRetake.
  ///
  /// In zh, this message translates to:
  /// **'重拍'**
  String get solveRetake;

  /// No description provided for @solveRecropSingle.
  ///
  /// In zh, this message translates to:
  /// **'按单题重新框'**
  String get solveRecropSingle;

  /// No description provided for @solveShowPage.
  ///
  /// In zh, this message translates to:
  /// **'展开整页'**
  String get solveShowPage;

  /// No description provided for @solveHidePage.
  ///
  /// In zh, this message translates to:
  /// **'收起整页'**
  String get solveHidePage;

  /// No description provided for @solveResultTitle.
  ///
  /// In zh, this message translates to:
  /// **'识别结果'**
  String get solveResultTitle;

  /// No description provided for @solveBankHit.
  ///
  /// In zh, this message translates to:
  /// **'已找到这道题'**
  String get solveBankHit;

  /// No description provided for @solveNeedsReview.
  ///
  /// In zh, this message translates to:
  /// **'有些地方可能没认清，看一眼题目对不对'**
  String get solveNeedsReview;

  /// No description provided for @solveEdit.
  ///
  /// In zh, this message translates to:
  /// **'改一下'**
  String get solveEdit;

  /// No description provided for @solveEditTitle.
  ///
  /// In zh, this message translates to:
  /// **'修改题目文字'**
  String get solveEditTitle;

  /// No description provided for @solveEditHelper.
  ///
  /// In zh, this message translates to:
  /// **'公式写在两个 \$ 之间，例如 \$x^2 + 1\$。改完这道题会重新开始讲。'**
  String get solveEditHelper;

  /// No description provided for @solveSaveMistake.
  ///
  /// In zh, this message translates to:
  /// **'存入错题本'**
  String get solveSaveMistake;

  /// No description provided for @solveSavedMistake.
  ///
  /// In zh, this message translates to:
  /// **'已存入错题本'**
  String get solveSavedMistake;

  /// No description provided for @solveQualityBlurry.
  ///
  /// In zh, this message translates to:
  /// **'照片有点糊，重拍会更准'**
  String get solveQualityBlurry;

  /// No description provided for @solveQualityLighting.
  ///
  /// In zh, this message translates to:
  /// **'光线不太好，重拍会更准'**
  String get solveQualityLighting;

  /// No description provided for @solveEnded.
  ///
  /// In zh, this message translates to:
  /// **'这道题的讲题已结束'**
  String get solveEnded;

  /// No description provided for @solveRestart.
  ///
  /// In zh, this message translates to:
  /// **'重新讲这道题'**
  String get solveRestart;

  /// No description provided for @solveNextQuestion.
  ///
  /// In zh, this message translates to:
  /// **'下一题'**
  String get solveNextQuestion;

  /// No description provided for @handwriteTitle.
  ///
  /// In zh, this message translates to:
  /// **'手写提问'**
  String get handwriteTitle;

  /// No description provided for @handwriteHint.
  ///
  /// In zh, this message translates to:
  /// **'把题目写在下面，写完点「识别」。'**
  String get handwriteHint;

  /// No description provided for @handwriteRecognize.
  ///
  /// In zh, this message translates to:
  /// **'识别'**
  String get handwriteRecognize;

  /// No description provided for @inkTools.
  ///
  /// In zh, this message translates to:
  /// **'书写工具'**
  String get inkTools;

  /// No description provided for @inkPen.
  ///
  /// In zh, this message translates to:
  /// **'笔'**
  String get inkPen;

  /// No description provided for @inkPencil.
  ///
  /// In zh, this message translates to:
  /// **'铅笔'**
  String get inkPencil;

  /// No description provided for @inkColorDefault.
  ///
  /// In zh, this message translates to:
  /// **'黑色'**
  String get inkColorDefault;

  /// No description provided for @inkColorBlue.
  ///
  /// In zh, this message translates to:
  /// **'蓝色'**
  String get inkColorBlue;

  /// No description provided for @inkColorRed.
  ///
  /// In zh, this message translates to:
  /// **'红色'**
  String get inkColorRed;

  /// No description provided for @inkEraser.
  ///
  /// In zh, this message translates to:
  /// **'橡皮'**
  String get inkEraser;

  /// No description provided for @inkUndo.
  ///
  /// In zh, this message translates to:
  /// **'撤销'**
  String get inkUndo;

  /// No description provided for @inkRedo.
  ///
  /// In zh, this message translates to:
  /// **'重做'**
  String get inkRedo;

  /// No description provided for @inkClear.
  ///
  /// In zh, this message translates to:
  /// **'清空'**
  String get inkClear;

  /// No description provided for @inkClearConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'清空所有笔迹？'**
  String get inkClearConfirmTitle;

  /// No description provided for @inkStylusOnly.
  ///
  /// In zh, this message translates to:
  /// **'只用笔书写'**
  String get inkStylusOnly;

  /// No description provided for @inkScratchpad.
  ///
  /// In zh, this message translates to:
  /// **'草稿纸'**
  String get inkScratchpad;

  /// No description provided for @inkRead.
  ///
  /// In zh, this message translates to:
  /// **'识别'**
  String get inkRead;

  /// No description provided for @inkReadBusy.
  ///
  /// In zh, this message translates to:
  /// **'正在识别草稿'**
  String get inkReadBusy;

  /// No description provided for @inkReadUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'没认出来，字写大一点、清楚一点再试一次'**
  String get inkReadUnreadable;

  /// No description provided for @inkReadToAnswer.
  ///
  /// In zh, this message translates to:
  /// **'已把最后一行写进答案，核对后点「检查」'**
  String get inkReadToAnswer;

  /// No description provided for @inkReadToInput.
  ///
  /// In zh, this message translates to:
  /// **'已写进输入框，核对后再发送'**
  String get inkReadToInput;

  /// No description provided for @inkAskNew.
  ///
  /// In zh, this message translates to:
  /// **'当新题问'**
  String get inkAskNew;

  /// No description provided for @problemFigureLabel.
  ///
  /// In zh, this message translates to:
  /// **'题目配图'**
  String get problemFigureLabel;

  /// No description provided for @problemFigureEnlarge.
  ///
  /// In zh, this message translates to:
  /// **'点按放大'**
  String get problemFigureEnlarge;

  /// No description provided for @problemFigureMissing.
  ///
  /// In zh, this message translates to:
  /// **'这道题的配图没能加载，可以重新拍一次'**
  String get problemFigureMissing;

  /// No description provided for @problemTablePlaceholder.
  ///
  /// In zh, this message translates to:
  /// **'（表格）'**
  String get problemTablePlaceholder;

  /// No description provided for @tutorTitle.
  ///
  /// In zh, this message translates to:
  /// **'引导讲题'**
  String get tutorTitle;

  /// No description provided for @tutorPhaseUnderstand.
  ///
  /// In zh, this message translates to:
  /// **'理解题意'**
  String get tutorPhaseUnderstand;

  /// No description provided for @tutorPhaseStrategy.
  ///
  /// In zh, this message translates to:
  /// **'找思路'**
  String get tutorPhaseStrategy;

  /// No description provided for @tutorPhaseSolve.
  ///
  /// In zh, this message translates to:
  /// **'分步做'**
  String get tutorPhaseSolve;

  /// No description provided for @tutorPhaseAnswer.
  ///
  /// In zh, this message translates to:
  /// **'得出答案'**
  String get tutorPhaseAnswer;

  /// No description provided for @tutorPhaseSummary.
  ///
  /// In zh, this message translates to:
  /// **'总结方法'**
  String get tutorPhaseSummary;

  /// No description provided for @tutorPhaseVariant.
  ///
  /// In zh, this message translates to:
  /// **'变式巩固'**
  String get tutorPhaseVariant;

  /// No description provided for @tutorPhaseCompleted.
  ///
  /// In zh, this message translates to:
  /// **'讲完了'**
  String get tutorPhaseCompleted;

  /// No description provided for @tutorProgress.
  ///
  /// In zh, this message translates to:
  /// **'讲题进度：第 {step} 步，共 {total} 步，{name}'**
  String tutorProgress(int step, int total, String name);

  /// No description provided for @tutorProgressDone.
  ///
  /// In zh, this message translates to:
  /// **'讲题进度：全部完成'**
  String get tutorProgressDone;

  /// No description provided for @tutorProgressSteps.
  ///
  /// In zh, this message translates to:
  /// **'已完成 {done} / {total} 步'**
  String tutorProgressSteps(int done, int total);

  /// No description provided for @tutorProgressStepsSemantics.
  ///
  /// In zh, this message translates to:
  /// **'讲题进度：已完成 {done} 步，共 {total} 步'**
  String tutorProgressStepsSemantics(int done, int total);

  /// No description provided for @tutorProblemTitle.
  ///
  /// In zh, this message translates to:
  /// **'题目'**
  String get tutorProblemTitle;

  /// No description provided for @tutorStop.
  ///
  /// In zh, this message translates to:
  /// **'停止'**
  String get tutorStop;

  /// No description provided for @tutorPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停回复'**
  String get tutorPause;

  /// No description provided for @tutorAiGeneratedFooter.
  ///
  /// In zh, this message translates to:
  /// **'内容由AI生成'**
  String get tutorAiGeneratedFooter;

  /// No description provided for @tutorEnd.
  ///
  /// In zh, this message translates to:
  /// **'结束讲题'**
  String get tutorEnd;

  /// No description provided for @tutorEndConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'现在结束讲题？'**
  String get tutorEndConfirmTitle;

  /// No description provided for @tutorEndConfirmMessage.
  ///
  /// In zh, this message translates to:
  /// **'这道题还没讲完。结束后可以在错题本里重新做。'**
  String get tutorEndConfirmMessage;

  /// No description provided for @tutorKeepGoing.
  ///
  /// In zh, this message translates to:
  /// **'继续讲'**
  String get tutorKeepGoing;

  /// No description provided for @tutorBackHome.
  ///
  /// In zh, this message translates to:
  /// **'回到首页'**
  String get tutorBackHome;

  /// No description provided for @tutorNextProblem.
  ///
  /// In zh, this message translates to:
  /// **'再拍一道'**
  String get tutorNextProblem;

  /// No description provided for @tutorBackToLatest.
  ///
  /// In zh, this message translates to:
  /// **'回到最新'**
  String get tutorBackToLatest;

  /// No description provided for @tutorInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'回复被中断了'**
  String get tutorInterrupted;

  /// No description provided for @tutorResumeInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'上次的回复被中断了'**
  String get tutorResumeInterrupted;

  /// No description provided for @tutorIdleNudge.
  ///
  /// In zh, this message translates to:
  /// **'还在吗？卡住了可以点「给我提示」。'**
  String get tutorIdleNudge;

  /// No description provided for @tutorInputHint.
  ///
  /// In zh, this message translates to:
  /// **'输入你的答案或想法'**
  String get tutorInputHint;

  /// No description provided for @tutorInputChoiceHint.
  ///
  /// In zh, this message translates to:
  /// **'也可以打字说说你的想法'**
  String get tutorInputChoiceHint;

  /// No description provided for @tutorSend.
  ///
  /// In zh, this message translates to:
  /// **'发送'**
  String get tutorSend;

  /// No description provided for @tutorKeyboard.
  ///
  /// In zh, this message translates to:
  /// **'输入文字'**
  String get tutorKeyboard;

  /// No description provided for @tutorHintButton.
  ///
  /// In zh, this message translates to:
  /// **'给我提示 · L{level}'**
  String tutorHintButton(int level);

  /// No description provided for @tutorHintLevel.
  ///
  /// In zh, this message translates to:
  /// **'提示 L{level}'**
  String tutorHintLevel(int level);

  /// No description provided for @tutorAskHint.
  ///
  /// In zh, this message translates to:
  /// **'给我一个提示（L{level}）'**
  String tutorAskHint(int level);

  /// No description provided for @tutorHintLockedTryFirst.
  ///
  /// In zh, this message translates to:
  /// **'先试一次，再看下一级提示'**
  String get tutorHintLockedTryFirst;

  /// No description provided for @tutorHintLockedAttempts.
  ///
  /// In zh, this message translates to:
  /// **'再自己试 {count} 次，就能看完整讲解'**
  String tutorHintLockedAttempts(int count);

  /// No description provided for @tutorHintLockedMax.
  ///
  /// In zh, this message translates to:
  /// **'提示已经全部给出'**
  String get tutorHintLockedMax;

  /// No description provided for @tutorQuickDontUnderstand.
  ///
  /// In zh, this message translates to:
  /// **'我不懂这一步'**
  String get tutorQuickDontUnderstand;

  /// No description provided for @tutorQuickRephrase.
  ///
  /// In zh, this message translates to:
  /// **'换个说法'**
  String get tutorQuickRephrase;

  /// No description provided for @tutorQuickSolved.
  ///
  /// In zh, this message translates to:
  /// **'我已经做出来了'**
  String get tutorQuickSolved;

  /// No description provided for @tutorVariantTitle.
  ///
  /// In zh, this message translates to:
  /// **'同类题'**
  String get tutorVariantTitle;

  /// No description provided for @tutorUnsupportedBlock.
  ///
  /// In zh, this message translates to:
  /// **'这部分内容需要升级 App 后才能查看'**
  String get tutorUnsupportedBlock;

  /// No description provided for @tutorInteractiveUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'当前环境不支持互动内容'**
  String get tutorInteractiveUnavailable;

  /// No description provided for @tutorCompleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'这道题讲完啦！'**
  String get tutorCompleteTitle;

  /// No description provided for @tutorStoppedTitle.
  ///
  /// In zh, this message translates to:
  /// **'今天先到这里'**
  String get tutorStoppedTitle;

  /// No description provided for @tutorCompleteResize.
  ///
  /// In zh, this message translates to:
  /// **'拖动调整讲题结束面板高度'**
  String get tutorCompleteResize;

  /// No description provided for @tutorCompleteExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开讲题结束面板'**
  String get tutorCompleteExpand;

  /// No description provided for @tutorCompleteCollapse.
  ///
  /// In zh, this message translates to:
  /// **'收起讲题结束面板'**
  String get tutorCompleteCollapse;

  /// No description provided for @tutorCompleteMinutes.
  ///
  /// In zh, this message translates to:
  /// **'用时 {minutes} 分钟'**
  String tutorCompleteMinutes(int minutes);

  /// No description provided for @tutorCompleteNoHints.
  ///
  /// In zh, this message translates to:
  /// **'没有用提示'**
  String get tutorCompleteNoHints;

  /// No description provided for @tutorCompleteHints.
  ///
  /// In zh, this message translates to:
  /// **'用了 {count} 次提示（最高 L{level}）'**
  String tutorCompleteHints(int count, int level);

  /// No description provided for @tutorCompleteIndependent.
  ///
  /// In zh, this message translates to:
  /// **'独立完成'**
  String get tutorCompleteIndependent;

  /// No description provided for @tutorCompleteAddedToReview.
  ///
  /// In zh, this message translates to:
  /// **'已加入错题本和复习计划'**
  String get tutorCompleteAddedToReview;

  /// No description provided for @tutorCompleteEncourageNoHints.
  ///
  /// In zh, this message translates to:
  /// **'一个提示都没用，全靠自己想出来的。'**
  String get tutorCompleteEncourageNoHints;

  /// No description provided for @tutorCompleteEncourageLightHints.
  ///
  /// In zh, this message translates to:
  /// **'只借了一点提示，关键的步骤是你自己走完的。'**
  String get tutorCompleteEncourageLightHints;

  /// No description provided for @tutorCompleteEncourageHelped.
  ///
  /// In zh, this message translates to:
  /// **'这道题有点难，能把解法讲通就是收获。过几天再来试试，会比今天顺。'**
  String get tutorCompleteEncourageHelped;

  /// No description provided for @tutorCompleteEncourageUnsolved.
  ///
  /// In zh, this message translates to:
  /// **'这道题先到这里也没关系。过几天再来试试，会比今天顺。'**
  String get tutorCompleteEncourageUnsolved;

  /// No description provided for @explainEntry.
  ///
  /// In zh, this message translates to:
  /// **'看板书讲解'**
  String get explainEntry;

  /// No description provided for @explainTitle.
  ///
  /// In zh, this message translates to:
  /// **'板书讲解'**
  String get explainTitle;

  /// No description provided for @explainAnalysis.
  ///
  /// In zh, this message translates to:
  /// **'思路分析'**
  String get explainAnalysis;

  /// No description provided for @explainStandardSpeed.
  ///
  /// In zh, this message translates to:
  /// **'标准语速'**
  String get explainStandardSpeed;

  /// No description provided for @explainOptions.
  ///
  /// In zh, this message translates to:
  /// **'讲解选项'**
  String get explainOptions;

  /// No description provided for @explainProblem.
  ///
  /// In zh, this message translates to:
  /// **'题目'**
  String get explainProblem;

  /// No description provided for @explainPreparing.
  ///
  /// In zh, this message translates to:
  /// **'正在备课板书…'**
  String get explainPreparing;

  /// No description provided for @explainThinkingNext.
  ///
  /// In zh, this message translates to:
  /// **'正在想下一步…'**
  String get explainThinkingNext;

  /// No description provided for @explainInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'后面的没能收到'**
  String get explainInterrupted;

  /// No description provided for @explainUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'这道题的完整讲解暂时没准备好。'**
  String get explainUnavailable;

  /// No description provided for @explainPause.
  ///
  /// In zh, this message translates to:
  /// **'暂停'**
  String get explainPause;

  /// No description provided for @explainResume.
  ///
  /// In zh, this message translates to:
  /// **'继续讲解'**
  String get explainResume;

  /// No description provided for @explainViewProblem.
  ///
  /// In zh, this message translates to:
  /// **'查看原题'**
  String get explainViewProblem;

  /// No description provided for @explainHelpLine.
  ///
  /// In zh, this message translates to:
  /// **'解释这一行'**
  String get explainHelpLine;

  /// No description provided for @explainHelpQuestion.
  ///
  /// In zh, this message translates to:
  /// **'请结合原题，解释这一行的含义，以及这一步为什么成立。'**
  String get explainHelpQuestion;

  /// No description provided for @explainReplaySentence.
  ///
  /// In zh, this message translates to:
  /// **'重听这一句'**
  String get explainReplaySentence;

  /// No description provided for @explainJumpHere.
  ///
  /// In zh, this message translates to:
  /// **'从这里讲'**
  String get explainJumpHere;

  /// No description provided for @explainVoiceOn.
  ///
  /// In zh, this message translates to:
  /// **'打开语音'**
  String get explainVoiceOn;

  /// No description provided for @explainVoiceOff.
  ///
  /// In zh, this message translates to:
  /// **'静音'**
  String get explainVoiceOff;

  /// No description provided for @explainVoiceParentOff.
  ///
  /// In zh, this message translates to:
  /// **'家长关闭了声音'**
  String get explainVoiceParentOff;

  /// No description provided for @explainVoiceUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'朗读暂时用不了，先看字幕'**
  String get explainVoiceUnavailable;

  /// No description provided for @explainReturnToCurrent.
  ///
  /// In zh, this message translates to:
  /// **'回到当前讲解'**
  String get explainReturnToCurrent;

  /// No description provided for @explainPrevious.
  ///
  /// In zh, this message translates to:
  /// **'上一步'**
  String get explainPrevious;

  /// No description provided for @explainNext.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get explainNext;

  /// No description provided for @explainSpeedTooltip.
  ///
  /// In zh, this message translates to:
  /// **'播放速度'**
  String get explainSpeedTooltip;

  /// No description provided for @explainSpeedValue.
  ///
  /// In zh, this message translates to:
  /// **'{speed}×'**
  String explainSpeedValue(String speed);

  /// No description provided for @explainProgress.
  ///
  /// In zh, this message translates to:
  /// **'{current} / {total}'**
  String explainProgress(int current, int total);

  /// No description provided for @explainReplay.
  ///
  /// In zh, this message translates to:
  /// **'再看一遍'**
  String get explainReplay;

  /// No description provided for @explainFinished.
  ///
  /// In zh, this message translates to:
  /// **'看完了'**
  String get explainFinished;

  /// No description provided for @explainSpeaking.
  ///
  /// In zh, this message translates to:
  /// **'正在讲'**
  String get explainSpeaking;

  /// No description provided for @askTitle.
  ///
  /// In zh, this message translates to:
  /// **'问 AI'**
  String get askTitle;

  /// No description provided for @askHomePill.
  ///
  /// In zh, this message translates to:
  /// **'问一问'**
  String get askHomePill;

  /// No description provided for @askIntro.
  ///
  /// In zh, this message translates to:
  /// **'问概念、公式、方法，或者哪类题总错；具体的题拍下来讲。'**
  String get askIntro;

  /// No description provided for @askExampleNegative.
  ///
  /// In zh, this message translates to:
  /// **'为什么负负得正？'**
  String get askExampleNegative;

  /// No description provided for @askExampleFormula.
  ///
  /// In zh, this message translates to:
  /// **'完全平方公式是怎么来的？'**
  String get askExampleFormula;

  /// No description provided for @askExampleMethod.
  ///
  /// In zh, this message translates to:
  /// **'分式方程总出错怎么办？'**
  String get askExampleMethod;

  /// No description provided for @askInputHint.
  ///
  /// In zh, this message translates to:
  /// **'想问什么，写在这里'**
  String get askInputHint;

  /// No description provided for @askVoiceInput.
  ///
  /// In zh, this message translates to:
  /// **'语音输入'**
  String get askVoiceInput;

  /// No description provided for @askVoicePreparing.
  ///
  /// In zh, this message translates to:
  /// **'正在准备录音…'**
  String get askVoicePreparing;

  /// No description provided for @askVoiceRecording.
  ///
  /// In zh, this message translates to:
  /// **'正在录音，说完后点「转成文字」。'**
  String get askVoiceRecording;

  /// No description provided for @askVoiceFinish.
  ///
  /// In zh, this message translates to:
  /// **'转成文字'**
  String get askVoiceFinish;

  /// No description provided for @askVoiceTranscribing.
  ///
  /// In zh, this message translates to:
  /// **'正在转成文字…'**
  String get askVoiceTranscribing;

  /// No description provided for @askVoicePermission.
  ///
  /// In zh, this message translates to:
  /// **'请在系统设置中允许 AIClass 访问麦克风。'**
  String get askVoicePermission;

  /// No description provided for @askVoiceRecordingFailed.
  ///
  /// In zh, this message translates to:
  /// **'录音失败，请重新录音。'**
  String get askVoiceRecordingFailed;

  /// No description provided for @askVoiceInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'录音或转写已中断，请重新录音。'**
  String get askVoiceInterrupted;

  /// No description provided for @askVoiceNoSpeech.
  ///
  /// In zh, this message translates to:
  /// **'没有识别到语音，请重新录音。'**
  String get askVoiceNoSpeech;

  /// No description provided for @askVoiceTranscriptionFailed.
  ///
  /// In zh, this message translates to:
  /// **'语音转写失败，可以重试或继续打字。'**
  String get askVoiceTranscriptionFailed;

  /// No description provided for @askInputCompletedHint.
  ///
  /// In zh, this message translates to:
  /// **'这个问题聊完了，点「问新问题」接着问'**
  String get askInputCompletedHint;

  /// No description provided for @askNewQuestion.
  ///
  /// In zh, this message translates to:
  /// **'问新问题'**
  String get askNewQuestion;

  /// No description provided for @askQuickDontUnderstand.
  ///
  /// In zh, this message translates to:
  /// **'我不懂'**
  String get askQuickDontUnderstand;

  /// No description provided for @askQuickRephrase.
  ///
  /// In zh, this message translates to:
  /// **'换个说法'**
  String get askQuickRephrase;

  /// No description provided for @askQuickUnderstood.
  ///
  /// In zh, this message translates to:
  /// **'我懂了'**
  String get askQuickUnderstood;

  /// No description provided for @askNextStepLabel.
  ///
  /// In zh, this message translates to:
  /// **'下一步'**
  String get askNextStepLabel;

  /// No description provided for @askNextPractice.
  ///
  /// In zh, this message translates to:
  /// **'练「{name}」'**
  String askNextPractice(String name);

  /// No description provided for @askNextPracticeAction.
  ///
  /// In zh, this message translates to:
  /// **'去练一组'**
  String get askNextPracticeAction;

  /// No description provided for @askNextMistakes.
  ///
  /// In zh, this message translates to:
  /// **'看「{name}」的错题'**
  String askNextMistakes(String name);

  /// No description provided for @askNextMistakesAction.
  ///
  /// In zh, this message translates to:
  /// **'看错题'**
  String get askNextMistakesAction;

  /// No description provided for @askNextTutor.
  ///
  /// In zh, this message translates to:
  /// **'这道题用讲题一步步做'**
  String get askNextTutor;

  /// No description provided for @askNextTutorAction.
  ///
  /// In zh, this message translates to:
  /// **'开始讲题'**
  String get askNextTutorAction;

  /// No description provided for @askNextCapture.
  ///
  /// In zh, this message translates to:
  /// **'把这道题拍下来，用讲题一步步做'**
  String get askNextCapture;

  /// No description provided for @askNextCaptureAction.
  ///
  /// In zh, this message translates to:
  /// **'去拍题'**
  String get askNextCaptureAction;

  /// No description provided for @askActivityThink.
  ///
  /// In zh, this message translates to:
  /// **'想想怎么讲'**
  String get askActivityThink;

  /// No description provided for @subjectMath.
  ///
  /// In zh, this message translates to:
  /// **'数学'**
  String get subjectMath;

  /// No description provided for @subjectChinese.
  ///
  /// In zh, this message translates to:
  /// **'语文'**
  String get subjectChinese;

  /// No description provided for @subjectEnglish.
  ///
  /// In zh, this message translates to:
  /// **'英语'**
  String get subjectEnglish;

  /// No description provided for @subjectPhysics.
  ///
  /// In zh, this message translates to:
  /// **'物理'**
  String get subjectPhysics;

  /// No description provided for @subjectChemistry.
  ///
  /// In zh, this message translates to:
  /// **'化学'**
  String get subjectChemistry;

  /// No description provided for @subjectBiology.
  ///
  /// In zh, this message translates to:
  /// **'生物学'**
  String get subjectBiology;

  /// No description provided for @subjectHistory.
  ///
  /// In zh, this message translates to:
  /// **'历史'**
  String get subjectHistory;

  /// No description provided for @subjectGeography.
  ///
  /// In zh, this message translates to:
  /// **'地理'**
  String get subjectGeography;

  /// No description provided for @subjectMorality.
  ///
  /// In zh, this message translates to:
  /// **'道德与法治'**
  String get subjectMorality;

  /// No description provided for @subjectSelect.
  ///
  /// In zh, this message translates to:
  /// **'科目'**
  String get subjectSelect;

  /// No description provided for @practiceStartChapterTitle.
  ///
  /// In zh, this message translates to:
  /// **'从「{name}」开始'**
  String practiceStartChapterTitle(String name);

  /// No description provided for @practiceGeneratingFor.
  ///
  /// In zh, this message translates to:
  /// **'AI 正在为「{name}」出题'**
  String practiceGeneratingFor(String name);

  /// No description provided for @practiceGeneratingDone.
  ///
  /// In zh, this message translates to:
  /// **'第 {n} 道出好了'**
  String practiceGeneratingDone(int n);

  /// No description provided for @practiceGeneratingRunning.
  ///
  /// In zh, this message translates to:
  /// **'正在出第 {n} 道'**
  String practiceGeneratingRunning(int n);

  /// No description provided for @practiceGeneratingAnnounce.
  ///
  /// In zh, this message translates to:
  /// **'AI 正在为「{name}」出题，{step}'**
  String practiceGeneratingAnnounce(String name, String step);

  /// No description provided for @practiceGeneratingMistakes.
  ///
  /// In zh, this message translates to:
  /// **'照着你做错的题出'**
  String get practiceGeneratingMistakes;

  /// No description provided for @practiceKpContents.
  ///
  /// In zh, this message translates to:
  /// **'这一章的目录'**
  String get practiceKpContents;

  /// No description provided for @practiceKpPracticeSkill.
  ///
  /// In zh, this message translates to:
  /// **'练这个'**
  String get practiceKpPracticeSkill;

  /// No description provided for @practiceGenerateCap.
  ///
  /// In zh, this message translates to:
  /// **'今天出的题够多了，明天再来'**
  String get practiceGenerateCap;

  /// No description provided for @practiceGenerateUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'现在出不了题，过一会儿再试'**
  String get practiceGenerateUnavailable;

  /// No description provided for @mistakesSubject.
  ///
  /// In zh, this message translates to:
  /// **'科目'**
  String get mistakesSubject;

  /// No description provided for @mistakesAllSubjects.
  ///
  /// In zh, this message translates to:
  /// **'全部科目'**
  String get mistakesAllSubjects;

  /// No description provided for @mistakesKnowledgeGroups.
  ///
  /// In zh, this message translates to:
  /// **'知识分类'**
  String get mistakesKnowledgeGroups;

  /// No description provided for @mistakesUnclassified.
  ///
  /// In zh, this message translates to:
  /// **'未分类'**
  String get mistakesUnclassified;

  /// No description provided for @mistakesSubjectEmpty.
  ///
  /// In zh, this message translates to:
  /// **'这个科目还没有错题'**
  String get mistakesSubjectEmpty;

  /// No description provided for @mistakesShelfPosition.
  ///
  /// In zh, this message translates to:
  /// **'{current} / {total}'**
  String mistakesShelfPosition(int current, int total);

  /// No description provided for @mistakesShelfDue.
  ///
  /// In zh, this message translates to:
  /// **'{count} 道待复习'**
  String mistakesShelfDue(int count);

  /// No description provided for @mistakesShelfFocusHint.
  ///
  /// In zh, this message translates to:
  /// **'点一下移到中间，再点一下进入'**
  String get mistakesShelfFocusHint;

  /// No description provided for @mistakesTitle.
  ///
  /// In zh, this message translates to:
  /// **'错题本'**
  String get mistakesTitle;

  /// No description provided for @mistakesEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'还没有错题'**
  String get mistakesEmptyTitle;

  /// No description provided for @mistakesEmptyMessage.
  ///
  /// In zh, this message translates to:
  /// **'拍一道不会的题试试？讲题时用过大提示或做错过的题，会自动收进这里。'**
  String get mistakesEmptyMessage;

  /// No description provided for @mistakesSelectHint.
  ///
  /// In zh, this message translates to:
  /// **'从左边选择一道错题'**
  String get mistakesSelectHint;

  /// No description provided for @mistakesNoMatch.
  ///
  /// In zh, this message translates to:
  /// **'没有符合条件的错题'**
  String get mistakesNoMatch;

  /// No description provided for @mistakesFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get mistakesFilterAll;

  /// No description provided for @mistakesFilterWithCount.
  ///
  /// In zh, this message translates to:
  /// **'{label} {count}'**
  String mistakesFilterWithCount(String label, int count);

  /// No description provided for @mistakesDueBanner.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 道错题到了复习时间'**
  String mistakesDueBanner(int count);

  /// No description provided for @mistakesFilterDue.
  ///
  /// In zh, this message translates to:
  /// **'待复习'**
  String get mistakesFilterDue;

  /// No description provided for @mistakesFilterMastered.
  ///
  /// In zh, this message translates to:
  /// **'已掌握'**
  String get mistakesFilterMastered;

  /// No description provided for @mistakesFilterCause.
  ///
  /// In zh, this message translates to:
  /// **'错因'**
  String get mistakesFilterCause;

  /// No description provided for @mistakesFilterAllCauses.
  ///
  /// In zh, this message translates to:
  /// **'全部错因'**
  String get mistakesFilterAllCauses;

  /// No description provided for @mistakesFilterKnowledge.
  ///
  /// In zh, this message translates to:
  /// **'知识点'**
  String get mistakesFilterKnowledge;

  /// No description provided for @mistakesFilterAllKnowledge.
  ///
  /// In zh, this message translates to:
  /// **'全部知识点'**
  String get mistakesFilterAllKnowledge;

  /// No description provided for @mistakesStatusMastered.
  ///
  /// In zh, this message translates to:
  /// **'已掌握'**
  String get mistakesStatusMastered;

  /// No description provided for @mistakesMastery.
  ///
  /// In zh, this message translates to:
  /// **'掌握进度'**
  String get mistakesMastery;

  /// No description provided for @mistakesMasteryStep.
  ///
  /// In zh, this message translates to:
  /// **'{level} / {total}'**
  String mistakesMasteryStep(int level, int total);

  /// No description provided for @mistakesDetailTitle.
  ///
  /// In zh, this message translates to:
  /// **'错题详情'**
  String get mistakesDetailTitle;

  /// No description provided for @mistakesNotFound.
  ///
  /// In zh, this message translates to:
  /// **'这道错题已经不存在了'**
  String get mistakesNotFound;

  /// No description provided for @mistakesChangeCause.
  ///
  /// In zh, this message translates to:
  /// **'修改错因'**
  String get mistakesChangeCause;

  /// No description provided for @mistakesSetCause.
  ///
  /// In zh, this message translates to:
  /// **'标记错因'**
  String get mistakesSetCause;

  /// No description provided for @mistakesDraftTitle.
  ///
  /// In zh, this message translates to:
  /// **'你当时的草稿'**
  String get mistakesDraftTitle;

  /// No description provided for @mistakesDraftSemantics.
  ///
  /// In zh, this message translates to:
  /// **'手写草稿，共 {count} 笔'**
  String mistakesDraftSemantics(int count);

  /// No description provided for @mistakesDiagnosisLabel.
  ///
  /// In zh, this message translates to:
  /// **'讲题时发现的误解'**
  String get mistakesDiagnosisLabel;

  /// No description provided for @mistakesRecapLabel.
  ///
  /// In zh, this message translates to:
  /// **'讲完时的点评'**
  String get mistakesRecapLabel;

  /// No description provided for @mistakesPracticeMisconception.
  ///
  /// In zh, this message translates to:
  /// **'针对这个误解练一组'**
  String get mistakesPracticeMisconception;

  /// No description provided for @mistakesReveal.
  ///
  /// In zh, this message translates to:
  /// **'查看'**
  String get mistakesReveal;

  /// No description provided for @mistakesRevealHint.
  ///
  /// In zh, this message translates to:
  /// **'答案和方法先遮住，自己想一想再看'**
  String get mistakesRevealHint;

  /// No description provided for @mistakesAnswer.
  ///
  /// In zh, this message translates to:
  /// **'答案'**
  String get mistakesAnswer;

  /// No description provided for @mistakesMethod.
  ///
  /// In zh, this message translates to:
  /// **'方法'**
  String get mistakesMethod;

  /// No description provided for @mistakesNoAnswerYet.
  ///
  /// In zh, this message translates to:
  /// **'还没有讲解记录。点「重做一遍」，讲完就会有答案和方法。'**
  String get mistakesNoAnswerYet;

  /// No description provided for @mistakesHistory.
  ///
  /// In zh, this message translates to:
  /// **'复习记录'**
  String get mistakesHistory;

  /// No description provided for @mistakesRedo.
  ///
  /// In zh, this message translates to:
  /// **'重做一遍'**
  String get mistakesRedo;

  /// No description provided for @mistakesMarkMastered.
  ///
  /// In zh, this message translates to:
  /// **'标记为已掌握'**
  String get mistakesMarkMastered;

  /// No description provided for @mistakesUnmarkMastered.
  ///
  /// In zh, this message translates to:
  /// **'取消已掌握'**
  String get mistakesUnmarkMastered;

  /// No description provided for @mistakesMarkedMastered.
  ///
  /// In zh, this message translates to:
  /// **'这道题已掌握，不会再出现在复习里'**
  String get mistakesMarkedMastered;

  /// No description provided for @mistakesDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除这道错题？'**
  String get mistakesDeleteTitle;

  /// No description provided for @mistakesDeleteMessage.
  ///
  /// In zh, this message translates to:
  /// **'删除后复习记录也会一起删除，无法恢复。'**
  String get mistakesDeleteMessage;

  /// No description provided for @reviewTitle.
  ///
  /// In zh, this message translates to:
  /// **'复习'**
  String get reviewTitle;

  /// No description provided for @reviewTodayCount.
  ///
  /// In zh, this message translates to:
  /// **'今天要复习 {count} 道'**
  String reviewTodayCount(int count);

  /// No description provided for @reviewEstimate.
  ///
  /// In zh, this message translates to:
  /// **'大约 {minutes} 分钟'**
  String reviewEstimate(int minutes);

  /// No description provided for @reviewStart.
  ///
  /// In zh, this message translates to:
  /// **'开始复习'**
  String get reviewStart;

  /// No description provided for @reviewAllDoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'今天的复习完成了'**
  String get reviewAllDoneTitle;

  /// No description provided for @reviewAllDoneMessage.
  ///
  /// In zh, this message translates to:
  /// **'明天再来，快忘的题会准时出现。'**
  String get reviewAllDoneMessage;

  /// No description provided for @reviewForecastTitle.
  ///
  /// In zh, this message translates to:
  /// **'未来 7 天'**
  String get reviewForecastTitle;

  /// No description provided for @reviewMasteredTotal.
  ///
  /// In zh, this message translates to:
  /// **'已掌握'**
  String get reviewMasteredTotal;

  /// No description provided for @reviewActiveTotal.
  ///
  /// In zh, this message translates to:
  /// **'复习中'**
  String get reviewActiveTotal;

  /// No description provided for @reviewMasteredShare.
  ///
  /// In zh, this message translates to:
  /// **'已掌握 {mastered} / {total} 道'**
  String reviewMasteredShare(int mastered, int total);

  /// No description provided for @reviewProgress.
  ///
  /// In zh, this message translates to:
  /// **'第 {current} / {total} 题'**
  String reviewProgress(int current, int total);

  /// No description provided for @reviewDoItFirst.
  ///
  /// In zh, this message translates to:
  /// **'先在纸上或草稿纸上做一做。做好了，再看答案。'**
  String get reviewDoItFirst;

  /// No description provided for @reviewReveal.
  ///
  /// In zh, this message translates to:
  /// **'我做好了，看答案'**
  String get reviewReveal;

  /// No description provided for @reviewSelfAssess.
  ///
  /// In zh, this message translates to:
  /// **'你这次做得怎么样？'**
  String get reviewSelfAssess;

  /// No description provided for @reviewOutcomeIndependent.
  ///
  /// In zh, this message translates to:
  /// **'做对了'**
  String get reviewOutcomeIndependent;

  /// No description provided for @reviewOutcomeWithHelp.
  ///
  /// In zh, this message translates to:
  /// **'看了答案才会'**
  String get reviewOutcomeWithHelp;

  /// No description provided for @reviewOutcomeWrong.
  ///
  /// In zh, this message translates to:
  /// **'做错了'**
  String get reviewOutcomeWrong;

  /// No description provided for @reviewFinishedTitle.
  ///
  /// In zh, this message translates to:
  /// **'复习完成：{count} 道'**
  String reviewFinishedTitle(int count);

  /// No description provided for @reviewFinishedPromoted.
  ///
  /// In zh, this message translates to:
  /// **'进入下一轮'**
  String get reviewFinishedPromoted;

  /// No description provided for @reviewFinishedMastered.
  ///
  /// In zh, this message translates to:
  /// **'已经掌握'**
  String get reviewFinishedMastered;

  /// No description provided for @reviewFinishedTomorrow.
  ///
  /// In zh, this message translates to:
  /// **'明天到期'**
  String get reviewFinishedTomorrow;

  /// No description provided for @eyeRestTitle.
  ///
  /// In zh, this message translates to:
  /// **'休息一下眼睛吧'**
  String get eyeRestTitle;

  /// No description provided for @eyeRestMessage.
  ///
  /// In zh, this message translates to:
  /// **'看看远处（6 米以外）20 秒，让眼睛放松一下。'**
  String get eyeRestMessage;

  /// No description provided for @eyeRestSnooze.
  ///
  /// In zh, this message translates to:
  /// **'再学 5 分钟'**
  String get eyeRestSnooze;

  /// No description provided for @eyeRestContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续学习'**
  String get eyeRestContinue;

  /// No description provided for @eyeLimitTitle.
  ///
  /// In zh, this message translates to:
  /// **'今天的学习时间到了'**
  String get eyeLimitTitle;

  /// No description provided for @eyeLimitMessage.
  ///
  /// In zh, this message translates to:
  /// **'今天已经使用 {minutes} 分钟，达到了家长设置的时长。可以把手上这道题做完。'**
  String eyeLimitMessage(int minutes);

  /// No description provided for @eyeLimitDismiss.
  ///
  /// In zh, this message translates to:
  /// **'我知道了'**
  String get eyeLimitDismiss;

  /// No description provided for @parentTitle.
  ///
  /// In zh, this message translates to:
  /// **'家长模式'**
  String get parentTitle;

  /// No description provided for @parentExit.
  ///
  /// In zh, this message translates to:
  /// **'退出家长模式'**
  String get parentExit;

  /// No description provided for @parentReportTitle.
  ///
  /// In zh, this message translates to:
  /// **'本周学习报告'**
  String get parentReportTitle;

  /// No description provided for @parentStatDays.
  ///
  /// In zh, this message translates to:
  /// **'使用天数'**
  String get parentStatDays;

  /// No description provided for @parentStatMinutes.
  ///
  /// In zh, this message translates to:
  /// **'使用分钟'**
  String get parentStatMinutes;

  /// No description provided for @parentStatSessions.
  ///
  /// In zh, this message translates to:
  /// **'讲题数'**
  String get parentStatSessions;

  /// No description provided for @parentStatIndependent.
  ///
  /// In zh, this message translates to:
  /// **'独立完成 / 讲题次数'**
  String get parentStatIndependent;

  /// No description provided for @parentStatReviews.
  ///
  /// In zh, this message translates to:
  /// **'复习次数'**
  String get parentStatReviews;

  /// No description provided for @parentStatMastered.
  ///
  /// In zh, this message translates to:
  /// **'新掌握知识点'**
  String get parentStatMastered;

  /// No description provided for @parentPracticeTitle.
  ///
  /// In zh, this message translates to:
  /// **'练习与掌握'**
  String get parentPracticeTitle;

  /// No description provided for @parentPracticeNone.
  ///
  /// In zh, this message translates to:
  /// **'本周还没有做练习'**
  String get parentPracticeNone;

  /// No description provided for @parentPracticeSummary.
  ///
  /// In zh, this message translates to:
  /// **'练了 {sets} 组，共 {answered} 题，答对 {percent}'**
  String parentPracticeSummary(int sets, int answered, String percent);

  /// No description provided for @parentMasteredPoints.
  ///
  /// In zh, this message translates to:
  /// **'新掌握的知识点'**
  String get parentMasteredPoints;

  /// No description provided for @parentStuckPoints.
  ///
  /// In zh, this message translates to:
  /// **'仍在卡点的知识点'**
  String get parentStuckPoints;

  /// No description provided for @parentWeakPoints.
  ///
  /// In zh, this message translates to:
  /// **'需要加强的知识点'**
  String get parentWeakPoints;

  /// No description provided for @parentNoWeakPoints.
  ///
  /// In zh, this message translates to:
  /// **'本周没有新增错题，继续保持！'**
  String get parentNoWeakPoints;

  /// No description provided for @parentWeakPointCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 道错题'**
  String parentWeakPointCount(int count);

  /// No description provided for @parentSuggestions.
  ///
  /// In zh, this message translates to:
  /// **'给家长的建议'**
  String get parentSuggestions;

  /// No description provided for @parentSuggestWeakPoint.
  ///
  /// In zh, this message translates to:
  /// **'这周孩子在「{name}」上错得比较多。可以请孩子把错题本里的这类题讲给你听，能讲清楚才是真的会了。'**
  String parentSuggestWeakPoint(String name);

  /// No description provided for @parentSuggestStuck.
  ///
  /// In zh, this message translates to:
  /// **'孩子在「{name}」上一直卡着。可以陪他看看前面的基础，或者让他在做题时点「AI 带我做这题」。'**
  String parentSuggestStuck(String name);

  /// No description provided for @parentSuggestPraise.
  ///
  /// In zh, this message translates to:
  /// **'本周 {percent}% 的题是孩子独立完成的，值得具体地表扬一下这份坚持。'**
  String parentSuggestPraise(int percent);

  /// No description provided for @parentSuggestBacklog.
  ///
  /// In zh, this message translates to:
  /// **'有 {count} 道题等待复习。每天 10 分钟就能跟上，可以和孩子约定一个固定的复习时间。'**
  String parentSuggestBacklog(int count);

  /// No description provided for @parentSuggestStart.
  ///
  /// In zh, this message translates to:
  /// **'这周还没有开始使用。下次写作业卡住时，可以提醒孩子拍题试试。'**
  String get parentSuggestStart;

  /// No description provided for @parentSuggestKeepGoing.
  ///
  /// In zh, this message translates to:
  /// **'这周状态不错，继续保持现在的节奏。'**
  String get parentSuggestKeepGoing;

  /// No description provided for @parentSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get parentSettingsTitle;

  /// No description provided for @parentDailyLimit.
  ///
  /// In zh, this message translates to:
  /// **'每日使用上限'**
  String get parentDailyLimit;

  /// No description provided for @parentDailyLimitUnlimited.
  ///
  /// In zh, this message translates to:
  /// **'不限'**
  String get parentDailyLimitUnlimited;

  /// No description provided for @parentBreakInterval.
  ///
  /// In zh, this message translates to:
  /// **'休息提醒间隔'**
  String get parentBreakInterval;

  /// No description provided for @parentStrictness.
  ///
  /// In zh, this message translates to:
  /// **'提示严格度'**
  String get parentStrictness;

  /// No description provided for @parentDailySetLimit.
  ///
  /// In zh, this message translates to:
  /// **'每天最多练几组'**
  String get parentDailySetLimit;

  /// No description provided for @parentDailySetLimitHint.
  ///
  /// In zh, this message translates to:
  /// **'只管练习；错题复习不受限制。做满之后，推荐和「开始」都会先停一停。'**
  String get parentDailySetLimitHint;

  /// No description provided for @dailySetLimitLabel.
  ///
  /// In zh, this message translates to:
  /// **'{count, plural, =0{不限} other{{count} 组}}'**
  String dailySetLimitLabel(int count);

  /// No description provided for @parentSoundAllowed.
  ///
  /// In zh, this message translates to:
  /// **'允许播放音效'**
  String get parentSoundAllowed;

  /// No description provided for @parentSoundAllowedDesc.
  ///
  /// In zh, this message translates to:
  /// **'关掉后，练习和讲题里都不再有提示音，孩子自己的设置里音效一项会变灰；触感不受影响'**
  String get parentSoundAllowedDesc;

  /// No description provided for @parentChangePin.
  ///
  /// In zh, this message translates to:
  /// **'修改家长 PIN'**
  String get parentChangePin;

  /// No description provided for @parentClearData.
  ///
  /// In zh, this message translates to:
  /// **'清除本设备上的学习数据'**
  String get parentClearData;

  /// No description provided for @parentClearDataSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'错题、讲题记录、使用时长；保留档案和设置'**
  String get parentClearDataSubtitle;

  /// No description provided for @parentClearDataTitle.
  ///
  /// In zh, this message translates to:
  /// **'确定清除学习数据？'**
  String get parentClearDataTitle;

  /// No description provided for @parentClearDataMessage.
  ///
  /// In zh, this message translates to:
  /// **'错题本、讲题记录和使用时长都会被删除，无法恢复。'**
  String get parentClearDataMessage;

  /// No description provided for @parentClearDataConfirm.
  ///
  /// In zh, this message translates to:
  /// **'清除'**
  String get parentClearDataConfirm;

  /// No description provided for @parentDataCleared.
  ///
  /// In zh, this message translates to:
  /// **'学习数据已清除'**
  String get parentDataCleared;

  /// No description provided for @parentCloudClearPending.
  ///
  /// In zh, this message translates to:
  /// **'本机已清除，连接原学习账号后将同步清除云端记录'**
  String get parentCloudClearPending;

  /// No description provided for @pinEnterTitle.
  ///
  /// In zh, this message translates to:
  /// **'请家长输入 PIN'**
  String get pinEnterTitle;

  /// No description provided for @pinSetTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置 4 位家长 PIN'**
  String get pinSetTitle;

  /// No description provided for @pinConfirmTitle.
  ///
  /// In zh, this message translates to:
  /// **'再输入一次确认'**
  String get pinConfirmTitle;

  /// No description provided for @pinSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'家长模式可以查看学习报告、修改使用设置'**
  String get pinSubtitle;

  /// No description provided for @pinMismatch.
  ///
  /// In zh, this message translates to:
  /// **'两次输入不一致，请重新设置'**
  String get pinMismatch;

  /// No description provided for @pinWrong.
  ///
  /// In zh, this message translates to:
  /// **'PIN 不正确，还可以尝试 {remaining} 次'**
  String pinWrong(int remaining);

  /// No description provided for @pinLockedOut.
  ///
  /// In zh, this message translates to:
  /// **'错误次数太多，请 1 分钟后再试'**
  String get pinLockedOut;

  /// No description provided for @pinChanged.
  ///
  /// In zh, this message translates to:
  /// **'家长 PIN 已修改'**
  String get pinChanged;

  /// No description provided for @onboardingProgress.
  ///
  /// In zh, this message translates to:
  /// **'第 {step} 步，共 {total} 步'**
  String onboardingProgress(int step, int total);

  /// No description provided for @onboardingStart.
  ///
  /// In zh, this message translates to:
  /// **'开始'**
  String get onboardingStart;

  /// No description provided for @onboardingEnter.
  ///
  /// In zh, this message translates to:
  /// **'进入学习'**
  String get onboardingEnter;

  /// No description provided for @onboardingWelcomeTitle.
  ///
  /// In zh, this message translates to:
  /// **'你好，我是你的 AI 学习伙伴'**
  String get onboardingWelcomeTitle;

  /// No description provided for @onboardingWelcomeMessage.
  ///
  /// In zh, this message translates to:
  /// **'卡住的题拍给我。我不会直接给答案，但一定陪你一步步做出来。做错的题我会帮你记着，在快忘的时候提醒你复习。'**
  String get onboardingWelcomeMessage;

  /// No description provided for @onboardingProfileTitle.
  ///
  /// In zh, this message translates to:
  /// **'先认识一下你'**
  String get onboardingProfileTitle;

  /// No description provided for @onboardingNickname.
  ///
  /// In zh, this message translates to:
  /// **'姓名'**
  String get onboardingNickname;

  /// No description provided for @studentClassName.
  ///
  /// In zh, this message translates to:
  /// **'班级'**
  String get studentClassName;

  /// No description provided for @studentClassHint.
  ///
  /// In zh, this message translates to:
  /// **'例如：3班'**
  String get studentClassHint;

  /// No description provided for @studentClassUnset.
  ///
  /// In zh, this message translates to:
  /// **'班级未设置'**
  String get studentClassUnset;

  /// No description provided for @studentAvatarTitle.
  ///
  /// In zh, this message translates to:
  /// **'选择头像'**
  String get studentAvatarTitle;

  /// No description provided for @studentAvatarBoyBlue.
  ///
  /// In zh, this message translates to:
  /// **'男生头像'**
  String get studentAvatarBoyBlue;

  /// No description provided for @studentAvatarGirlSage.
  ///
  /// In zh, this message translates to:
  /// **'女生头像'**
  String get studentAvatarGirlSage;

  /// No description provided for @onboardingGrade.
  ///
  /// In zh, this message translates to:
  /// **'年级'**
  String get onboardingGrade;

  /// No description provided for @onboardingTextbook.
  ///
  /// In zh, this message translates to:
  /// **'数学教材版本'**
  String get onboardingTextbook;

  /// No description provided for @onboardingParentTitle.
  ///
  /// In zh, this message translates to:
  /// **'请家长来完成这一步'**
  String get onboardingParentTitle;

  /// No description provided for @onboardingParentMessage.
  ///
  /// In zh, this message translates to:
  /// **'设置一个 4 位家长 PIN，用来进入家长模式查看学习报告、调整使用时长。'**
  String get onboardingParentMessage;

  /// No description provided for @onboardingPinDone.
  ///
  /// In zh, this message translates to:
  /// **'家长 PIN 已设置'**
  String get onboardingPinDone;

  /// No description provided for @onboardingConsent.
  ///
  /// In zh, this message translates to:
  /// **'我是孩子的家长或监护人，已阅读并同意《用户协议》《隐私政策》和《儿童个人信息保护规则》'**
  String get onboardingConsent;

  /// No description provided for @onboardingConsentDetail.
  ///
  /// In zh, this message translates to:
  /// **'14 岁以下儿童的个人信息，须经监护人同意后才能处理。'**
  String get onboardingConsentDetail;

  /// No description provided for @onboardingDoneTitle.
  ///
  /// In zh, this message translates to:
  /// **'准备好了！'**
  String get onboardingDoneTitle;

  /// No description provided for @onboardingDoneMessage.
  ///
  /// In zh, this message translates to:
  /// **'首页有一道示例题，先试试 AI 是怎么带你做题的吧。'**
  String get onboardingDoneMessage;

  /// No description provided for @defaultNickname.
  ///
  /// In zh, this message translates to:
  /// **'同学'**
  String get defaultNickname;

  /// No description provided for @settingsEyeCare.
  ///
  /// In zh, this message translates to:
  /// **'护眼与显示'**
  String get settingsEyeCare;

  /// No description provided for @settingsWarmFilter.
  ///
  /// In zh, this message translates to:
  /// **'暖色护眼'**
  String get settingsWarmFilter;

  /// No description provided for @settingsTextSize.
  ///
  /// In zh, this message translates to:
  /// **'字号'**
  String get settingsTextSize;

  /// No description provided for @settingsTextStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get settingsTextStandard;

  /// No description provided for @settingsTextLarge.
  ///
  /// In zh, this message translates to:
  /// **'大'**
  String get settingsTextLarge;

  /// No description provided for @settingsTextExtraLarge.
  ///
  /// In zh, this message translates to:
  /// **'特大'**
  String get settingsTextExtraLarge;

  /// No description provided for @settingsBreakReminder.
  ///
  /// In zh, this message translates to:
  /// **'休息提醒'**
  String get settingsBreakReminder;

  /// No description provided for @settingsSetByParent.
  ///
  /// In zh, this message translates to:
  /// **'由家长在家长模式中设置'**
  String get settingsSetByParent;

  /// No description provided for @settingsSoundAndPrivacy.
  ///
  /// In zh, this message translates to:
  /// **'声音与隐私'**
  String get settingsSoundAndPrivacy;

  /// No description provided for @settingsSound.
  ///
  /// In zh, this message translates to:
  /// **'音效'**
  String get settingsSound;

  /// No description provided for @settingsSoundParentOff.
  ///
  /// In zh, this message translates to:
  /// **'家长已关闭了声音'**
  String get settingsSoundParentOff;

  /// No description provided for @settingsSoundDesc.
  ///
  /// In zh, this message translates to:
  /// **'答题、做完一组时有轻轻的声音；晚上 9 点半到早上 7 点自动静音'**
  String get settingsSoundDesc;

  /// No description provided for @settingsSoundVolume.
  ///
  /// In zh, this message translates to:
  /// **'音量'**
  String get settingsSoundVolume;

  /// No description provided for @settingsSoundStandard.
  ///
  /// In zh, this message translates to:
  /// **'标准'**
  String get settingsSoundStandard;

  /// No description provided for @settingsSoundLight.
  ///
  /// In zh, this message translates to:
  /// **'轻'**
  String get settingsSoundLight;

  /// No description provided for @settingsHaptics.
  ///
  /// In zh, this message translates to:
  /// **'触感'**
  String get settingsHaptics;

  /// No description provided for @settingsSaveImages.
  ///
  /// In zh, this message translates to:
  /// **'把题目图片保存到错题本'**
  String get settingsSaveImages;

  /// No description provided for @settingsSaveImagesDesc.
  ///
  /// In zh, this message translates to:
  /// **'关闭后只保存识别出的文字'**
  String get settingsSaveImagesDesc;

  /// No description provided for @settingsParentVisibility.
  ///
  /// In zh, this message translates to:
  /// **'家长可以在家长模式中看到你的学习报告'**
  String get settingsParentVisibility;

  /// No description provided for @settingsEnterParent.
  ///
  /// In zh, this message translates to:
  /// **'进入家长模式'**
  String get settingsEnterParent;

  /// No description provided for @settingsAbout.
  ///
  /// In zh, this message translates to:
  /// **'关于'**
  String get settingsAbout;

  /// No description provided for @settingsVersion.
  ///
  /// In zh, this message translates to:
  /// **'版本'**
  String get settingsVersion;

  /// No description provided for @settingsAgreements.
  ///
  /// In zh, this message translates to:
  /// **'用户协议与隐私政策'**
  String get settingsAgreements;

  /// No description provided for @settingsEditProfile.
  ///
  /// In zh, this message translates to:
  /// **'修改档案'**
  String get settingsEditProfile;

  /// No description provided for @devTitle.
  ///
  /// In zh, this message translates to:
  /// **'开发者选项'**
  String get devTitle;

  /// No description provided for @devServiceMode.
  ///
  /// In zh, this message translates to:
  /// **'服务模式'**
  String get devServiceMode;

  /// No description provided for @devGateway.
  ///
  /// In zh, this message translates to:
  /// **'网关地址与令牌'**
  String get devGateway;

  /// No description provided for @learningService.
  ///
  /// In zh, this message translates to:
  /// **'学习服务'**
  String get learningService;

  /// No description provided for @learningServiceToken.
  ///
  /// In zh, this message translates to:
  /// **'学生访问令牌'**
  String get learningServiceToken;

  /// No description provided for @devGatewayAddress.
  ///
  /// In zh, this message translates to:
  /// **'网关地址'**
  String get devGatewayAddress;

  /// No description provided for @devGatewayToken.
  ///
  /// In zh, this message translates to:
  /// **'访问令牌'**
  String get devGatewayToken;

  /// No description provided for @devGatewayTokenHelper.
  ///
  /// In zh, this message translates to:
  /// **'网关开了令牌校验时必填；这是网关的访问令牌，不是模型密钥'**
  String get devGatewayTokenHelper;

  /// No description provided for @devGatewayTest.
  ///
  /// In zh, this message translates to:
  /// **'测试连接'**
  String get devGatewayTest;

  /// No description provided for @devGatewayDefault.
  ///
  /// In zh, this message translates to:
  /// **'恢复默认'**
  String get devGatewayDefault;

  /// No description provided for @devGatewayOk.
  ///
  /// In zh, this message translates to:
  /// **'连接成功'**
  String get devGatewayOk;

  /// No description provided for @devGatewayOkAs.
  ///
  /// In zh, this message translates to:
  /// **'连接成功：{client}'**
  String devGatewayOkAs(String client);

  /// No description provided for @devGatewayUnauthorized.
  ///
  /// In zh, this message translates to:
  /// **'连上了，但令牌不对，或者还没填'**
  String get devGatewayUnauthorized;

  /// No description provided for @devGatewayWrongRole.
  ///
  /// In zh, this message translates to:
  /// **'这是大屏令牌，请填写学生访问令牌'**
  String get devGatewayWrongRole;

  /// No description provided for @devGatewayUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上这个地址：检查地址、网络，以及网关有没有在运行'**
  String get devGatewayUnreachable;

  /// No description provided for @devModeMock.
  ///
  /// In zh, this message translates to:
  /// **'模拟'**
  String get devModeMock;

  /// No description provided for @devModeRemote.
  ///
  /// In zh, this message translates to:
  /// **'远程网关'**
  String get devModeRemote;

  /// No description provided for @devSeedDemo.
  ///
  /// In zh, this message translates to:
  /// **'重新填充示例数据'**
  String get devSeedDemo;

  /// No description provided for @devSeedDone.
  ///
  /// In zh, this message translates to:
  /// **'示例数据已填充'**
  String get devSeedDone;

  /// No description provided for @devLogs.
  ///
  /// In zh, this message translates to:
  /// **'查看日志'**
  String get devLogs;

  /// No description provided for @devReset.
  ///
  /// In zh, this message translates to:
  /// **'清空全部数据'**
  String get devReset;

  /// No description provided for @devResetDesc.
  ///
  /// In zh, this message translates to:
  /// **'包括档案和设置，回到首次使用状态'**
  String get devResetDesc;

  /// No description provided for @devBank.
  ///
  /// In zh, this message translates to:
  /// **'题库浏览'**
  String get devBank;

  /// No description provided for @devBankDesc.
  ///
  /// In zh, this message translates to:
  /// **'翻网关的题库，点一道题就开始讲题'**
  String get devBankDesc;

  /// No description provided for @devBankSearchHint.
  ///
  /// In zh, this message translates to:
  /// **'题号或关键词，例如 cmm-4215'**
  String get devBankSearchHint;

  /// No description provided for @devBankSearch.
  ///
  /// In zh, this message translates to:
  /// **'搜索'**
  String get devBankSearch;

  /// No description provided for @devBankFigureYes.
  ///
  /// In zh, this message translates to:
  /// **'有配图'**
  String get devBankFigureYes;

  /// No description provided for @devBankFigureNo.
  ///
  /// In zh, this message translates to:
  /// **'无配图'**
  String get devBankFigureNo;

  /// No description provided for @devBankTotal.
  ///
  /// In zh, this message translates to:
  /// **'共 {total} 道，已显示 {shown} 道'**
  String devBankTotal(int total, int shown);

  /// No description provided for @devBankFigureCount.
  ///
  /// In zh, this message translates to:
  /// **'{count} 张图'**
  String devBankFigureCount(int count);

  /// No description provided for @devBankMore.
  ///
  /// In zh, this message translates to:
  /// **'再加载 30 道'**
  String get devBankMore;

  /// No description provided for @devBankMoreFailed.
  ///
  /// In zh, this message translates to:
  /// **'加载失败，点一下重试'**
  String get devBankMoreFailed;

  /// No description provided for @devBankRandom.
  ///
  /// In zh, this message translates to:
  /// **'随机一道'**
  String get devBankRandom;

  /// No description provided for @devBankEmpty.
  ///
  /// In zh, this message translates to:
  /// **'没有符合条件的题'**
  String get devBankEmpty;

  /// No description provided for @devBankClosed.
  ///
  /// In zh, this message translates to:
  /// **'这个网关没有开放题库浏览（正式环境不开放）'**
  String get devBankClosed;

  /// No description provided for @problemTypeChoice.
  ///
  /// In zh, this message translates to:
  /// **'选择题'**
  String get problemTypeChoice;

  /// No description provided for @problemTypeFill.
  ///
  /// In zh, this message translates to:
  /// **'填空题'**
  String get problemTypeFill;

  /// No description provided for @problemTypeSolve.
  ///
  /// In zh, this message translates to:
  /// **'解答题'**
  String get problemTypeSolve;

  /// No description provided for @diagnosisTitle.
  ///
  /// In zh, this message translates to:
  /// **'知识诊断'**
  String get diagnosisTitle;

  /// No description provided for @diagnosisPoint1.
  ///
  /// In zh, this message translates to:
  /// **'20 分钟自适应测验，找出这一章的薄弱知识点'**
  String get diagnosisPoint1;

  /// No description provided for @diagnosisPoint2.
  ///
  /// In zh, this message translates to:
  /// **'顺着知识点之间的关系往前追，找到真正的漏洞'**
  String get diagnosisPoint2;

  /// No description provided for @diagnosisPoint3.
  ///
  /// In zh, this message translates to:
  /// **'给出补学顺序：先补哪里，再练哪里'**
  String get diagnosisPoint3;

  /// No description provided for @navPractice.
  ///
  /// In zh, this message translates to:
  /// **'练习'**
  String get navPractice;

  /// No description provided for @navGraph.
  ///
  /// In zh, this message translates to:
  /// **'图谱'**
  String get navGraph;

  /// No description provided for @practiceTitle.
  ///
  /// In zh, this message translates to:
  /// **'练习'**
  String get practiceTitle;

  /// No description provided for @practiceTabRecommend.
  ///
  /// In zh, this message translates to:
  /// **'为你推荐'**
  String get practiceTabRecommend;

  /// No description provided for @practiceTabChapters.
  ///
  /// In zh, this message translates to:
  /// **'按章节'**
  String get practiceTabChapters;

  /// No description provided for @practiceTabReview.
  ///
  /// In zh, this message translates to:
  /// **'错题复习'**
  String get practiceTabReview;

  /// No description provided for @practiceResumeTitle.
  ///
  /// In zh, this message translates to:
  /// **'继续上次的练习'**
  String get practiceResumeTitle;

  /// No description provided for @practiceResumeProgress.
  ///
  /// In zh, this message translates to:
  /// **'已经做了 {done} / {total} 题'**
  String practiceResumeProgress(int done, int total);

  /// No description provided for @practiceResumeAction.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get practiceResumeAction;

  /// No description provided for @practiceResumeDiscard.
  ///
  /// In zh, this message translates to:
  /// **'放弃这一组'**
  String get practiceResumeDiscard;

  /// No description provided for @practiceKindMixed.
  ///
  /// In zh, this message translates to:
  /// **'为你精选'**
  String get practiceKindMixed;

  /// No description provided for @practiceKindChallenge.
  ///
  /// In zh, this message translates to:
  /// **'挑战一下'**
  String get practiceKindChallenge;

  /// No description provided for @practiceKindChapter.
  ///
  /// In zh, this message translates to:
  /// **'章节练习'**
  String get practiceKindChapter;

  /// No description provided for @practiceKindDiagnostic.
  ///
  /// In zh, this message translates to:
  /// **'摸底小测'**
  String get practiceKindDiagnostic;

  /// No description provided for @practiceKindDiagnosis.
  ///
  /// In zh, this message translates to:
  /// **'针对误解'**
  String get practiceKindDiagnosis;

  /// No description provided for @practiceCardMeta.
  ///
  /// In zh, this message translates to:
  /// **'{count} 题 · 约 {minutes} 分钟'**
  String practiceCardMeta(int count, int minutes);

  /// No description provided for @practicePredicted.
  ///
  /// In zh, this message translates to:
  /// **'预计答对率 {percent}%'**
  String practicePredicted(int percent);

  /// No description provided for @practiceStart.
  ///
  /// In zh, this message translates to:
  /// **'开始'**
  String get practiceStart;

  /// No description provided for @practiceReroll.
  ///
  /// In zh, this message translates to:
  /// **'换一组'**
  String get practiceReroll;

  /// No description provided for @practiceQuotaTitle.
  ///
  /// In zh, this message translates to:
  /// **'今天约定的 {limit} 组练习都做完了'**
  String practiceQuotaTitle(int limit);

  /// No description provided for @practiceQuotaBody.
  ///
  /// In zh, this message translates to:
  /// **'休息一下，让眼睛放松放松。错题复习不受限制，到期的错题随时可以复习。'**
  String get practiceQuotaBody;

  /// No description provided for @practiceQuotaReachedToast.
  ///
  /// In zh, this message translates to:
  /// **'今天约定的练习都做完了，明天再来吧'**
  String get practiceQuotaReachedToast;

  /// No description provided for @practiceRerollLimit.
  ///
  /// In zh, this message translates to:
  /// **'今天换得够多了，先练这一组吧'**
  String get practiceRerollLimit;

  /// No description provided for @practiceDiagnosticTitle.
  ///
  /// In zh, this message translates to:
  /// **'先做一组 {count} 题的小测'**
  String practiceDiagnosticTitle(int count);

  /// No description provided for @practiceDiagnosticMessage.
  ///
  /// In zh, this message translates to:
  /// **'AI 还不了解你。做完这一组，才知道从哪里开始最合适。'**
  String get practiceDiagnosticMessage;

  /// No description provided for @practiceEmptyTitle.
  ///
  /// In zh, this message translates to:
  /// **'暂时没有可推荐的题'**
  String get practiceEmptyTitle;

  /// No description provided for @practiceEmptyMessage.
  ///
  /// In zh, this message translates to:
  /// **'这一部分的题都做过了。去「按章节」里选别的知识点练吧。'**
  String get practiceEmptyMessage;

  /// No description provided for @practiceReviewCardTitle.
  ///
  /// In zh, this message translates to:
  /// **'错题复习'**
  String get practiceReviewCardTitle;

  /// No description provided for @practiceReviewCardMessage.
  ///
  /// In zh, this message translates to:
  /// **'今天有 {count} 道错题到了复习的时间'**
  String practiceReviewCardMessage(int count);

  /// No description provided for @practiceWhy.
  ///
  /// In zh, this message translates to:
  /// **'为什么推荐这一组'**
  String get practiceWhy;

  /// No description provided for @planReasonWeak.
  ///
  /// In zh, this message translates to:
  /// **'「{kp}」目前掌握约 {mastery}%，最需要巩固'**
  String planReasonWeak(String kp, int mastery);

  /// No description provided for @planReasonWeakNoPercent.
  ///
  /// In zh, this message translates to:
  /// **'「{kp}」最需要巩固'**
  String planReasonWeakNoPercent(String kp);

  /// No description provided for @planReasonPrerequisite.
  ///
  /// In zh, this message translates to:
  /// **'先补「{kp}」（{mastery}%）：它是「{other}」（{otherMastery}%）的基础'**
  String planReasonPrerequisite(
    String kp,
    int mastery,
    String other,
    int otherMastery,
  );

  /// No description provided for @planReasonPrerequisiteShort.
  ///
  /// In zh, this message translates to:
  /// **'先补「{kp}」：它是「{other}」的基础'**
  String planReasonPrerequisiteShort(String kp, String other);

  /// No description provided for @planReasonProbe.
  ///
  /// In zh, this message translates to:
  /// **'「{kp}」还没练过，先摸个底'**
  String planReasonProbe(String kp);

  /// No description provided for @planReasonReview.
  ///
  /// In zh, this message translates to:
  /// **'「{kp}」该复习了'**
  String planReasonReview(String kp);

  /// No description provided for @planReasonChallenge.
  ///
  /// In zh, this message translates to:
  /// **'「{kp}」已经很稳（{mastery}%），来点难的'**
  String planReasonChallenge(String kp, int mastery);

  /// No description provided for @planReasonChallengeNoPercent.
  ///
  /// In zh, this message translates to:
  /// **'「{kp}」已经很稳，来点难的'**
  String planReasonChallengeNoPercent(String kp);

  /// No description provided for @planReasonDiagnostic.
  ///
  /// In zh, this message translates to:
  /// **'从小测开始，了解你的基础'**
  String get planReasonDiagnostic;

  /// No description provided for @planReasonSkill.
  ///
  /// In zh, this message translates to:
  /// **'专门练「{skill}」，它在「{kp}」这一章'**
  String planReasonSkill(String skill, String kp);

  /// No description provided for @planReasonConfirm.
  ///
  /// In zh, this message translates to:
  /// **'「{skill}」剩下的题对你都不难了，做一道难的确认一下'**
  String planReasonConfirm(String skill);

  /// No description provided for @practiceStopMastered.
  ///
  /// In zh, this message translates to:
  /// **'这个细则有把握了，这一组提前结束'**
  String get practiceStopMastered;

  /// No description provided for @practiceStopSpinning.
  ///
  /// In zh, this message translates to:
  /// **'这个细则练了不少还没上去，先看看讲解，过几天再练'**
  String get practiceStopSpinning;

  /// No description provided for @practiceStopTooHard.
  ///
  /// In zh, this message translates to:
  /// **'剩下的题对你还偏难，先看看讲解再练'**
  String get practiceStopTooHard;

  /// No description provided for @practiceStopExhausted.
  ///
  /// In zh, this message translates to:
  /// **'这个细则的题都做过了'**
  String get practiceStopExhausted;

  /// No description provided for @practiceStopOffline.
  ///
  /// In zh, this message translates to:
  /// **'下一题没取到，这一组先到这里'**
  String get practiceStopOffline;

  /// No description provided for @planReasonDiagnosis.
  ///
  /// In zh, this message translates to:
  /// **'上次讲题发现：{text}'**
  String planReasonDiagnosis(String text);

  /// No description provided for @practiceProgress.
  ///
  /// In zh, this message translates to:
  /// **'第 {current} / {total} 题'**
  String practiceProgress(int current, int total);

  /// No description provided for @practiceCheck.
  ///
  /// In zh, this message translates to:
  /// **'检查'**
  String get practiceCheck;

  /// No description provided for @practiceSelectAnswer.
  ///
  /// In zh, this message translates to:
  /// **'选择一个答案'**
  String get practiceSelectAnswer;

  /// No description provided for @practiceSelectedReady.
  ///
  /// In zh, this message translates to:
  /// **'选好了，检查一下吧'**
  String get practiceSelectedReady;

  /// No description provided for @practiceAnswerLocked.
  ///
  /// In zh, this message translates to:
  /// **'看看这道题的结果'**
  String get practiceAnswerLocked;

  /// No description provided for @practiceSessionComplete.
  ///
  /// In zh, this message translates to:
  /// **'这一组完成了'**
  String get practiceSessionComplete;

  /// No description provided for @practiceQuestionResults.
  ///
  /// In zh, this message translates to:
  /// **'每一道题的收获'**
  String get practiceQuestionResults;

  /// No description provided for @practiceOutcomeIndependent.
  ///
  /// In zh, this message translates to:
  /// **'独立答对'**
  String get practiceOutcomeIndependent;

  /// No description provided for @practiceOutcomeHelped.
  ///
  /// In zh, this message translates to:
  /// **'带提示答对'**
  String get practiceOutcomeHelped;

  /// No description provided for @practiceOutcomeTutored.
  ///
  /// In zh, this message translates to:
  /// **'AI 带着完成'**
  String get practiceOutcomeTutored;

  /// No description provided for @practiceOutcomeWrong.
  ///
  /// In zh, this message translates to:
  /// **'需要再巩固'**
  String get practiceOutcomeWrong;

  /// No description provided for @practiceOutcomeSkipped.
  ///
  /// In zh, this message translates to:
  /// **'暂时跳过'**
  String get practiceOutcomeSkipped;

  /// No description provided for @practiceContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续'**
  String get practiceContinue;

  /// No description provided for @practiceSeeSummary.
  ///
  /// In zh, this message translates to:
  /// **'看小结'**
  String get practiceSeeSummary;

  /// No description provided for @practiceNeedChoice.
  ///
  /// In zh, this message translates to:
  /// **'先选一个答案'**
  String get practiceNeedChoice;

  /// No description provided for @practiceNeedAnswer.
  ///
  /// In zh, this message translates to:
  /// **'先写下答案'**
  String get practiceNeedAnswer;

  /// No description provided for @practiceAnswerHint.
  ///
  /// In zh, this message translates to:
  /// **'写下你的答案，例如 -3、1/2、2√3'**
  String get practiceAnswerHint;

  /// No description provided for @practiceNotSure.
  ///
  /// In zh, this message translates to:
  /// **'我不会'**
  String get practiceNotSure;

  /// No description provided for @practiceHintGive.
  ///
  /// In zh, this message translates to:
  /// **'给我一个提示'**
  String get practiceHintGive;

  /// No description provided for @practiceHintGiveDesc.
  ///
  /// In zh, this message translates to:
  /// **'只指方向，不告诉你答案'**
  String get practiceHintGiveDesc;

  /// No description provided for @practiceHintMore.
  ///
  /// In zh, this message translates to:
  /// **'再给一点提示'**
  String get practiceHintMore;

  /// No description provided for @practiceHintMoreDesc.
  ///
  /// In zh, this message translates to:
  /// **'点出关键的一步'**
  String get practiceHintMoreDesc;

  /// No description provided for @practiceHintLabel.
  ///
  /// In zh, this message translates to:
  /// **'提示 L{level}'**
  String practiceHintLabel(int level);

  /// No description provided for @practiceHintLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在想提示…'**
  String get practiceHintLoading;

  /// No description provided for @practiceHintFailed.
  ///
  /// In zh, this message translates to:
  /// **'没连上，提示取不到，再试一次'**
  String get practiceHintFailed;

  /// No description provided for @practiceAskAi.
  ///
  /// In zh, this message translates to:
  /// **'AI 带我做这题'**
  String get practiceAskAi;

  /// No description provided for @practiceAskAiCompact.
  ///
  /// In zh, this message translates to:
  /// **'AI 帮我理解'**
  String get practiceAskAiCompact;

  /// No description provided for @practiceSavedMistakeShort.
  ///
  /// In zh, this message translates to:
  /// **'已加入错题本'**
  String get practiceSavedMistakeShort;

  /// No description provided for @practiceSkip.
  ///
  /// In zh, this message translates to:
  /// **'跳过这题'**
  String get practiceSkip;

  /// No description provided for @practiceSkipHint.
  ///
  /// In zh, this message translates to:
  /// **'题目显示不对，或者暂时不想做，可以跳过（不影响掌握度）'**
  String get practiceSkipHint;

  /// No description provided for @practiceCorrectTitle.
  ///
  /// In zh, this message translates to:
  /// **'答对了'**
  String get practiceCorrectTitle;

  /// No description provided for @practiceCorrectBody.
  ///
  /// In zh, this message translates to:
  /// **'你自己想出来的，一个提示都没用'**
  String get practiceCorrectBody;

  /// No description provided for @practiceCorrectWithHintBody.
  ///
  /// In zh, this message translates to:
  /// **'用提示做出来的，下次试试不用提示'**
  String get practiceCorrectWithHintBody;

  /// No description provided for @practiceWrongTitle.
  ///
  /// In zh, this message translates to:
  /// **'还差一点'**
  String get practiceWrongTitle;

  /// No description provided for @practiceWrongBody.
  ///
  /// In zh, this message translates to:
  /// **'看看正确答案，再想想哪一步出了偏差'**
  String get practiceWrongBody;

  /// No description provided for @practiceCorrectAnswer.
  ///
  /// In zh, this message translates to:
  /// **'正确答案'**
  String get practiceCorrectAnswer;

  /// No description provided for @practiceViewSolution.
  ///
  /// In zh, this message translates to:
  /// **'看完整解析'**
  String get practiceViewSolution;

  /// No description provided for @practiceSolutionTitle.
  ///
  /// In zh, this message translates to:
  /// **'解析'**
  String get practiceSolutionTitle;

  /// No description provided for @practiceAddedToMistakes.
  ///
  /// In zh, this message translates to:
  /// **'已加入错题本，明天开始复习'**
  String get practiceAddedToMistakes;

  /// No description provided for @practiceExitTitle.
  ///
  /// In zh, this message translates to:
  /// **'现在退出吗？'**
  String get practiceExitTitle;

  /// No description provided for @practiceExitMessage.
  ///
  /// In zh, this message translates to:
  /// **'已经做完的题会保留，下次可以接着做。'**
  String get practiceExitMessage;

  /// No description provided for @practiceExitConfirm.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get practiceExitConfirm;

  /// No description provided for @practiceExitStay.
  ///
  /// In zh, this message translates to:
  /// **'继续做题'**
  String get practiceExitStay;

  /// No description provided for @practiceLoading.
  ///
  /// In zh, this message translates to:
  /// **'正在准备题目…'**
  String get practiceLoading;

  /// No description provided for @practiceCheckFailed.
  ///
  /// In zh, this message translates to:
  /// **'没连上，再点一次「检查」'**
  String get practiceCheckFailed;

  /// No description provided for @practiceStruggleTitle.
  ///
  /// In zh, this message translates to:
  /// **'这一块先放一放'**
  String get practiceStruggleTitle;

  /// No description provided for @practiceStruggleMessage.
  ///
  /// In zh, this message translates to:
  /// **'连着几题都不顺，我们去看看前面的基础吧。'**
  String get practiceStruggleMessage;

  /// No description provided for @practiceStruggleAction.
  ///
  /// In zh, this message translates to:
  /// **'去补基础'**
  String get practiceStruggleAction;

  /// No description provided for @practiceResultTitle.
  ///
  /// In zh, this message translates to:
  /// **'做对了 {correct} / {total} 题'**
  String practiceResultTitle(int correct, int total);

  /// No description provided for @practiceResultPerfect.
  ///
  /// In zh, this message translates to:
  /// **'{total} 题全部独立完成'**
  String practiceResultPerfect(int total);

  /// No description provided for @practiceResultSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'其中 {independent} 题独立完成 · 用时 {minutes} 分钟'**
  String practiceResultSubtitle(int independent, int minutes);

  /// No description provided for @practiceResultChanges.
  ///
  /// In zh, this message translates to:
  /// **'掌握度变化'**
  String get practiceResultChanges;

  /// No description provided for @practiceResultNew.
  ///
  /// In zh, this message translates to:
  /// **'新'**
  String get practiceResultNew;

  /// No description provided for @practiceResultStatusChange.
  ///
  /// In zh, this message translates to:
  /// **'{from} → {to}'**
  String practiceResultStatusChange(String from, String to);

  /// No description provided for @practiceResultWeakTitle.
  ///
  /// In zh, this message translates to:
  /// **'最需要加油的'**
  String get practiceResultWeakTitle;

  /// No description provided for @practiceResultWeakReason.
  ///
  /// In zh, this message translates to:
  /// **'这一组里这一章错了 {count} 题'**
  String practiceResultWeakReason(int count);

  /// No description provided for @practiceResultPracticeThis.
  ///
  /// In zh, this message translates to:
  /// **'练这个'**
  String get practiceResultPracticeThis;

  /// No description provided for @practiceResultAgain.
  ///
  /// In zh, this message translates to:
  /// **'再来一组'**
  String get practiceResultAgain;

  /// No description provided for @practiceResultGraph.
  ///
  /// In zh, this message translates to:
  /// **'看图谱'**
  String get practiceResultGraph;

  /// No description provided for @practiceResultDone.
  ///
  /// In zh, this message translates to:
  /// **'完成'**
  String get practiceResultDone;

  /// No description provided for @practiceResultMistakes.
  ///
  /// In zh, this message translates to:
  /// **'{count} 题已加入错题本，明天开始复习'**
  String practiceResultMistakes(int count);

  /// No description provided for @practiceRestSuggestion.
  ///
  /// In zh, this message translates to:
  /// **'连着练了好几组，休息一下，让眼睛放松放松'**
  String get practiceRestSuggestion;

  /// No description provided for @practiceNothingChanged.
  ///
  /// In zh, this message translates to:
  /// **'这一组没有计入掌握度的题'**
  String get practiceNothingChanged;

  /// No description provided for @kpStatusNotStarted.
  ///
  /// In zh, this message translates to:
  /// **'未学'**
  String get kpStatusNotStarted;

  /// No description provided for @kpStatusLearning.
  ///
  /// In zh, this message translates to:
  /// **'学习中'**
  String get kpStatusLearning;

  /// No description provided for @kpStatusSolid.
  ///
  /// In zh, this message translates to:
  /// **'有把握'**
  String get kpStatusSolid;

  /// No description provided for @kpStatusMastered.
  ///
  /// In zh, this message translates to:
  /// **'已掌握'**
  String get kpStatusMastered;

  /// No description provided for @kpStatusDueReview.
  ///
  /// In zh, this message translates to:
  /// **'该复习了'**
  String get kpStatusDueReview;

  /// No description provided for @kpStatusStuck.
  ///
  /// In zh, this message translates to:
  /// **'卡点'**
  String get kpStatusStuck;

  /// No description provided for @practiceChapterCount.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 道题'**
  String practiceChapterCount(int count);

  /// No description provided for @practiceChapterNoProblems.
  ///
  /// In zh, this message translates to:
  /// **'这一章的题还在准备中'**
  String get practiceChapterNoProblems;

  /// No description provided for @practiceSkillNoProblems.
  ///
  /// In zh, this message translates to:
  /// **'这个细则暂时没有专门的题，先给你这一章的题'**
  String get practiceSkillNoProblems;

  /// No description provided for @practiceSkillNow.
  ///
  /// In zh, this message translates to:
  /// **'练：{skill}'**
  String practiceSkillNow(String skill);

  /// No description provided for @practiceSkillResultAll.
  ///
  /// In zh, this message translates to:
  /// **'这一组 {count} 题都在练「{skill}」'**
  String practiceSkillResultAll(int count, String skill);

  /// No description provided for @practiceSkillResultPart.
  ///
  /// In zh, this message translates to:
  /// **'这一组 {matched} 题直接练「{skill}」，其余是这一章的题'**
  String practiceSkillResultPart(int matched, String skill);

  /// No description provided for @practiceKpPractice.
  ///
  /// In zh, this message translates to:
  /// **'练这一章'**
  String get practiceKpPractice;

  /// No description provided for @practiceKpPrerequisites.
  ///
  /// In zh, this message translates to:
  /// **'先要学会'**
  String get practiceKpPrerequisites;

  /// No description provided for @practiceKpAllProblems.
  ///
  /// In zh, this message translates to:
  /// **'这一章的全部题目'**
  String get practiceKpAllProblems;

  /// No description provided for @practiceKpFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get practiceKpFilterAll;

  /// No description provided for @practiceKpMasteryLabel.
  ///
  /// In zh, this message translates to:
  /// **'掌握度'**
  String get practiceKpMasteryLabel;

  /// No description provided for @practiceKpNotStarted.
  ///
  /// In zh, this message translates to:
  /// **'还没练过'**
  String get practiceKpNotStarted;

  /// No description provided for @practiceKpProblemTitle.
  ///
  /// In zh, this message translates to:
  /// **'第 {index} 题'**
  String practiceKpProblemTitle(int index);

  /// No description provided for @practiceKpFigure.
  ///
  /// In zh, this message translates to:
  /// **'带图'**
  String get practiceKpFigure;

  /// No description provided for @practiceKpLoadMore.
  ///
  /// In zh, this message translates to:
  /// **'再加载 {count} 道'**
  String practiceKpLoadMore(int count);

  /// No description provided for @practiceKpMistakes.
  ///
  /// In zh, this message translates to:
  /// **'这一章有 {count} 道错题在复习中'**
  String practiceKpMistakes(int count);

  /// No description provided for @practiceKpWeakPrerequisite.
  ///
  /// In zh, this message translates to:
  /// **'要学好这一章，先补「{kp}」'**
  String practiceKpWeakPrerequisite(String kp);

  /// No description provided for @practiceKpPracticeOne.
  ///
  /// In zh, this message translates to:
  /// **'做这一题'**
  String get practiceKpPracticeOne;

  /// No description provided for @practiceTermUp.
  ///
  /// In zh, this message translates to:
  /// **'上册'**
  String get practiceTermUp;

  /// No description provided for @practiceTermDown.
  ///
  /// In zh, this message translates to:
  /// **'下册'**
  String get practiceTermDown;

  /// No description provided for @practiceByTextbook.
  ///
  /// In zh, this message translates to:
  /// **'按教材目录'**
  String get practiceByTextbook;

  /// No description provided for @textbookTitle.
  ///
  /// In zh, this message translates to:
  /// **'按教材目录看'**
  String get textbookTitle;

  /// No description provided for @textbookDraftNotice.
  ///
  /// In zh, this message translates to:
  /// **'目录是整理的草稿，章节对应的知识点没有经过教研审核'**
  String get textbookDraftNotice;

  /// No description provided for @textbookOnlyPep.
  ///
  /// In zh, this message translates to:
  /// **'目前只有人教版的目录，先按人教版显示'**
  String get textbookOnlyPep;

  /// No description provided for @textbookVersionLegacy.
  ///
  /// In zh, this message translates to:
  /// **'旧版'**
  String get textbookVersionLegacy;

  /// No description provided for @textbookVersionRevised.
  ///
  /// In zh, this message translates to:
  /// **'2024 新版'**
  String get textbookVersionRevised;

  /// No description provided for @textbookVolumeVerified.
  ///
  /// In zh, this message translates to:
  /// **'已对照出版社目录'**
  String get textbookVolumeVerified;

  /// No description provided for @textbookVolumeUnverified.
  ///
  /// In zh, this message translates to:
  /// **'来自第三方目录，未核对'**
  String get textbookVolumeUnverified;

  /// No description provided for @textbookChapterTitle.
  ///
  /// In zh, this message translates to:
  /// **'第 {no} 章  {name}'**
  String textbookChapterTitle(int no, String name);

  /// No description provided for @textbookChapterKps.
  ///
  /// In zh, this message translates to:
  /// **'整章涉及的知识点'**
  String get textbookChapterKps;

  /// No description provided for @textbookSectionTitle.
  ///
  /// In zh, this message translates to:
  /// **'{no}  {name}'**
  String textbookSectionTitle(String no, String name);

  /// No description provided for @textbookEmptyVolume.
  ///
  /// In zh, this message translates to:
  /// **'这一册还没有目录'**
  String get textbookEmptyVolume;

  /// No description provided for @graphTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 知识图谱'**
  String get graphTitle;

  /// No description provided for @graphMasteryValueLabel.
  ///
  /// In zh, this message translates to:
  /// **'掌握程度'**
  String get graphMasteryValueLabel;

  /// No description provided for @graphChapterMasteryValueLabel.
  ///
  /// In zh, this message translates to:
  /// **'所在章掌握度'**
  String get graphChapterMasteryValueLabel;

  /// No description provided for @graphUntested.
  ///
  /// In zh, this message translates to:
  /// **'未测试'**
  String get graphUntested;

  /// No description provided for @graphUntestedChapters.
  ///
  /// In zh, this message translates to:
  /// **'未测试图谱'**
  String get graphUntestedChapters;

  /// No description provided for @graphMasteredOfAll.
  ///
  /// In zh, this message translates to:
  /// **'已掌握 / 全部图谱'**
  String get graphMasteredOfAll;

  /// No description provided for @graphSkillMasteryScope.
  ///
  /// In zh, this message translates to:
  /// **'按所在章「{name}」的作答评估，细则暂无独立掌握度。'**
  String graphSkillMasteryScope(String name);

  /// No description provided for @graphKnowledgeDetails.
  ///
  /// In zh, this message translates to:
  /// **'知识详情'**
  String get graphKnowledgeDetails;

  /// No description provided for @graphModeMap.
  ///
  /// In zh, this message translates to:
  /// **'地图'**
  String get graphModeMap;

  /// No description provided for @graphViewSelect.
  ///
  /// In zh, this message translates to:
  /// **'显示方式'**
  String get graphViewSelect;

  /// No description provided for @graphGradeSelect.
  ///
  /// In zh, this message translates to:
  /// **'年级'**
  String get graphGradeSelect;

  /// No description provided for @graphModeList.
  ///
  /// In zh, this message translates to:
  /// **'列表'**
  String get graphModeList;

  /// No description provided for @graphFilterAll.
  ///
  /// In zh, this message translates to:
  /// **'全部'**
  String get graphFilterAll;

  /// No description provided for @graphFilterWeak.
  ///
  /// In zh, this message translates to:
  /// **'薄弱点'**
  String get graphFilterWeak;

  /// No description provided for @graphFindBlocker.
  ///
  /// In zh, this message translates to:
  /// **'找卡点'**
  String get graphFindBlocker;

  /// No description provided for @graphLegend.
  ///
  /// In zh, this message translates to:
  /// **'图例'**
  String get graphLegend;

  /// No description provided for @graphBlockerFound.
  ///
  /// In zh, this message translates to:
  /// **'找到了：「{kp}」是拖后腿的地方，先从它补起'**
  String graphBlockerFound(String kp);

  /// No description provided for @graphBlockerNone.
  ///
  /// In zh, this message translates to:
  /// **'没有发现明显的卡点，继续保持'**
  String get graphBlockerNone;

  /// No description provided for @graphColdStartTitle.
  ///
  /// In zh, this message translates to:
  /// **'做一组 6 题的小测，点亮你的图谱'**
  String get graphColdStartTitle;

  /// No description provided for @graphColdStartAction.
  ///
  /// In zh, this message translates to:
  /// **'开始小测'**
  String get graphColdStartAction;

  /// No description provided for @graphSummary.
  ///
  /// In zh, this message translates to:
  /// **'已掌握 {mastered} · 有把握 {solid} · 学习中 {learning}'**
  String graphSummary(int mastered, int solid, int learning);

  /// No description provided for @graphPanelWhy.
  ///
  /// In zh, this message translates to:
  /// **'为什么'**
  String get graphPanelWhy;

  /// No description provided for @graphPanelRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近 5 次'**
  String get graphPanelRecent;

  /// No description provided for @graphPanelPrerequisites.
  ///
  /// In zh, this message translates to:
  /// **'前置知识'**
  String get graphPanelPrerequisites;

  /// No description provided for @graphPanelSuccessors.
  ///
  /// In zh, this message translates to:
  /// **'学了它之后能学'**
  String get graphPanelSuccessors;

  /// No description provided for @graphPanelPractice.
  ///
  /// In zh, this message translates to:
  /// **'练这个'**
  String get graphPanelPractice;

  /// No description provided for @graphPanelPracticeFirst.
  ///
  /// In zh, this message translates to:
  /// **'先补「{kp}」'**
  String graphPanelPracticeFirst(String kp);

  /// No description provided for @graphPanelOpenChapter.
  ///
  /// In zh, this message translates to:
  /// **'看这一章的题'**
  String get graphPanelOpenChapter;

  /// No description provided for @graphPanelFirstHere.
  ///
  /// In zh, this message translates to:
  /// **'先补这个'**
  String get graphPanelFirstHere;

  /// No description provided for @graphSkillsTitle.
  ///
  /// In zh, this message translates to:
  /// **'本章的知识点（{count}）'**
  String graphSkillsTitle(int count);

  /// No description provided for @graphSkillPitfalls.
  ///
  /// In zh, this message translates to:
  /// **'易错：{text}'**
  String graphSkillPitfalls(String text);

  /// No description provided for @graphSkillExample.
  ///
  /// In zh, this message translates to:
  /// **'例：{text}'**
  String graphSkillExample(String text);

  /// No description provided for @graphSkillRequires.
  ///
  /// In zh, this message translates to:
  /// **'先学：{names}'**
  String graphSkillRequires(String names);

  /// No description provided for @graphSkillConfused.
  ///
  /// In zh, this message translates to:
  /// **'易混：{names}'**
  String graphSkillConfused(String names);

  /// No description provided for @graphPreviousTopic.
  ///
  /// In zh, this message translates to:
  /// **'上一个知识点'**
  String get graphPreviousTopic;

  /// No description provided for @graphNextTopic.
  ///
  /// In zh, this message translates to:
  /// **'下一个知识点'**
  String get graphNextTopic;

  /// No description provided for @graphLocalScope.
  ///
  /// In zh, this message translates to:
  /// **'{name} · {count} 个细则'**
  String graphLocalScope(String name, int count);

  /// No description provided for @graphLocalPrerequisites.
  ///
  /// In zh, this message translates to:
  /// **'先要会'**
  String get graphLocalPrerequisites;

  /// No description provided for @graphSkillWithChapter.
  ///
  /// In zh, this message translates to:
  /// **'{name} · {chapter}'**
  String graphSkillWithChapter(String name, String chapter);

  /// No description provided for @graphBackTo.
  ///
  /// In zh, this message translates to:
  /// **'返回 {name}'**
  String graphBackTo(String name);

  /// No description provided for @graphAfterThis.
  ///
  /// In zh, this message translates to:
  /// **'学完之后'**
  String get graphAfterThis;

  /// No description provided for @graphAfterMore.
  ///
  /// In zh, this message translates to:
  /// **'+{count}'**
  String graphAfterMore(int count);

  /// No description provided for @graphExpandSkills.
  ///
  /// In zh, this message translates to:
  /// **'展开细则'**
  String get graphExpandSkills;

  /// No description provided for @graphSkillLegend.
  ///
  /// In zh, this message translates to:
  /// **'细则颜色表示所在章的整体状态，细则暂无独立作答证据。'**
  String get graphSkillLegend;

  /// No description provided for @graphSkillSemantics.
  ///
  /// In zh, this message translates to:
  /// **'{name}，暂无独立作答证据，所在章：{kp}'**
  String graphSkillSemantics(String name, String kp);

  /// No description provided for @graphSkillSectionPitfalls.
  ///
  /// In zh, this message translates to:
  /// **'常见易错'**
  String get graphSkillSectionPitfalls;

  /// No description provided for @graphSkillSectionExamples.
  ///
  /// In zh, this message translates to:
  /// **'例子'**
  String get graphSkillSectionExamples;

  /// No description provided for @graphSkillSectionRequires.
  ///
  /// In zh, this message translates to:
  /// **'先学'**
  String get graphSkillSectionRequires;

  /// No description provided for @graphSkillSectionRequiredBy.
  ///
  /// In zh, this message translates to:
  /// **'学了它之后能学'**
  String get graphSkillSectionRequiredBy;

  /// No description provided for @graphSkillSectionConfused.
  ///
  /// In zh, this message translates to:
  /// **'容易混淆'**
  String get graphSkillSectionConfused;

  /// No description provided for @graphSkillChapter.
  ///
  /// In zh, this message translates to:
  /// **'所在章：{kp}'**
  String graphSkillChapter(String kp);

  /// No description provided for @graphSkillPractice.
  ///
  /// In zh, this message translates to:
  /// **'练这个细则'**
  String get graphSkillPractice;

  /// No description provided for @graphSkillPracticeChapter.
  ///
  /// In zh, this message translates to:
  /// **'练这一章'**
  String get graphSkillPracticeChapter;

  /// No description provided for @graphWhyNotStarted.
  ///
  /// In zh, this message translates to:
  /// **'还没练过，做一组题就知道了'**
  String get graphWhyNotStarted;

  /// No description provided for @graphWhyLearning.
  ///
  /// In zh, this message translates to:
  /// **'练了 {total} 次里答错 {wrong} 次，还在巩固'**
  String graphWhyLearning(Object total, Object wrong);

  /// No description provided for @graphWhyLearningWeak.
  ///
  /// In zh, this message translates to:
  /// **'还在巩固；前置「{kp}」只有 {percent}%，先补它更快'**
  String graphWhyLearningWeak(String kp, int percent);

  /// No description provided for @graphWhySolid.
  ///
  /// In zh, this message translates to:
  /// **'最近 {total} 次里答错 {wrong} 次，比较稳'**
  String graphWhySolid(int total, int wrong);

  /// No description provided for @graphWhySolidClean.
  ///
  /// In zh, this message translates to:
  /// **'最近 {total} 次都独立做对'**
  String graphWhySolidClean(Object total);

  /// No description provided for @graphWhyMastered.
  ///
  /// In zh, this message translates to:
  /// **'隔了 30 天还能做对，真正掌握了'**
  String get graphWhyMastered;

  /// No description provided for @graphWhyDue.
  ///
  /// In zh, this message translates to:
  /// **'已经有把握，但到了复习的时间，隔久了会忘'**
  String get graphWhyDue;

  /// No description provided for @graphWhyStuck.
  ///
  /// In zh, this message translates to:
  /// **'最近 {total} 次错了 {wrong} 次；前置「{kp}」只有 {percent}%'**
  String graphWhyStuck(int total, int wrong, String kp, int percent);

  /// No description provided for @graphWhyStuckNoPrereq.
  ///
  /// In zh, this message translates to:
  /// **'最近 {total} 次错了 {wrong} 次，换个方法再看看这一章'**
  String graphWhyStuckNoPrereq(int total, int wrong);

  /// No description provided for @graphNodeLabel.
  ///
  /// In zh, this message translates to:
  /// **'{name}，{status}，掌握度 {percent}%'**
  String graphNodeLabel(String name, String status, int percent);

  /// No description provided for @graphNodeLabelNew.
  ///
  /// In zh, this message translates to:
  /// **'{name}，{status}'**
  String graphNodeLabelNew(String name, String status);

  /// No description provided for @graphEmptyHint.
  ///
  /// In zh, this message translates to:
  /// **'点任何一个知识点，看它的前置和后续'**
  String get graphEmptyHint;

  /// No description provided for @graphGradeColumn.
  ///
  /// In zh, this message translates to:
  /// **'{grade}{term}'**
  String graphGradeColumn(String grade, String term);

  /// No description provided for @homeNextStepTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 推荐'**
  String get homeNextStepTitle;

  /// No description provided for @homeGraphTitle.
  ///
  /// In zh, this message translates to:
  /// **'我的知识点'**
  String get homeGraphTitle;

  /// No description provided for @homeGraphAction.
  ///
  /// In zh, this message translates to:
  /// **'看图谱'**
  String get homeGraphAction;

  /// No description provided for @homeGraphCounts.
  ///
  /// In zh, this message translates to:
  /// **'已掌握 {mastered}\n未掌握 {notMastered}'**
  String homeGraphCounts(int mastered, int notMastered);

  /// No description provided for @homeGraphCold.
  ///
  /// In zh, this message translates to:
  /// **'小测后点亮图谱'**
  String get homeGraphCold;

  /// No description provided for @homeGraphSummary.
  ///
  /// In zh, this message translates to:
  /// **'已掌握 {mastered} · 有把握 {solid} · 学习中 {learning}'**
  String homeGraphSummary(int mastered, int solid, int learning);

  /// No description provided for @homeStuckHint.
  ///
  /// In zh, this message translates to:
  /// **'{count} 个知识点卡住了，去图谱里找找原因'**
  String homeStuckHint(int count);

  /// No description provided for @practiceChaptersBlockTitle.
  ///
  /// In zh, this message translates to:
  /// **'按章节练'**
  String get practiceChaptersBlockTitle;

  /// No description provided for @practiceChaptersBlockBody.
  ///
  /// In zh, this message translates to:
  /// **'按课本章节练习'**
  String get practiceChaptersBlockBody;

  /// No description provided for @hubWeeklySummary.
  ///
  /// In zh, this message translates to:
  /// **'讲完 {sessions} 道 · 独立完成 {independent} 道'**
  String hubWeeklySummary(int sessions, int independent);

  /// No description provided for @hubWeeklyMastered.
  ///
  /// In zh, this message translates to:
  /// **'新掌握 {count} 道'**
  String hubWeeklyMastered(int count);

  /// No description provided for @mistakesHubAll.
  ///
  /// In zh, this message translates to:
  /// **'全部错题'**
  String get mistakesHubAll;

  /// No description provided for @mistakesHubTotal.
  ///
  /// In zh, this message translates to:
  /// **'共 {count} 道 · 本周新增 {added} 道'**
  String mistakesHubTotal(int count, int added);

  /// No description provided for @mistakesHubByKnowledge.
  ///
  /// In zh, this message translates to:
  /// **'按知识点'**
  String get mistakesHubByKnowledge;

  /// No description provided for @mistakesHubByCause.
  ///
  /// In zh, this message translates to:
  /// **'按错因'**
  String get mistakesHubByCause;

  /// No description provided for @mistakesHubMasteredBody.
  ///
  /// In zh, this message translates to:
  /// **'{count} 道已经真正掌握'**
  String mistakesHubMasteredBody(int count);

  /// No description provided for @mistakesHubRecent.
  ///
  /// In zh, this message translates to:
  /// **'最近错题'**
  String get mistakesHubRecent;

  /// No description provided for @mistakesHubRow.
  ///
  /// In zh, this message translates to:
  /// **'{name} · {count} 道'**
  String mistakesHubRow(String name, int count);

  /// No description provided for @meHubSettingsTitle.
  ///
  /// In zh, this message translates to:
  /// **'设置'**
  String get meHubSettingsTitle;

  /// No description provided for @meHubSettingsBody.
  ///
  /// In zh, this message translates to:
  /// **'显示、声音与隐私'**
  String get meHubSettingsBody;

  /// No description provided for @meHubParentBody.
  ///
  /// In zh, this message translates to:
  /// **'学习报告与每日限制'**
  String get meHubParentBody;

  /// No description provided for @meHubAboutBody.
  ///
  /// In zh, this message translates to:
  /// **'版本 {version}'**
  String meHubAboutBody(String version);

  /// No description provided for @meHubDevBody.
  ///
  /// In zh, this message translates to:
  /// **'服务与题库'**
  String get meHubDevBody;

  /// No description provided for @hubDiagnosticTitle.
  ///
  /// In zh, this message translates to:
  /// **'摸底小测'**
  String get hubDiagnosticTitle;

  /// No description provided for @hubQuotaBody.
  ///
  /// In zh, this message translates to:
  /// **'休息一下吧，到期错题仍可复习'**
  String get hubQuotaBody;

  /// No description provided for @hubDueLabel.
  ///
  /// In zh, this message translates to:
  /// **'道待复习'**
  String get hubDueLabel;

  /// No description provided for @hubDueEstimate.
  ///
  /// In zh, this message translates to:
  /// **'道待复习 · 约 {minutes} 分钟'**
  String hubDueEstimate(int minutes);

  /// No description provided for @hubDueTitle.
  ///
  /// In zh, this message translates to:
  /// **'{count} 道待复习'**
  String hubDueTitle(int count);

  /// No description provided for @hubMistakesLabel.
  ///
  /// In zh, this message translates to:
  /// **'道错题'**
  String get hubMistakesLabel;

  /// No description provided for @hubWeeklyDetail.
  ///
  /// In zh, this message translates to:
  /// **'已讲完\n独立完成 {count} 道'**
  String hubWeeklyDetail(int count);

  /// No description provided for @mistakesPendingAnswer.
  ///
  /// In zh, this message translates to:
  /// **'待补全答案'**
  String get mistakesPendingAnswer;

  /// No description provided for @parentEvidenceSummary.
  ///
  /// In zh, this message translates to:
  /// **'其中辅助完成 {assisted} 题 · 已巩固错题 {consolidated} 道'**
  String parentEvidenceSummary(int assisted, int consolidated);

  /// No description provided for @graphChapterStatus.
  ///
  /// In zh, this message translates to:
  /// **'本章整体：{status}'**
  String graphChapterStatus(String status);

  /// No description provided for @graphFilterCurrentTerm.
  ///
  /// In zh, this message translates to:
  /// **'本学期'**
  String get graphFilterCurrentTerm;

  /// No description provided for @graphRecentFocus.
  ///
  /// In zh, this message translates to:
  /// **'最近练习：{name}'**
  String graphRecentFocus(String name);

  /// No description provided for @graphChangedEvidence.
  ///
  /// In zh, this message translates to:
  /// **'{name} · 本次练习 {before}% → {after}%'**
  String graphChangedEvidence(String name, int before, int after);

  /// No description provided for @tutorContinuePractice.
  ///
  /// In zh, this message translates to:
  /// **'继续练习'**
  String get tutorContinuePractice;

  /// No description provided for @tutorReturnPractice.
  ///
  /// In zh, this message translates to:
  /// **'返回练习'**
  String get tutorReturnPractice;

  /// No description provided for @tutorResponseExpand.
  ///
  /// In zh, this message translates to:
  /// **'展开答题面板'**
  String get tutorResponseExpand;

  /// No description provided for @tutorResponseCollapse.
  ///
  /// In zh, this message translates to:
  /// **'点按收起答题面板以手动输入'**
  String get tutorResponseCollapse;

  /// No description provided for @tutorResponseResize.
  ///
  /// In zh, this message translates to:
  /// **'拖动调整答题面板高度'**
  String get tutorResponseResize;

  /// No description provided for @tutorResponseShrink.
  ///
  /// In zh, this message translates to:
  /// **'收起答题面板'**
  String get tutorResponseShrink;

  /// No description provided for @tutorThinking.
  ///
  /// In zh, this message translates to:
  /// **'正在思考'**
  String get tutorThinking;

  /// No description provided for @tutorThinkingDone.
  ///
  /// In zh, this message translates to:
  /// **'讲解已准备好'**
  String get tutorThinkingDone;

  /// No description provided for @tutorActivityPrepare.
  ///
  /// In zh, this message translates to:
  /// **'准备当前题的讲解'**
  String get tutorActivityPrepare;

  /// No description provided for @tutorActivitySolve.
  ///
  /// In zh, this message translates to:
  /// **'独立核对题目'**
  String get tutorActivitySolve;

  /// No description provided for @tutorActivityJudge.
  ///
  /// In zh, this message translates to:
  /// **'核对你的回答'**
  String get tutorActivityJudge;

  /// No description provided for @tutorActivityDecide.
  ///
  /// In zh, this message translates to:
  /// **'选择适合你的讲法'**
  String get tutorActivityDecide;

  /// No description provided for @tutorActivityReview.
  ///
  /// In zh, this message translates to:
  /// **'核验接下来的问题'**
  String get tutorActivityReview;

  /// No description provided for @tutorActivityRespond.
  ///
  /// In zh, this message translates to:
  /// **'生成讲解'**
  String get tutorActivityRespond;

  /// No description provided for @tutorActivityGeneric.
  ///
  /// In zh, this message translates to:
  /// **'处理当前学习任务'**
  String get tutorActivityGeneric;

  /// No description provided for @tutorActivityValidation.
  ///
  /// In zh, this message translates to:
  /// **'整理讲解内容'**
  String get tutorActivityValidation;

  /// No description provided for @tutorActivityTool.
  ///
  /// In zh, this message translates to:
  /// **'验算数学关系'**
  String get tutorActivityTool;

  /// No description provided for @tutorActivityFailed.
  ///
  /// In zh, this message translates to:
  /// **'本次尝试未完成'**
  String get tutorActivityFailed;

  /// No description provided for @tutorActivityLocal.
  ///
  /// In zh, this message translates to:
  /// **'选择互动问题'**
  String get tutorActivityLocal;

  /// No description provided for @tutorThinkingStopped.
  ///
  /// In zh, this message translates to:
  /// **'本轮思考已暂停'**
  String get tutorThinkingStopped;

  /// No description provided for @tutorActivityBackground.
  ///
  /// In zh, this message translates to:
  /// **'后台继续核验'**
  String get tutorActivityBackground;

  /// No description provided for @tutorPreparingTitle.
  ///
  /// In zh, this message translates to:
  /// **'正在理解你的问题'**
  String get tutorPreparingTitle;

  /// No description provided for @tutorPreparingSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'先读懂题目，再想好怎么带你做'**
  String get tutorPreparingSubtitle;

  /// No description provided for @tutorPreparingAnnounce.
  ///
  /// In zh, this message translates to:
  /// **'正在理解你的问题，{step}'**
  String tutorPreparingAnnounce(String step);

  /// No description provided for @circleAskTitle.
  ///
  /// In zh, this message translates to:
  /// **'圈选问 AI'**
  String get circleAskTitle;

  /// No description provided for @circleReselect.
  ///
  /// In zh, this message translates to:
  /// **'重新圈选'**
  String get circleReselect;

  /// No description provided for @circleInstruction.
  ///
  /// In zh, this message translates to:
  /// **'用笔或手指圈住不懂的地方，圈完整后抬起即可提问'**
  String get circleInstruction;

  /// No description provided for @circleReading.
  ///
  /// In zh, this message translates to:
  /// **'正在读你圈出的内容…'**
  String get circleReading;

  /// No description provided for @circleThinking.
  ///
  /// In zh, this message translates to:
  /// **'正在想怎么讲清楚…'**
  String get circleThinking;

  /// No description provided for @circlePanelMove.
  ///
  /// In zh, this message translates to:
  /// **'拖动标题栏移动面板，也可用方向键移动'**
  String get circlePanelMove;

  /// No description provided for @circleRecognized.
  ///
  /// In zh, this message translates to:
  /// **'识别内容'**
  String get circleRecognized;

  /// No description provided for @circleInvalid.
  ///
  /// In zh, this message translates to:
  /// **'请圈出一个完整区域，尽量贴近想问的内容'**
  String get circleInvalid;

  /// No description provided for @circleUnreadable.
  ///
  /// In zh, this message translates to:
  /// **'这块没看清，请重新圈选，保留完整的公式或文字'**
  String get circleUnreadable;

  /// No description provided for @circleCaptureFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时无法获取当前画面，请稍后再试'**
  String get circleCaptureFailed;

  /// No description provided for @circleQuestion.
  ///
  /// In zh, this message translates to:
  /// **'请帮我理解圈出的这一块，重点解释局部；如果缺少条件，请先问我。'**
  String get circleQuestion;

  /// No description provided for @circleTutorQuestion.
  ///
  /// In zh, this message translates to:
  /// **'我圈出的内容是：{text}。请结合当前题目和我们刚才的过程，解释这一块。'**
  String circleTutorQuestion(String text);

  /// No description provided for @historyNewChat.
  ///
  /// In zh, this message translates to:
  /// **'新建对话'**
  String get historyNewChat;

  /// No description provided for @historyTitle.
  ///
  /// In zh, this message translates to:
  /// **'AI 会话'**
  String get historyTitle;

  /// No description provided for @historyEmpty.
  ///
  /// In zh, this message translates to:
  /// **'还没有 AI 会话'**
  String get historyEmpty;

  /// No description provided for @historyEmptyBody.
  ///
  /// In zh, this message translates to:
  /// **'讲题、问 AI 和圈选解答会保存在这里。'**
  String get historyEmptyBody;

  /// No description provided for @historyTutor.
  ///
  /// In zh, this message translates to:
  /// **'一对一讲题'**
  String get historyTutor;

  /// No description provided for @historyAsk.
  ///
  /// In zh, this message translates to:
  /// **'问 AI'**
  String get historyAsk;

  /// No description provided for @historyCircle.
  ///
  /// In zh, this message translates to:
  /// **'圈选解答'**
  String get historyCircle;

  /// No description provided for @historyReadOnly.
  ///
  /// In zh, this message translates to:
  /// **'历史回看'**
  String get historyReadOnly;

  /// No description provided for @historyContinue.
  ///
  /// In zh, this message translates to:
  /// **'继续对话'**
  String get historyContinue;

  /// No description provided for @historyClosed.
  ///
  /// In zh, this message translates to:
  /// **'已结束'**
  String get historyClosed;

  /// No description provided for @historyInterrupted.
  ///
  /// In zh, this message translates to:
  /// **'有未完成的回复'**
  String get historyInterrupted;

  /// No description provided for @historyOngoing.
  ///
  /// In zh, this message translates to:
  /// **'可查看或继续'**
  String get historyOngoing;

  /// No description provided for @historyUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'原会话已结束、已过期或连接已改变，可以继续回看本机记录。'**
  String get historyUnavailable;

  /// No description provided for @historyReadOnlyNotice.
  ///
  /// In zh, this message translates to:
  /// **'这条记录无法确认属于当前账号或服务，只能查看，不能继续追问。'**
  String get historyReadOnlyNotice;

  /// No description provided for @historyDeleteTitle.
  ///
  /// In zh, this message translates to:
  /// **'删除这段会话？'**
  String get historyDeleteTitle;

  /// No description provided for @historyDeleteBody.
  ///
  /// In zh, this message translates to:
  /// **'将删除这段历史和专属圈选图片，已产生的学情与错题会保留。离线时，远端记录将在重新连接原服务后清理。'**
  String get historyDeleteBody;

  /// No description provided for @historyDeleted.
  ///
  /// In zh, this message translates to:
  /// **'会话已删除'**
  String get historyDeleted;

  /// No description provided for @historyMissing.
  ///
  /// In zh, this message translates to:
  /// **'这段会话已删除或没有保存'**
  String get historyMissing;

  /// No description provided for @historyParent.
  ///
  /// In zh, this message translates to:
  /// **'查看来源会话'**
  String get historyParent;

  /// No description provided for @historyChild.
  ///
  /// In zh, this message translates to:
  /// **'查看后续讲题'**
  String get historyChild;

  /// No description provided for @historySource.
  ///
  /// In zh, this message translates to:
  /// **'当时圈选的内容'**
  String get historySource;

  /// No description provided for @historyNoMessages.
  ///
  /// In zh, this message translates to:
  /// **'这条旧记录没有保存对话正文。'**
  String get historyNoMessages;

  /// No description provided for @historyDeleting.
  ///
  /// In zh, this message translates to:
  /// **'正在删除'**
  String get historyDeleting;

  /// 整页仍在读取，已到题目数量
  ///
  /// In zh, this message translates to:
  /// **'已读出 {count} 道题，还在读后面的题…'**
  String solveReadingMore(int count);

  /// 整页读取中断，保留已读题目
  ///
  /// In zh, this message translates to:
  /// **'已读出 {count} 道题，后面的题没读完'**
  String solveReadInterrupted(int count);

  /// 重新识别整页的文字操作和确认标题
  ///
  /// In zh, this message translates to:
  /// **'重试整页'**
  String get solveRetryPage;

  /// 整页重新识别的确认说明
  ///
  /// In zh, this message translates to:
  /// **'重试会重新识别整页，当前讲题和草稿会保留在记录里。'**
  String get solveRetryPageConfirm;

  /// 整页重新识别进行中
  ///
  /// In zh, this message translates to:
  /// **'正在重新识别整页…'**
  String get solveRetryingPage;

  /// 等待首段讲解时的思考邀请
  ///
  /// In zh, this message translates to:
  /// **'先自己想一想，可以在草稿纸上试一试'**
  String get solveThinkWhilePreparing;

  /// 思考邀请中的草稿纸入口
  ///
  /// In zh, this message translates to:
  /// **'打开草稿纸'**
  String get solveOpenScratchpad;

  /// 草稿纸邀请入口的读屏标签
  ///
  /// In zh, this message translates to:
  /// **'打开当前题的草稿纸'**
  String get solveOpenScratchpadSemantics;

  /// 整页图下载失败，不影响选题讲题
  ///
  /// In zh, this message translates to:
  /// **'整页图没能加载，可以先从题号选题'**
  String get solvePageImageUnavailable;

  /// No description provided for @mistakesInfo.
  ///
  /// In zh, this message translates to:
  /// **'错题信息'**
  String get mistakesInfo;

  /// No description provided for @mistakesEdit.
  ///
  /// In zh, this message translates to:
  /// **'编辑'**
  String get mistakesEdit;

  /// No description provided for @mistakesViewAnalysis.
  ///
  /// In zh, this message translates to:
  /// **'查看解析'**
  String get mistakesViewAnalysis;

  /// No description provided for @mistakesCloseAnalysis.
  ///
  /// In zh, this message translates to:
  /// **'关闭解析'**
  String get mistakesCloseAnalysis;

  /// No description provided for @mistakesTransfer.
  ///
  /// In zh, this message translates to:
  /// **'举一反三'**
  String get mistakesTransfer;

  /// No description provided for @mistakesReferenceAnswer.
  ///
  /// In zh, this message translates to:
  /// **'参考答案'**
  String get mistakesReferenceAnswer;

  /// No description provided for @mistakesResources.
  ///
  /// In zh, this message translates to:
  /// **'学习资源'**
  String get mistakesResources;

  /// No description provided for @mistakesTextAnalysis.
  ///
  /// In zh, this message translates to:
  /// **'文字解析'**
  String get mistakesTextAnalysis;

  /// No description provided for @mistakesQuestionAnalysis.
  ///
  /// In zh, this message translates to:
  /// **'试题解析'**
  String get mistakesQuestionAnalysis;

  /// No description provided for @mistakesViewAnswer.
  ///
  /// In zh, this message translates to:
  /// **'查看答案'**
  String get mistakesViewAnswer;

  /// No description provided for @mistakesStartExplanation.
  ///
  /// In zh, this message translates to:
  /// **'开始讲解'**
  String get mistakesStartExplanation;

  /// No description provided for @mistakesLessonTitle.
  ///
  /// In zh, this message translates to:
  /// **'不明白这道题的“解题思路”'**
  String get mistakesLessonTitle;

  /// No description provided for @mistakesAddImage.
  ///
  /// In zh, this message translates to:
  /// **'新增图片'**
  String get mistakesAddImage;

  /// No description provided for @mistakesSource.
  ///
  /// In zh, this message translates to:
  /// **'来源'**
  String get mistakesSource;

  /// No description provided for @mistakesChapter.
  ///
  /// In zh, this message translates to:
  /// **'章节'**
  String get mistakesChapter;

  /// No description provided for @mistakesKnowledge.
  ///
  /// In zh, this message translates to:
  /// **'知识点'**
  String get mistakesKnowledge;

  /// No description provided for @mistakesCause.
  ///
  /// In zh, this message translates to:
  /// **'错因'**
  String get mistakesCause;

  /// No description provided for @mistakesUnmastered.
  ///
  /// In zh, this message translates to:
  /// **'未掌握'**
  String get mistakesUnmastered;

  /// No description provided for @mistakesPrevious.
  ///
  /// In zh, this message translates to:
  /// **'上一题'**
  String get mistakesPrevious;

  /// No description provided for @mistakesNext.
  ///
  /// In zh, this message translates to:
  /// **'下一题'**
  String get mistakesNext;

  /// No description provided for @mistakesPersonalNote.
  ///
  /// In zh, this message translates to:
  /// **'我的补充'**
  String get mistakesPersonalNote;

  /// No description provided for @mistakesEditNote.
  ///
  /// In zh, this message translates to:
  /// **'补充解析'**
  String get mistakesEditNote;

  /// No description provided for @mistakesNoteHint.
  ///
  /// In zh, this message translates to:
  /// **'记下自己的理解或解题方法'**
  String get mistakesNoteHint;

  /// No description provided for @mistakesNoMethod.
  ///
  /// In zh, this message translates to:
  /// **'暂时没有文字解析'**
  String get mistakesNoMethod;

  /// No description provided for @mistakesNoKnowledge.
  ///
  /// In zh, this message translates to:
  /// **'未分类'**
  String get mistakesNoKnowledge;

  /// No description provided for @mistakesSourceTutor.
  ///
  /// In zh, this message translates to:
  /// **'一对一讲题'**
  String get mistakesSourceTutor;

  /// No description provided for @mistakesSourceManual.
  ///
  /// In zh, this message translates to:
  /// **'手动收藏'**
  String get mistakesSourceManual;

  /// No description provided for @mistakesSourcePractice.
  ///
  /// In zh, this message translates to:
  /// **'练习'**
  String get mistakesSourcePractice;

  /// No description provided for @mistakesSourceGrading.
  ///
  /// In zh, this message translates to:
  /// **'整页批改'**
  String get mistakesSourceGrading;

  /// No description provided for @mistakesLessonSubtitle.
  ///
  /// In zh, this message translates to:
  /// **'快来看看 AI 讲解吧'**
  String get mistakesLessonSubtitle;

  /// No description provided for @mistakesNextReview.
  ///
  /// In zh, this message translates to:
  /// **'下次复习'**
  String get mistakesNextReview;

  /// No description provided for @mistakesRemoveImage.
  ///
  /// In zh, this message translates to:
  /// **'移除图片'**
  String get mistakesRemoveImage;

  /// No description provided for @mistakesRemoveImageTitle.
  ///
  /// In zh, this message translates to:
  /// **'移除这张图片？'**
  String get mistakesRemoveImageTitle;

  /// No description provided for @mistakesRemoveImageMessage.
  ///
  /// In zh, this message translates to:
  /// **'图片会从这道错题里删除，无法恢复。'**
  String get mistakesRemoveImageMessage;

  /// No description provided for @mistakesSourceClassroom.
  ///
  /// In zh, this message translates to:
  /// **'课堂'**
  String get mistakesSourceClassroom;

  /// No description provided for @classroomEntry.
  ///
  /// In zh, this message translates to:
  /// **'上课'**
  String get classroomEntry;

  /// No description provided for @classroomTitle.
  ///
  /// In zh, this message translates to:
  /// **'课堂'**
  String get classroomTitle;

  /// No description provided for @classroomScanHint.
  ///
  /// In zh, this message translates to:
  /// **'对准大屏上的二维码'**
  String get classroomScanHint;

  /// No description provided for @classroomCameraUnavailable.
  ///
  /// In zh, this message translates to:
  /// **'相机不能用，请粘贴大屏上的加入链接'**
  String get classroomCameraUnavailable;

  /// No description provided for @classroomPasteHint.
  ///
  /// In zh, this message translates to:
  /// **'扫不了时，粘贴大屏上的加入链接'**
  String get classroomPasteHint;

  /// No description provided for @classroomPasteAction.
  ///
  /// In zh, this message translates to:
  /// **'加入'**
  String get classroomPasteAction;

  /// No description provided for @classroomBadLink.
  ///
  /// In zh, this message translates to:
  /// **'这不是课堂的二维码'**
  String get classroomBadLink;

  /// No description provided for @classroomConnecting.
  ///
  /// In zh, this message translates to:
  /// **'正在连大屏…'**
  String get classroomConnecting;

  /// No description provided for @classroomUnreachable.
  ///
  /// In zh, this message translates to:
  /// **'连不上大屏：请确认平板和大屏连的是同一个网络'**
  String get classroomUnreachable;

  /// No description provided for @classroomReconnecting.
  ///
  /// In zh, this message translates to:
  /// **'网断了，正在重连。作答会先存在平板上'**
  String get classroomReconnecting;

  /// No description provided for @classroomRetry.
  ///
  /// In zh, this message translates to:
  /// **'重新连'**
  String get classroomRetry;

  /// No description provided for @classroomSeatTitle.
  ///
  /// In zh, this message translates to:
  /// **'第一次加入：你的座号是几号？'**
  String get classroomSeatTitle;

  /// No description provided for @classroomSeatHint.
  ///
  /// In zh, this message translates to:
  /// **'座号'**
  String get classroomSeatHint;

  /// No description provided for @classroomSeatAction.
  ///
  /// In zh, this message translates to:
  /// **'加入'**
  String get classroomSeatAction;

  /// No description provided for @classroomParentTitle.
  ///
  /// In zh, this message translates to:
  /// **'请家长确认'**
  String get classroomParentTitle;

  /// No description provided for @classroomParentMessage.
  ///
  /// In zh, this message translates to:
  /// **'孩子要加入这个班级的课堂：课上的作答会记进孩子自己的学情和错题本，名字只在老师的大屏上。请家长输入家长 PIN 确认。'**
  String get classroomParentMessage;

  /// No description provided for @classroomParentNoPin.
  ///
  /// In zh, this message translates to:
  /// **'还没有设置家长 PIN：请家长在「我的 → 家长模式」里设置后再加入'**
  String get classroomParentNoPin;

  /// No description provided for @classroomParentWrong.
  ///
  /// In zh, this message translates to:
  /// **'PIN 不对'**
  String get classroomParentWrong;

  /// No description provided for @classroomPending.
  ///
  /// In zh, this message translates to:
  /// **'等老师确认（{seat} 号）'**
  String classroomPending(String seat);

  /// No description provided for @classroomRejectedToken.
  ///
  /// In zh, this message translates to:
  /// **'二维码过期了，请重新扫'**
  String get classroomRejectedToken;

  /// No description provided for @classroomRejectedEnded.
  ///
  /// In zh, this message translates to:
  /// **'这节课已经下课'**
  String get classroomRejectedEnded;

  /// No description provided for @classroomRejectedSeatTaken.
  ///
  /// In zh, this message translates to:
  /// **'这个座号已经有人在用，请找老师'**
  String get classroomRejectedSeatTaken;

  /// No description provided for @classroomRejectedSeatUnknown.
  ///
  /// In zh, this message translates to:
  /// **'名册里没有这个座号，请重新输入'**
  String get classroomRejectedSeatUnknown;

  /// No description provided for @classroomRejectedDeclined.
  ///
  /// In zh, this message translates to:
  /// **'老师没有确认，请重新输入座号'**
  String get classroomRejectedDeclined;

  /// No description provided for @classroomRejectedVersion.
  ///
  /// In zh, this message translates to:
  /// **'请先更新 App 再加入'**
  String get classroomRejectedVersion;

  /// No description provided for @classroomRejectedFull.
  ///
  /// In zh, this message translates to:
  /// **'班里的人数已满'**
  String get classroomRejectedFull;

  /// No description provided for @classroomLocked.
  ///
  /// In zh, this message translates to:
  /// **'请看大屏'**
  String get classroomLocked;

  /// No description provided for @classroomFree.
  ///
  /// In zh, this message translates to:
  /// **'老师已经放开平板'**
  String get classroomFree;

  /// No description provided for @classroomWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等老师发题'**
  String get classroomWaiting;

  /// No description provided for @classroomSubmit.
  ///
  /// In zh, this message translates to:
  /// **'交卷'**
  String get classroomSubmit;

  /// No description provided for @classroomResubmit.
  ///
  /// In zh, this message translates to:
  /// **'改答案'**
  String get classroomResubmit;

  /// No description provided for @classroomSubmitted.
  ///
  /// In zh, this message translates to:
  /// **'已交'**
  String get classroomSubmitted;

  /// No description provided for @classroomSubmitting.
  ///
  /// In zh, this message translates to:
  /// **'正在交…'**
  String get classroomSubmitting;

  /// No description provided for @classroomOfflineSaved.
  ///
  /// In zh, this message translates to:
  /// **'网断了，作答先存在平板上，连上后自动交'**
  String get classroomOfflineSaved;

  /// No description provided for @classroomRejectedClosed.
  ///
  /// In zh, this message translates to:
  /// **'已经收卷，这份没交上'**
  String get classroomRejectedClosed;

  /// No description provided for @classroomRejectedLocked.
  ///
  /// In zh, this message translates to:
  /// **'这道题交了就不能改'**
  String get classroomRejectedLocked;

  /// No description provided for @classroomClosed.
  ///
  /// In zh, this message translates to:
  /// **'已收卷，等老师揭晓'**
  String get classroomClosed;

  /// No description provided for @classroomTimeLeft.
  ///
  /// In zh, this message translates to:
  /// **'还剩 {time}'**
  String classroomTimeLeft(String time);

  /// No description provided for @classroomNumberHint.
  ///
  /// In zh, this message translates to:
  /// **'写数值，如 0.5 或 1/2'**
  String get classroomNumberHint;

  /// No description provided for @classroomExpressionHint.
  ///
  /// In zh, this message translates to:
  /// **'写式子'**
  String get classroomExpressionHint;

  /// No description provided for @classroomTrue.
  ///
  /// In zh, this message translates to:
  /// **'对'**
  String get classroomTrue;

  /// No description provided for @classroomFalse.
  ///
  /// In zh, this message translates to:
  /// **'错'**
  String get classroomFalse;

  /// No description provided for @classroomPhotoAction.
  ///
  /// In zh, this message translates to:
  /// **'拍照交作业'**
  String get classroomPhotoAction;

  /// No description provided for @classroomPhotoUploading.
  ///
  /// In zh, this message translates to:
  /// **'正在上传照片…'**
  String get classroomPhotoUploading;

  /// No description provided for @classroomPhotoFailed.
  ///
  /// In zh, this message translates to:
  /// **'照片没传上去，请再试一次'**
  String get classroomPhotoFailed;

  /// No description provided for @classroomCorrect.
  ///
  /// In zh, this message translates to:
  /// **'答对了'**
  String get classroomCorrect;

  /// No description provided for @classroomWrong.
  ///
  /// In zh, this message translates to:
  /// **'答错了'**
  String get classroomWrong;

  /// No description provided for @classroomNotGraded.
  ///
  /// In zh, this message translates to:
  /// **'这道题不判分'**
  String get classroomNotGraded;

  /// No description provided for @classroomNotSubmitted.
  ///
  /// In zh, this message translates to:
  /// **'这道题你没交'**
  String get classroomNotSubmitted;

  /// No description provided for @classroomKey.
  ///
  /// In zh, this message translates to:
  /// **'答案：{label}'**
  String classroomKey(String label);

  /// No description provided for @classroomActivityOnly.
  ///
  /// In zh, this message translates to:
  /// **'答案还没核验：这次只记作答，不算进掌握度'**
  String get classroomActivityOnly;

  /// No description provided for @classroomAiFix.
  ///
  /// In zh, this message translates to:
  /// **'AI 带我订正'**
  String get classroomAiFix;

  /// No description provided for @classroomAiAfterClass.
  ///
  /// In zh, this message translates to:
  /// **'已加进错题本，下课后可以让 AI 带你订正'**
  String get classroomAiAfterClass;

  /// No description provided for @classroomBuzzWait.
  ///
  /// In zh, this message translates to:
  /// **'准备…'**
  String get classroomBuzzWait;

  /// No description provided for @classroomBuzzGo.
  ///
  /// In zh, this message translates to:
  /// **'抢！'**
  String get classroomBuzzGo;

  /// No description provided for @classroomBuzzWon.
  ///
  /// In zh, this message translates to:
  /// **'你抢到了'**
  String get classroomBuzzWon;

  /// No description provided for @classroomBuzzLost.
  ///
  /// In zh, this message translates to:
  /// **'被抢先了'**
  String get classroomBuzzLost;

  /// No description provided for @classroomBuzzNone.
  ///
  /// In zh, this message translates to:
  /// **'没人抢'**
  String get classroomBuzzNone;

  /// No description provided for @classroomBuzzCancelled.
  ///
  /// In zh, this message translates to:
  /// **'老师取消了抢答'**
  String get classroomBuzzCancelled;

  /// No description provided for @classroomBuzzSkip.
  ///
  /// In zh, this message translates to:
  /// **'这次你不参加'**
  String get classroomBuzzSkip;

  /// No description provided for @classroomPicked.
  ///
  /// In zh, this message translates to:
  /// **'老师点到你了'**
  String get classroomPicked;

  /// No description provided for @classroomViewed.
  ///
  /// In zh, this message translates to:
  /// **'老师正在看你的作答'**
  String get classroomViewed;

  /// No description provided for @classroomShared.
  ///
  /// In zh, this message translates to:
  /// **'你的作答正在大屏上展示（匿名）'**
  String get classroomShared;

  /// No description provided for @classroomSharedNamed.
  ///
  /// In zh, this message translates to:
  /// **'你的作答正在大屏上展示'**
  String get classroomSharedNamed;

  /// No description provided for @classroomHand.
  ///
  /// In zh, this message translates to:
  /// **'举手'**
  String get classroomHand;

  /// No description provided for @classroomHandDown.
  ///
  /// In zh, this message translates to:
  /// **'放下手'**
  String get classroomHandDown;

  /// No description provided for @classroomStuck.
  ///
  /// In zh, this message translates to:
  /// **'我卡住了'**
  String get classroomStuck;

  /// No description provided for @classroomStuckDone.
  ///
  /// In zh, this message translates to:
  /// **'不卡了'**
  String get classroomStuckDone;

  /// No description provided for @classroomEnded.
  ///
  /// In zh, this message translates to:
  /// **'下课了'**
  String get classroomEnded;

  /// No description provided for @classroomPracticeSuggest.
  ///
  /// In zh, this message translates to:
  /// **'老师推荐课后练：{name}'**
  String classroomPracticeSuggest(String name);

  /// No description provided for @classroomPracticeAction.
  ///
  /// In zh, this message translates to:
  /// **'去练'**
  String get classroomPracticeAction;

  /// No description provided for @classroomBackHome.
  ///
  /// In zh, this message translates to:
  /// **'回首页'**
  String get classroomBackHome;

  /// No description provided for @classroomItemN.
  ///
  /// In zh, this message translates to:
  /// **'第 {n} 题'**
  String classroomItemN(int n);

  /// No description provided for @classroomSetProgress.
  ///
  /// In zh, this message translates to:
  /// **'已交 {done} / {total}'**
  String classroomSetProgress(int done, int total);

  /// No description provided for @classroomScene.
  ///
  /// In zh, this message translates to:
  /// **'大屏上的内容'**
  String get classroomScene;

  /// No description provided for @classroomRejectedInvalid.
  ///
  /// In zh, this message translates to:
  /// **'这份作答的格式不对，请改一下再交'**
  String get classroomRejectedInvalid;

  /// No description provided for @classroomLeaveTitle.
  ///
  /// In zh, this message translates to:
  /// **'退出课堂？'**
  String get classroomLeaveTitle;

  /// No description provided for @classroomLeaveConfirm.
  ///
  /// In zh, this message translates to:
  /// **'退出'**
  String get classroomLeaveConfirm;

  /// No description provided for @classroomRescan.
  ///
  /// In zh, this message translates to:
  /// **'重新扫码'**
  String get classroomRescan;

  /// No description provided for @classroomReenterSeat.
  ///
  /// In zh, this message translates to:
  /// **'重新输入座号'**
  String get classroomReenterSeat;

  /// No description provided for @classroomBuzzPressed.
  ///
  /// In zh, this message translates to:
  /// **'已抢'**
  String get classroomBuzzPressed;

  /// No description provided for @classroomOptionLabel.
  ///
  /// In zh, this message translates to:
  /// **'选项 {letter}'**
  String classroomOptionLabel(String letter);

  /// No description provided for @practiceReportProblem.
  ///
  /// In zh, this message translates to:
  /// **'这道题有问题'**
  String get practiceReportProblem;

  /// No description provided for @practiceReportDone.
  ///
  /// In zh, this message translates to:
  /// **'已反馈'**
  String get practiceReportDone;

  /// No description provided for @practiceReportTitle.
  ///
  /// In zh, this message translates to:
  /// **'这道题哪里有问题？'**
  String get practiceReportTitle;

  /// No description provided for @practiceReportWrongAnswer.
  ///
  /// In zh, this message translates to:
  /// **'答案不对'**
  String get practiceReportWrongAnswer;

  /// No description provided for @practiceReportUnclear.
  ///
  /// In zh, this message translates to:
  /// **'看不懂或条件不全'**
  String get practiceReportUnclear;

  /// No description provided for @practiceReportDisplay.
  ///
  /// In zh, this message translates to:
  /// **'显示不对'**
  String get practiceReportDisplay;

  /// No description provided for @practiceReportOther.
  ///
  /// In zh, this message translates to:
  /// **'其他问题'**
  String get practiceReportOther;

  /// No description provided for @practiceReportThanks.
  ///
  /// In zh, this message translates to:
  /// **'收到了，我们会检查这道题'**
  String get practiceReportThanks;

  /// No description provided for @studentSchoolName.
  ///
  /// In zh, this message translates to:
  /// **'学校'**
  String get studentSchoolName;

  /// No description provided for @studentClassroomSeat.
  ///
  /// In zh, this message translates to:
  /// **'座号（可不填）'**
  String get studentClassroomSeat;

  /// No description provided for @classroomAutoJoin.
  ///
  /// In zh, this message translates to:
  /// **'自动加入本班课堂'**
  String get classroomAutoJoin;

  /// No description provided for @classroomFind.
  ///
  /// In zh, this message translates to:
  /// **'查找课堂'**
  String get classroomFind;

  /// No description provided for @classroomProfile.
  ///
  /// In zh, this message translates to:
  /// **'补充班级资料'**
  String get classroomProfile;

  /// No description provided for @classroomDiscoverWaiting.
  ///
  /// In zh, this message translates to:
  /// **'等待老师上课'**
  String get classroomDiscoverWaiting;

  /// No description provided for @classroomChooseRoom.
  ///
  /// In zh, this message translates to:
  /// **'选择课堂'**
  String get classroomChooseRoom;

  /// No description provided for @classroomJoinAction.
  ///
  /// In zh, this message translates to:
  /// **'加入课堂'**
  String get classroomJoinAction;

  /// No description provided for @classroomUseLink.
  ///
  /// In zh, this message translates to:
  /// **'扫码或链接加入'**
  String get classroomUseLink;

  /// No description provided for @classroomDiscoveryFailed.
  ///
  /// In zh, this message translates to:
  /// **'暂时找不到课堂，请重试或扫码加入'**
  String get classroomDiscoveryFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
