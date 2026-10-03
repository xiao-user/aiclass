// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get appName => 'AI 学习机';

  @override
  String get aiGeneratedLabel => 'AI 生成';

  @override
  String get comingSoon => '即将上线';

  @override
  String get offlineBanner => '网络已断开，错题本和复习可以继续使用';

  @override
  String get navLearn => '学习';

  @override
  String get navMistakes => '错题本';

  @override
  String get navReview => '复习';

  @override
  String get navMe => '我的';

  @override
  String get navCapture => '拍题';

  @override
  String get commonBack => '返回';

  @override
  String get commonCancel => '取消';

  @override
  String get commonClose => '关闭';

  @override
  String get commonCollapse => '收起';

  @override
  String get commonDelete => '删除';

  @override
  String get commonDone => '完成';

  @override
  String get commonExpand => '展开';

  @override
  String get commonNext => '下一步';

  @override
  String get commonReset => '清除筛选';

  @override
  String get commonRetry => '重试';

  @override
  String get commonSave => '保存';

  @override
  String get commonSeeAll => '查看全部';

  @override
  String get commonUndo => '撤销';

  @override
  String get errorNetwork => '网络好像断了，检查一下网络再试试';

  @override
  String get errorTimeout => '等得有点久，再试一次吧';

  @override
  String get errorContentBlocked => '这个问题我帮不了你，我们回到学习上吧';

  @override
  String get errorRateLimited => '请求有点多，稍等一会儿再试';

  @override
  String get errorUnauthorized => '登录状态失效了，请重新登录';

  @override
  String get errorRecognitionFailed => '这张图里好像没有找到题目，换个角度重拍试试';

  @override
  String get errorCameraUnavailable => '相机暂时用不了，可以从相册选择图片';

  @override
  String get errorPermissionDenied => '需要相应的权限，可以在系统设置里开启';

  @override
  String get errorGeneric => '出了点问题，再试一次吧';

  @override
  String get gradeSeven => '七年级';

  @override
  String get gradeEight => '八年级';

  @override
  String get gradeNine => '九年级';

  @override
  String get textbookPep => '人教版';

  @override
  String get textbookBnu => '北师大版';

  @override
  String get textbookEcnu => '华师大版';

  @override
  String get textbookJsp => '苏科版';

  @override
  String get textbookZjep => '浙教版';

  @override
  String get textbookHkp => '沪科版';

  @override
  String get textbookOther => '其他';

  @override
  String get errorCauseMisread => '审题不清';

  @override
  String get errorCauseConcept => '概念不清';

  @override
  String get errorCauseMethod => '方法不会';

  @override
  String get errorCauseCalculation => '计算失误';

  @override
  String get errorCauseCareless => '粗心';

  @override
  String get strictnessLenient => '宽松';

  @override
  String get strictnessStandard => '标准';

  @override
  String get strictnessStrict => '严格';

  @override
  String get strictnessLenientDesc => '任何级别的提示随时可以看。适合刚开始使用、容易有挫败感的孩子。';

  @override
  String get strictnessStandardDesc => '推荐。先自己试一次，才能看下一级提示；完整讲解要自己尝试 2 次以后才能看。';

  @override
  String get strictnessStrictDesc => '完整讲解要自己尝试 3 次以后才能看。适合基础较好、需要多动脑的孩子。';

  @override
  String get dueToday => '今天';

  @override
  String get dueTomorrow => '明天';

  @override
  String dueInDays(int days) {
    return '$days 天后';
  }

  @override
  String monthDay(int month, int day) {
    return '$month月$day日';
  }

  @override
  String get weekdayMon => '周一';

  @override
  String get weekdayTue => '周二';

  @override
  String get weekdayWed => '周三';

  @override
  String get weekdayThu => '周四';

  @override
  String get weekdayFri => '周五';

  @override
  String get weekdaySat => '周六';

  @override
  String get weekdaySun => '周日';

  @override
  String minutesValue(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get greetingMorning => '早上好';

  @override
  String get greetingNoon => '中午好';

  @override
  String get greetingAfternoon => '下午好';

  @override
  String get greetingEvening => '晚上好';

  @override
  String homeGreeting(String greeting, String name) {
    return '$greeting，$name';
  }

  @override
  String homeTodayMinutes(int minutes) {
    return '今天已学 $minutes 分钟';
  }

  @override
  String get homeCaptureTitle => '拍题问 AI';

  @override
  String get homeCaptureSubtitle => '卡住的题拍下来，一步步带你做出来';

  @override
  String get homeHandwrite => '手写提问';

  @override
  String get homeGallery => '从相册导入';

  @override
  String get homeContinueTitle => '继续上次的讲题';

  @override
  String get homeContinueAction => '继续';

  @override
  String get homeRecentMistakes => '最近的错题';

  @override
  String get homeTodayTask => '今日任务';

  @override
  String get homeWeeklyTitle => '本周进步';

  @override
  String get homeWeeklySessions => '讲完的题';

  @override
  String get homeWeeklyIndependent => '独立完成';

  @override
  String get homeWeeklyMastered => '新掌握';

  @override
  String get homeTryTitle => '试一试引导讲题';

  @override
  String get homeTrySubtitle => '用一道示例题，体验 AI 怎么带你把题做出来';

  @override
  String get captureShutter => '拍照';

  @override
  String get captureTorch => '补光';

  @override
  String get captureFromGallery => '从相册选择';

  @override
  String get captureUseSample => '使用示例题目（演示）';

  @override
  String get captureProcessing => '正在处理图片…';

  @override
  String get captureRecognizing => '正在识别题目…';

  @override
  String get captureRecognizingSlow => '题目有点长，马上就好…';

  @override
  String get captureHintPage => '把整页拍进来';

  @override
  String get captureHintFound => '已对准，可以拍了';

  @override
  String get capturePagePrivacy => '整页会上传整张照片，用来把题目分开';

  @override
  String get captureRecognizingPage => '正在识别整页，会把每道题分开…';

  @override
  String get cameraPermissionTitle => '需要相机权限';

  @override
  String get cameraPermissionMessage =>
      '拍题需要使用相机，照片只用来识别题目。可以在系统设置中开启，或者先从相册选择图片。';

  @override
  String get cameraUnavailableTitle => '当前设备没有可用的相机';

  @override
  String get cameraUnavailableMessage => '可以从相册选择题目图片，识别效果一样。';

  @override
  String get cropTitle => '框出这道题';

  @override
  String get cropHint => '拖动四个角，把题目框进来';

  @override
  String get cropTitlePage => '框出整页';

  @override
  String get cropHintPage => '拖动四个角，对准纸张的边';

  @override
  String get cropAutoFramed => '已自动框出整页，不准的话拖动四个角调整';

  @override
  String get cropRotate => '旋转';

  @override
  String get cropRetake => '重拍';

  @override
  String get cropConfirm => '确认';

  @override
  String get qualityBlurryTitle => '照片有点糊';

  @override
  String get qualityLightingTitle => '光线不太好';

  @override
  String get qualityMessage => '重拍一张会识别得更准。也可以先用这张试试。';

  @override
  String get qualityRetake => '重拍';

  @override
  String get qualityUseAnyway => '仍然使用';

  @override
  String get confirmTitle => '确认题目';

  @override
  String get confirmRecognized => '识别结果';

  @override
  String get confirmBankHit => '已找到这道题';

  @override
  String get confirmEdit => '修改文字';

  @override
  String get confirmEditTitle => '修改题目文字';

  @override
  String get confirmEditHelper => '公式写在两个 \$ 之间，例如 \$x^2 + 1\$';

  @override
  String get confirmCheckHint => '对照原图检查一下，识别错的地方可以修改。';

  @override
  String confirmMultipleProblems(int count) {
    return '拍到了 $count 道题，选择要问的那一道';
  }

  @override
  String get confirmSaveOnly => '只保存到错题本';

  @override
  String get confirmStartTutor => '开始讲题';

  @override
  String get confirmSavedToMistakes => '已保存到错题本';

  @override
  String get confirmNeedsReview => '有些地方可能没认清，对照原图看一眼题目对不对';

  @override
  String get pickTitle => '选一道题';

  @override
  String get pickHint => '点框里或右边列表中你想问的那道题';

  @override
  String pickQuestionLabel(String label) {
    return '第 $label 题';
  }

  @override
  String pickQuestionUnnumbered(int index) {
    return '第 $index 道';
  }

  @override
  String get pickRecropSingle => '切得不对？按单题重新框';

  @override
  String get handwriteTitle => '手写提问';

  @override
  String get handwriteHint => '把题目写在下面，写完点「识别」。';

  @override
  String get handwriteRecognize => '识别';

  @override
  String get inkColorDefault => '黑色';

  @override
  String get inkColorBlue => '蓝色';

  @override
  String get inkColorRed => '红色';

  @override
  String get inkEraser => '橡皮';

  @override
  String get inkUndo => '撤销';

  @override
  String get inkRedo => '重做';

  @override
  String get inkClear => '清空';

  @override
  String get inkClearConfirmTitle => '清空草稿纸？';

  @override
  String get inkStylusOnly => '只用笔书写';

  @override
  String get problemFigureLabel => '题目配图';

  @override
  String get problemFigureEnlarge => '点按放大';

  @override
  String get problemFigureMissing => '这道题的配图没能加载，可以重新拍一次';

  @override
  String get problemTablePlaceholder => '（表格）';

  @override
  String get tutorTitle => '引导讲题';

  @override
  String get tutorProblemTitle => '题目';

  @override
  String get tutorScratchpad => '草稿纸';

  @override
  String get tutorStop => '停止';

  @override
  String get tutorEnd => '结束讲题';

  @override
  String get tutorEndConfirmTitle => '现在结束讲题？';

  @override
  String get tutorEndConfirmMessage => '这道题还没讲完。结束后可以在错题本里重新做。';

  @override
  String get tutorKeepGoing => '继续讲';

  @override
  String get tutorBackHome => '回到首页';

  @override
  String get tutorNextProblem => '再拍一道';

  @override
  String get tutorBackToLatest => '回到最新';

  @override
  String get tutorInterrupted => '回复被中断了';

  @override
  String get tutorResumeInterrupted => '上次的回复被中断了';

  @override
  String get tutorIdleNudge => '还在吗？卡住了可以点「给我提示」。';

  @override
  String get tutorInputHint => '输入你的答案或想法';

  @override
  String get tutorInputChoiceHint => '也可以打字说说你的想法';

  @override
  String get tutorSend => '发送';

  @override
  String tutorHintButton(int level) {
    return '给我提示 · L$level';
  }

  @override
  String tutorHintLevel(int level) {
    return '提示 L$level';
  }

  @override
  String tutorAskHint(int level) {
    return '给我一个提示（L$level）';
  }

  @override
  String get tutorHintLockedTryFirst => '先试一次，再看下一级提示';

  @override
  String tutorHintLockedAttempts(int count) {
    return '再自己试 $count 次，就能看完整讲解';
  }

  @override
  String get tutorHintLockedMax => '提示已经全部给出';

  @override
  String get tutorQuickDontUnderstand => '我不懂这一步';

  @override
  String get tutorQuickRephrase => '换个说法';

  @override
  String get tutorQuickSolved => '我已经做出来了';

  @override
  String get tutorVariantTitle => '同类题';

  @override
  String get tutorUnsupportedBlock => '这部分内容需要升级 App 后才能查看';

  @override
  String get tutorInteractiveUnavailable => '当前环境不支持互动内容';

  @override
  String get tutorCompleteTitle => '这道题讲完啦！';

  @override
  String tutorCompleteMinutes(int minutes) {
    return '用时 $minutes 分钟';
  }

  @override
  String get tutorCompleteNoHints => '没有用提示';

  @override
  String tutorCompleteHints(int count, int level) {
    return '用了 $count 次提示（最高 L$level）';
  }

  @override
  String get tutorCompleteIndependent => '独立完成';

  @override
  String get tutorCompleteAddedToReview => '已加入错题本和复习计划';

  @override
  String get tutorCompleteEncourageNoHints => '一个提示都没用，全靠自己想出来的。';

  @override
  String get tutorCompleteEncourageLightHints => '只借了一点提示，关键的步骤是你自己走完的。';

  @override
  String get tutorCompleteEncourageHelped => '这道题有点难，能把解法讲通就是收获。过几天再来试试，会比今天顺。';

  @override
  String get tutorCompleteEncourageUnsolved => '这道题先到这里也没关系。过几天再来试试，会比今天顺。';

  @override
  String get mistakesTitle => '错题本';

  @override
  String get mistakesEmptyTitle => '还没有错题';

  @override
  String get mistakesEmptyMessage => '拍一道不会的题试试？讲题时用过大提示或做错过的题，会自动收进这里。';

  @override
  String get mistakesSelectHint => '从左边选择一道错题';

  @override
  String get mistakesNoMatch => '没有符合条件的错题';

  @override
  String get mistakesFilterAll => '全部';

  @override
  String get mistakesFilterDue => '待复习';

  @override
  String get mistakesFilterMastered => '已掌握';

  @override
  String get mistakesFilterCause => '错因';

  @override
  String get mistakesFilterAllCauses => '全部错因';

  @override
  String get mistakesFilterKnowledge => '知识点';

  @override
  String get mistakesFilterAllKnowledge => '全部知识点';

  @override
  String get mistakesStatusMastered => '已掌握';

  @override
  String get mistakesMastery => '掌握进度';

  @override
  String mistakesMasteryStep(int level, int total) {
    return '$level / $total';
  }

  @override
  String get mistakesDetailTitle => '错题详情';

  @override
  String get mistakesNotFound => '这道错题已经不存在了';

  @override
  String get mistakesChangeCause => '修改错因';

  @override
  String get mistakesSetCause => '标记错因';

  @override
  String get mistakesReveal => '查看';

  @override
  String get mistakesRevealHint => '答案和方法先遮住，自己想一想再看';

  @override
  String get mistakesAnswer => '答案';

  @override
  String get mistakesMethod => '方法';

  @override
  String get mistakesNoAnswerYet => '还没有讲解记录。点「重做一遍」，讲完就会有答案和方法。';

  @override
  String get mistakesHistory => '复习记录';

  @override
  String get mistakesRedo => '重做一遍';

  @override
  String get mistakesMarkMastered => '标记为已掌握';

  @override
  String get mistakesUnmarkMastered => '取消已掌握';

  @override
  String get mistakesMarkedMastered => '这道题已掌握，不会再出现在复习里';

  @override
  String get mistakesDeleteTitle => '删除这道错题？';

  @override
  String get mistakesDeleteMessage => '删除后复习记录也会一起删除，无法恢复。';

  @override
  String get reviewTitle => '复习';

  @override
  String reviewTodayCount(int count) {
    return '今天要复习 $count 道';
  }

  @override
  String reviewEstimate(int minutes) {
    return '大约 $minutes 分钟';
  }

  @override
  String get reviewStart => '开始复习';

  @override
  String get reviewAllDoneTitle => '今天的复习完成了';

  @override
  String get reviewAllDoneMessage => '明天再来，快忘的题会准时出现。';

  @override
  String get reviewForecastTitle => '未来 7 天';

  @override
  String get reviewMasteredTotal => '已掌握';

  @override
  String get reviewActiveTotal => '复习中';

  @override
  String reviewMasteredShare(int mastered, int total) {
    return '已掌握 $mastered / $total 道';
  }

  @override
  String get reviewExplanation =>
      '每道错题会在「快要忘记」的时候再出现：1 天、2 天、4 天、7 天、15 天、30 天。自己做对就进入下一轮，30 天后还能做对，才算真正掌握。';

  @override
  String reviewProgress(int current, int total) {
    return '第 $current / $total 题';
  }

  @override
  String get reviewDoItFirst => '先在纸上或草稿纸上做一做。做好了，再看答案。';

  @override
  String get reviewReveal => '我做好了，看答案';

  @override
  String get reviewSelfAssess => '你这次做得怎么样？';

  @override
  String get reviewOutcomeIndependent => '做对了';

  @override
  String get reviewOutcomeWithHelp => '看了答案才会';

  @override
  String get reviewOutcomeWrong => '做错了';

  @override
  String reviewFinishedTitle(int count) {
    return '复习完成：$count 道';
  }

  @override
  String get reviewFinishedPromoted => '进入下一轮';

  @override
  String get reviewFinishedMastered => '已经掌握';

  @override
  String get reviewFinishedTomorrow => '明天到期';

  @override
  String get eyeRestTitle => '休息一下眼睛吧';

  @override
  String get eyeRestMessage => '看看远处（6 米以外）20 秒，让眼睛放松一下。';

  @override
  String get eyeRestSnooze => '再学 5 分钟';

  @override
  String get eyeRestContinue => '继续学习';

  @override
  String get eyeLimitTitle => '今天的学习时间到了';

  @override
  String eyeLimitMessage(int minutes) {
    return '今天已经学习 $minutes 分钟，达到了家长设置的时长。可以把手上这道题做完。';
  }

  @override
  String get eyeLimitDismiss => '我知道了';

  @override
  String get parentTitle => '家长模式';

  @override
  String get parentExit => '退出家长模式';

  @override
  String get parentReportTitle => '本周学习报告';

  @override
  String get parentStatDays => '学习天数';

  @override
  String get parentStatMinutes => '学习分钟';

  @override
  String get parentStatSessions => '讲题数';

  @override
  String get parentStatIndependent => '独立完成率';

  @override
  String get parentStatReviews => '复习次数';

  @override
  String get parentStatMastered => '新掌握';

  @override
  String get parentWeakPoints => '需要加强的知识点';

  @override
  String get parentNoWeakPoints => '本周没有新增错题，继续保持！';

  @override
  String parentWeakPointCount(int count) {
    return '$count 道错题';
  }

  @override
  String get parentSuggestions => '给家长的建议';

  @override
  String parentSuggestWeakPoint(String name) {
    return '这周孩子在「$name」上错得比较多。可以请孩子把错题本里的这类题讲给你听，能讲清楚才是真的会了。';
  }

  @override
  String parentSuggestPraise(int percent) {
    return '本周 $percent% 的题是孩子独立完成的，值得具体地表扬一下这份坚持。';
  }

  @override
  String parentSuggestBacklog(int count) {
    return '有 $count 道题等待复习。每天 10 分钟就能跟上，可以和孩子约定一个固定的复习时间。';
  }

  @override
  String get parentSuggestStart => '这周还没有开始使用。下次写作业卡住时，可以提醒孩子拍题试试。';

  @override
  String get parentSuggestKeepGoing => '这周状态不错，继续保持现在的节奏。';

  @override
  String get parentSettingsTitle => '设置';

  @override
  String get parentDailyLimit => '每日使用上限';

  @override
  String get parentDailyLimitUnlimited => '不限';

  @override
  String get parentBreakInterval => '休息提醒间隔';

  @override
  String get parentStrictness => '提示严格度';

  @override
  String get parentChangePin => '修改家长 PIN';

  @override
  String get parentClearData => '清除本设备上的学习数据';

  @override
  String get parentClearDataSubtitle => '错题、讲题记录、学习时长；保留档案和设置';

  @override
  String get parentClearDataTitle => '确定清除学习数据？';

  @override
  String get parentClearDataMessage => '错题本、讲题记录和学习时长都会被删除，无法恢复。';

  @override
  String get parentClearDataConfirm => '清除';

  @override
  String get parentDataCleared => '学习数据已清除';

  @override
  String get pinEnterTitle => '请家长输入 PIN';

  @override
  String get pinSetTitle => '设置 4 位家长 PIN';

  @override
  String get pinConfirmTitle => '再输入一次确认';

  @override
  String get pinSubtitle => '家长模式可以查看学习报告、修改使用设置';

  @override
  String get pinMismatch => '两次输入不一致，请重新设置';

  @override
  String pinWrong(int remaining) {
    return 'PIN 不正确，还可以尝试 $remaining 次';
  }

  @override
  String get pinLockedOut => '错误次数太多，请 1 分钟后再试';

  @override
  String get pinChanged => '家长 PIN 已修改';

  @override
  String get onboardingStart => '开始';

  @override
  String get onboardingEnter => '进入学习';

  @override
  String get onboardingWelcomeTitle => '你好，我是你的 AI 学习伙伴';

  @override
  String get onboardingWelcomeMessage =>
      '卡住的题拍给我。我不会直接给答案，但一定陪你一步步做出来。做错的题我会帮你记着，在快忘的时候提醒你复习。';

  @override
  String get onboardingProfileTitle => '先认识一下你';

  @override
  String get onboardingNickname => '昵称';

  @override
  String get onboardingGrade => '年级';

  @override
  String get onboardingTextbook => '数学教材版本';

  @override
  String get onboardingParentTitle => '请家长来完成这一步';

  @override
  String get onboardingParentMessage => '设置一个 4 位家长 PIN，用来进入家长模式查看学习报告、调整使用时长。';

  @override
  String get onboardingPinDone => '家长 PIN 已设置';

  @override
  String get onboardingConsent => '我是孩子的家长或监护人，已阅读并同意《用户协议》《隐私政策》和《儿童个人信息保护规则》';

  @override
  String get onboardingConsentDetail => '14 岁以下儿童的个人信息，须经监护人同意后才能处理。';

  @override
  String get onboardingDoneTitle => '准备好了！';

  @override
  String get onboardingDoneMessage => '首页有一道示例题，先试试 AI 是怎么带你做题的吧。';

  @override
  String get defaultNickname => '同学';

  @override
  String get settingsEyeCare => '护眼与显示';

  @override
  String get settingsWarmFilter => '暖色护眼';

  @override
  String get settingsWarmFilterDesc => '在整个界面上叠加暖色调，晚上看更舒服';

  @override
  String get settingsTextSize => '字号';

  @override
  String get settingsTextStandard => '标准';

  @override
  String get settingsTextLarge => '大';

  @override
  String get settingsTextExtraLarge => '特大';

  @override
  String get settingsBreakReminder => '休息提醒';

  @override
  String get settingsSetByParent => '由家长在家长模式中设置';

  @override
  String get settingsSoundAndPrivacy => '声音与隐私';

  @override
  String get settingsSound => '提示音';

  @override
  String get settingsSaveImages => '把题目图片保存到错题本';

  @override
  String get settingsSaveImagesDesc => '关闭后只保存识别出的文字';

  @override
  String get settingsParentVisibility => '家长可以在家长模式中看到你的学习报告';

  @override
  String get settingsEnterParent => '进入家长模式';

  @override
  String get settingsAbout => '关于';

  @override
  String get settingsVersion => '版本';

  @override
  String get settingsAgreements => '用户协议与隐私政策';

  @override
  String get settingsEditProfile => '修改档案';

  @override
  String get devTitle => '开发者选项';

  @override
  String get devServiceMode => '服务模式';

  @override
  String get devGateway => '网关地址与令牌';

  @override
  String get devGatewayAddress => '网关地址';

  @override
  String get devGatewayToken => '访问令牌';

  @override
  String get devGatewayTokenHelper => '网关开了令牌校验时必填；这是网关的访问令牌，不是模型密钥';

  @override
  String get devGatewayTest => '测试连接';

  @override
  String get devGatewayDefault => '恢复默认';

  @override
  String get devGatewayOk => '连接成功';

  @override
  String devGatewayOkAs(String client) {
    return '连接成功：$client';
  }

  @override
  String get devGatewayUnauthorized => '连上了，但令牌不对，或者还没填';

  @override
  String get devGatewayUnreachable => '连不上这个地址：检查地址、网络，以及网关有没有在运行';

  @override
  String get devModeMock => '模拟';

  @override
  String get devModeRemote => '远程网关';

  @override
  String get devSeedDemo => '重新填充示例数据';

  @override
  String get devSeedDone => '示例数据已填充';

  @override
  String get devLogs => '查看日志';

  @override
  String get devReset => '清空全部数据';

  @override
  String get devResetDesc => '包括档案和设置，回到首次使用状态';

  @override
  String get devBank => '题库浏览';

  @override
  String get devBankDesc => '翻网关的题库，点一道题就开始讲题';

  @override
  String get devBankSearchHint => '题号或关键词，例如 cmm-4215';

  @override
  String get devBankSearch => '搜索';

  @override
  String get devBankFigureYes => '有配图';

  @override
  String get devBankFigureNo => '无配图';

  @override
  String devBankTotal(int total, int shown) {
    return '共 $total 道，已显示 $shown 道';
  }

  @override
  String devBankFigureCount(int count) {
    return '$count 张图';
  }

  @override
  String get devBankMore => '再加载 30 道';

  @override
  String get devBankMoreFailed => '加载失败，点一下重试';

  @override
  String get devBankRandom => '随机一道';

  @override
  String get devBankEmpty => '没有符合条件的题';

  @override
  String get devBankClosed => '这个网关没有开放题库浏览（正式环境不开放）';

  @override
  String get problemTypeChoice => '选择题';

  @override
  String get problemTypeFill => '填空题';

  @override
  String get problemTypeSolve => '解答题';

  @override
  String get diagnosisTitle => '知识诊断';

  @override
  String get diagnosisPoint1 => '20 分钟自适应测验，找出这一章的薄弱知识点';

  @override
  String get diagnosisPoint2 => '顺着知识点之间的关系往前追，找到真正的漏洞';

  @override
  String get diagnosisPoint3 => '给出补学顺序：先补哪里，再练哪里';
}
