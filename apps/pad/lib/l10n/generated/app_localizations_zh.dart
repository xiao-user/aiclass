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
  String get navLearn => '首页';

  @override
  String get navMistakes => '错题本';

  @override
  String get navReview => '复习';

  @override
  String get navMe => '我的';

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
  String get errorDailyLimit => '今天练得够多了，明天再来吧';

  @override
  String get errorContentUnavailable => '这组题暂时取不到，换一组试试';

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
    return '今天已使用 $minutes 分钟';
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
  String homeTaskCount(int count) {
    return '任务数：$count';
  }

  @override
  String get homeWeeklyTitle => '本周进步';

  @override
  String get homeWeeklySessions => '讲完的题';

  @override
  String get homeWeeklyIndependent => '独立完成';

  @override
  String get homeWeeklyMastered => '新掌握知识点';

  @override
  String get homeTryTitle => '试一试';

  @override
  String get homeTrySubtitle => '用一道例题，试试 AI 引导';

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
  String get captureHintHold => '保持不动，马上自动扫描';

  @override
  String get captureAutoScan => '自动扫描';

  @override
  String get captureAutoScanOn => '自动扫描已开：对准整页、拿稳就会自动拍';

  @override
  String get captureAutoScanOff => '自动扫描已关：对准以后按快门拍照';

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
  String get cropRotate => '旋转';

  @override
  String get cropRetake => '重拍';

  @override
  String get cropConfirm => '确认';

  @override
  String solveQuestionName(String label) {
    return '第 $label 题';
  }

  @override
  String solveQuestionUnnumbered(int index) {
    return '第 $index 道';
  }

  @override
  String solveTabDone(String name) {
    return '$name，已讲完';
  }

  @override
  String get solvePageImage => '整页图片，点上面的题框可以选中一道题';

  @override
  String get solveRetake => '重拍';

  @override
  String get solveRecropSingle => '按单题重新框';

  @override
  String get solveShowPage => '展开整页';

  @override
  String get solveHidePage => '收起整页';

  @override
  String get solveResultTitle => '识别结果';

  @override
  String get solveBankHit => '已找到这道题';

  @override
  String get solveNeedsReview => '有些地方可能没认清，看一眼题目对不对';

  @override
  String get solveEdit => '改一下';

  @override
  String get solveEditTitle => '修改题目文字';

  @override
  String get solveEditHelper => '公式写在两个 \$ 之间，例如 \$x^2 + 1\$。改完这道题会重新开始讲。';

  @override
  String get solveSaveMistake => '存入错题本';

  @override
  String get solveSavedMistake => '已存入错题本';

  @override
  String get solveQualityBlurry => '照片有点糊，重拍会更准';

  @override
  String get solveQualityLighting => '光线不太好，重拍会更准';

  @override
  String get solveEnded => '这道题的讲题已结束';

  @override
  String get solveRestart => '重新讲这道题';

  @override
  String get solveNextQuestion => '下一题';

  @override
  String get handwriteTitle => '手写提问';

  @override
  String get handwriteHint => '把题目写在下面，写完点「识别」。';

  @override
  String get handwriteRecognize => '识别';

  @override
  String get inkTools => '书写工具';

  @override
  String get inkPen => '笔';

  @override
  String get inkPencil => '铅笔';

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
  String get inkClearConfirmTitle => '清空所有笔迹？';

  @override
  String get inkStylusOnly => '只用笔书写';

  @override
  String get inkScratchpad => '草稿纸';

  @override
  String get inkRead => '识别';

  @override
  String get inkReadBusy => '正在识别草稿';

  @override
  String get inkReadUnreadable => '没认出来，字写大一点、清楚一点再试一次';

  @override
  String get inkReadToAnswer => '已把最后一行写进答案，核对后点「检查」';

  @override
  String get inkReadToInput => '已写进输入框，核对后再发送';

  @override
  String get inkAskNew => '当新题问';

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
  String get tutorPhaseUnderstand => '理解题意';

  @override
  String get tutorPhaseStrategy => '找思路';

  @override
  String get tutorPhaseSolve => '分步做';

  @override
  String get tutorPhaseAnswer => '得出答案';

  @override
  String get tutorPhaseSummary => '总结方法';

  @override
  String get tutorPhaseVariant => '变式巩固';

  @override
  String get tutorPhaseCompleted => '讲完了';

  @override
  String tutorProgress(int step, int total, String name) {
    return '讲题进度：第 $step 步，共 $total 步，$name';
  }

  @override
  String get tutorProgressDone => '讲题进度：全部完成';

  @override
  String tutorProgressSteps(int done, int total) {
    return '已完成 $done / $total 步';
  }

  @override
  String tutorProgressStepsSemantics(int done, int total) {
    return '讲题进度：已完成 $done 步，共 $total 步';
  }

  @override
  String get tutorProblemTitle => '题目';

  @override
  String get tutorStop => '停止';

  @override
  String get tutorPause => '暂停回复';

  @override
  String get tutorAiGeneratedFooter => '内容由AI生成';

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
  String get tutorKeyboard => '输入文字';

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
  String get tutorStoppedTitle => '今天先到这里';

  @override
  String get tutorCompleteResize => '拖动调整讲题结束面板高度';

  @override
  String get tutorCompleteExpand => '展开讲题结束面板';

  @override
  String get tutorCompleteCollapse => '收起讲题结束面板';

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
  String get explainEntry => '看板书讲解';

  @override
  String get explainTitle => '板书讲解';

  @override
  String get explainAnalysis => '思路分析';

  @override
  String get explainStandardSpeed => '标准语速';

  @override
  String get explainOptions => '讲解选项';

  @override
  String get explainProblem => '题目';

  @override
  String get explainPreparing => '正在备课板书…';

  @override
  String get explainThinkingNext => '正在想下一步…';

  @override
  String get explainInterrupted => '后面的没能收到';

  @override
  String get explainUnavailable => '这道题的完整讲解暂时没准备好。';

  @override
  String get explainPause => '暂停';

  @override
  String get explainResume => '继续讲解';

  @override
  String get explainViewProblem => '查看原题';

  @override
  String get explainHelpLine => '解释这一行';

  @override
  String get explainHelpQuestion => '请结合原题，解释这一行的含义，以及这一步为什么成立。';

  @override
  String get explainReplaySentence => '重听这一句';

  @override
  String get explainJumpHere => '从这里讲';

  @override
  String get explainVoiceOn => '打开语音';

  @override
  String get explainVoiceOff => '静音';

  @override
  String get explainVoiceParentOff => '家长关闭了声音';

  @override
  String get explainVoiceUnavailable => '朗读暂时用不了，先看字幕';

  @override
  String get explainReturnToCurrent => '回到当前讲解';

  @override
  String get explainPrevious => '上一步';

  @override
  String get explainNext => '下一步';

  @override
  String get explainSpeedTooltip => '播放速度';

  @override
  String explainSpeedValue(String speed) {
    return '$speed×';
  }

  @override
  String explainProgress(int current, int total) {
    return '$current / $total';
  }

  @override
  String get explainReplay => '再看一遍';

  @override
  String get explainFinished => '看完了';

  @override
  String get explainSpeaking => '正在讲';

  @override
  String get askTitle => '问 AI';

  @override
  String get askHomePill => '问一问';

  @override
  String get askIntro => '问概念、公式、方法，或者哪类题总错；具体的题拍下来讲。';

  @override
  String get askExampleNegative => '为什么负负得正？';

  @override
  String get askExampleFormula => '完全平方公式是怎么来的？';

  @override
  String get askExampleMethod => '分式方程总出错怎么办？';

  @override
  String get askInputHint => '想问什么，写在这里';

  @override
  String get askVoiceInput => '语音输入';

  @override
  String get askVoicePreparing => '正在准备录音…';

  @override
  String get askVoiceRecording => '正在录音，说完后点「转成文字」。';

  @override
  String get askVoiceFinish => '转成文字';

  @override
  String get askVoiceTranscribing => '正在转成文字…';

  @override
  String get askVoicePermission => '请在系统设置中允许 AIClass 访问麦克风。';

  @override
  String get askVoiceRecordingFailed => '录音失败，请重新录音。';

  @override
  String get askVoiceInterrupted => '录音或转写已中断，请重新录音。';

  @override
  String get askVoiceNoSpeech => '没有识别到语音，请重新录音。';

  @override
  String get askVoiceTranscriptionFailed => '语音转写失败，可以重试或继续打字。';

  @override
  String get askInputCompletedHint => '这个问题聊完了，点「问新问题」接着问';

  @override
  String get askNewQuestion => '问新问题';

  @override
  String get askQuickDontUnderstand => '我不懂';

  @override
  String get askQuickRephrase => '换个说法';

  @override
  String get askQuickUnderstood => '我懂了';

  @override
  String get askNextStepLabel => '下一步';

  @override
  String askNextPractice(String name) {
    return '练「$name」';
  }

  @override
  String get askNextPracticeAction => '去练一组';

  @override
  String askNextMistakes(String name) {
    return '看「$name」的错题';
  }

  @override
  String get askNextMistakesAction => '看错题';

  @override
  String get askNextTutor => '这道题用讲题一步步做';

  @override
  String get askNextTutorAction => '开始讲题';

  @override
  String get askNextCapture => '把这道题拍下来，用讲题一步步做';

  @override
  String get askNextCaptureAction => '去拍题';

  @override
  String get askActivityThink => '想想怎么讲';

  @override
  String get subjectMath => '数学';

  @override
  String get subjectChinese => '语文';

  @override
  String get subjectEnglish => '英语';

  @override
  String get subjectPhysics => '物理';

  @override
  String get subjectChemistry => '化学';

  @override
  String get subjectBiology => '生物学';

  @override
  String get subjectHistory => '历史';

  @override
  String get subjectGeography => '地理';

  @override
  String get subjectMorality => '道德与法治';

  @override
  String get subjectSelect => '科目';

  @override
  String practiceStartChapterTitle(String name) {
    return '从「$name」开始';
  }

  @override
  String practiceGeneratingFor(String name) {
    return 'AI 正在为「$name」出题';
  }

  @override
  String practiceGeneratingDone(int n) {
    return '第 $n 道出好了';
  }

  @override
  String practiceGeneratingRunning(int n) {
    return '正在出第 $n 道';
  }

  @override
  String practiceGeneratingAnnounce(String name, String step) {
    return 'AI 正在为「$name」出题，$step';
  }

  @override
  String get practiceGeneratingMistakes => '照着你做错的题出';

  @override
  String get practiceKpContents => '这一章的目录';

  @override
  String get practiceKpPracticeSkill => '练这个';

  @override
  String get practiceGenerateCap => '今天出的题够多了，明天再来';

  @override
  String get practiceGenerateUnavailable => '现在出不了题，过一会儿再试';

  @override
  String get mistakesSubject => '科目';

  @override
  String get mistakesAllSubjects => '全部科目';

  @override
  String get mistakesKnowledgeGroups => '知识分类';

  @override
  String get mistakesUnclassified => '未分类';

  @override
  String get mistakesSubjectEmpty => '这个科目还没有错题';

  @override
  String mistakesShelfPosition(int current, int total) {
    return '$current / $total';
  }

  @override
  String mistakesShelfDue(int count) {
    return '$count 道待复习';
  }

  @override
  String get mistakesShelfFocusHint => '点一下移到中间，再点一下进入';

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
  String mistakesFilterWithCount(String label, int count) {
    return '$label $count';
  }

  @override
  String mistakesDueBanner(int count) {
    return '有 $count 道错题到了复习时间';
  }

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
  String get mistakesDraftTitle => '你当时的草稿';

  @override
  String mistakesDraftSemantics(int count) {
    return '手写草稿，共 $count 笔';
  }

  @override
  String get mistakesDiagnosisLabel => '讲题时发现的误解';

  @override
  String get mistakesRecapLabel => '讲完时的点评';

  @override
  String get mistakesPracticeMisconception => '针对这个误解练一组';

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
    return '今天已经使用 $minutes 分钟，达到了家长设置的时长。可以把手上这道题做完。';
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
  String get parentStatDays => '使用天数';

  @override
  String get parentStatMinutes => '使用分钟';

  @override
  String get parentStatSessions => '讲题数';

  @override
  String get parentStatIndependent => '独立完成 / 讲题次数';

  @override
  String get parentStatReviews => '复习次数';

  @override
  String get parentStatMastered => '新掌握知识点';

  @override
  String get parentPracticeTitle => '练习与掌握';

  @override
  String get parentPracticeNone => '本周还没有做练习';

  @override
  String parentPracticeSummary(int sets, int answered, String percent) {
    return '练了 $sets 组，共 $answered 题，答对 $percent';
  }

  @override
  String get parentMasteredPoints => '新掌握的知识点';

  @override
  String get parentStuckPoints => '仍在卡点的知识点';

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
  String parentSuggestStuck(String name) {
    return '孩子在「$name」上一直卡着。可以陪他看看前面的基础，或者让他在做题时点「AI 带我做这题」。';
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
  String get parentDailySetLimit => '每天最多练几组';

  @override
  String get parentDailySetLimitHint => '只管练习；错题复习不受限制。做满之后，推荐和「开始」都会先停一停。';

  @override
  String dailySetLimitLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 组',
      zero: '不限',
    );
    return '$_temp0';
  }

  @override
  String get parentSoundAllowed => '允许播放音效';

  @override
  String get parentSoundAllowedDesc =>
      '关掉后，练习和讲题里都不再有提示音，孩子自己的设置里音效一项会变灰；触感不受影响';

  @override
  String get parentChangePin => '修改家长 PIN';

  @override
  String get parentClearData => '清除本设备上的学习数据';

  @override
  String get parentClearDataSubtitle => '错题、讲题记录、使用时长；保留档案和设置';

  @override
  String get parentClearDataTitle => '确定清除学习数据？';

  @override
  String get parentClearDataMessage => '错题本、讲题记录和使用时长都会被删除，无法恢复。';

  @override
  String get parentClearDataConfirm => '清除';

  @override
  String get parentDataCleared => '学习数据已清除';

  @override
  String get parentCloudClearPending => '本机已清除，连接原学习账号后将同步清除云端记录';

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
  String onboardingProgress(int step, int total) {
    return '第 $step 步，共 $total 步';
  }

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
  String get onboardingNickname => '姓名';

  @override
  String get studentClassName => '班级';

  @override
  String get studentClassHint => '例如：3班';

  @override
  String get studentClassUnset => '班级未设置';

  @override
  String get studentAvatarTitle => '选择头像';

  @override
  String get studentAvatarBoyBlue => '男生头像';

  @override
  String get studentAvatarGirlSage => '女生头像';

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
  String get settingsSound => '音效';

  @override
  String get settingsSoundParentOff => '家长已关闭了声音';

  @override
  String get settingsSoundDesc => '答题、做完一组时有轻轻的声音；晚上 9 点半到早上 7 点自动静音';

  @override
  String get settingsSoundVolume => '音量';

  @override
  String get settingsSoundStandard => '标准';

  @override
  String get settingsSoundLight => '轻';

  @override
  String get settingsHaptics => '触感';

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
  String get learningService => '学习服务';

  @override
  String get learningServiceToken => '学生访问令牌';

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
  String get devGatewayWrongRole => '这是大屏令牌，请填写学生访问令牌';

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

  @override
  String get navPractice => '练习';

  @override
  String get navGraph => '图谱';

  @override
  String get practiceTitle => '练习';

  @override
  String get practiceTabRecommend => '为你推荐';

  @override
  String get practiceTabChapters => '按章节';

  @override
  String get practiceTabReview => '错题复习';

  @override
  String get practiceResumeTitle => '继续上次的练习';

  @override
  String practiceResumeProgress(int done, int total) {
    return '已经做了 $done / $total 题';
  }

  @override
  String get practiceResumeAction => '继续';

  @override
  String get practiceResumeDiscard => '放弃这一组';

  @override
  String get practiceKindMixed => '为你精选';

  @override
  String get practiceKindChallenge => '挑战一下';

  @override
  String get practiceKindChapter => '章节练习';

  @override
  String get practiceKindDiagnostic => '摸底小测';

  @override
  String get practiceKindDiagnosis => '针对误解';

  @override
  String practiceCardMeta(int count, int minutes) {
    return '$count 题 · 约 $minutes 分钟';
  }

  @override
  String practicePredicted(int percent) {
    return '预计答对率 $percent%';
  }

  @override
  String get practiceStart => '开始';

  @override
  String get practiceReroll => '换一组';

  @override
  String practiceQuotaTitle(int limit) {
    return '今天约定的 $limit 组练习都做完了';
  }

  @override
  String get practiceQuotaBody => '休息一下，让眼睛放松放松。错题复习不受限制，到期的错题随时可以复习。';

  @override
  String get practiceQuotaReachedToast => '今天约定的练习都做完了，明天再来吧';

  @override
  String get practiceRerollLimit => '今天换得够多了，先练这一组吧';

  @override
  String practiceDiagnosticTitle(int count) {
    return '先做一组 $count 题的小测';
  }

  @override
  String get practiceDiagnosticMessage => 'AI 还不了解你。做完这一组，才知道从哪里开始最合适。';

  @override
  String get practiceEmptyTitle => '暂时没有可推荐的题';

  @override
  String get practiceEmptyMessage => '这一部分的题都做过了。去「按章节」里选别的知识点练吧。';

  @override
  String get practiceReviewCardTitle => '错题复习';

  @override
  String practiceReviewCardMessage(int count) {
    return '今天有 $count 道错题到了复习的时间';
  }

  @override
  String get practiceWhy => '为什么推荐这一组';

  @override
  String planReasonWeak(String kp, int mastery) {
    return '「$kp」目前掌握约 $mastery%，最需要巩固';
  }

  @override
  String planReasonWeakNoPercent(String kp) {
    return '「$kp」最需要巩固';
  }

  @override
  String planReasonPrerequisite(
    String kp,
    int mastery,
    String other,
    int otherMastery,
  ) {
    return '先补「$kp」（$mastery%）：它是「$other」（$otherMastery%）的基础';
  }

  @override
  String planReasonPrerequisiteShort(String kp, String other) {
    return '先补「$kp」：它是「$other」的基础';
  }

  @override
  String planReasonProbe(String kp) {
    return '「$kp」还没练过，先摸个底';
  }

  @override
  String planReasonReview(String kp) {
    return '「$kp」该复习了';
  }

  @override
  String planReasonChallenge(String kp, int mastery) {
    return '「$kp」已经很稳（$mastery%），来点难的';
  }

  @override
  String planReasonChallengeNoPercent(String kp) {
    return '「$kp」已经很稳，来点难的';
  }

  @override
  String get planReasonDiagnostic => '从小测开始，了解你的基础';

  @override
  String planReasonSkill(String skill, String kp) {
    return '专门练「$skill」，它在「$kp」这一章';
  }

  @override
  String planReasonConfirm(String skill) {
    return '「$skill」剩下的题对你都不难了，做一道难的确认一下';
  }

  @override
  String get practiceStopMastered => '这个细则有把握了，这一组提前结束';

  @override
  String get practiceStopSpinning => '这个细则练了不少还没上去，先看看讲解，过几天再练';

  @override
  String get practiceStopTooHard => '剩下的题对你还偏难，先看看讲解再练';

  @override
  String get practiceStopExhausted => '这个细则的题都做过了';

  @override
  String get practiceStopOffline => '下一题没取到，这一组先到这里';

  @override
  String planReasonDiagnosis(String text) {
    return '上次讲题发现：$text';
  }

  @override
  String practiceProgress(int current, int total) {
    return '第 $current / $total 题';
  }

  @override
  String get practiceCheck => '检查';

  @override
  String get practiceSelectAnswer => '选择一个答案';

  @override
  String get practiceSelectedReady => '选好了，检查一下吧';

  @override
  String get practiceAnswerLocked => '看看这道题的结果';

  @override
  String get practiceSessionComplete => '这一组完成了';

  @override
  String get practiceQuestionResults => '每一道题的收获';

  @override
  String get practiceOutcomeIndependent => '独立答对';

  @override
  String get practiceOutcomeHelped => '带提示答对';

  @override
  String get practiceOutcomeTutored => 'AI 带着完成';

  @override
  String get practiceOutcomeWrong => '需要再巩固';

  @override
  String get practiceOutcomeSkipped => '暂时跳过';

  @override
  String get practiceContinue => '继续';

  @override
  String get practiceSeeSummary => '看小结';

  @override
  String get practiceNeedChoice => '先选一个答案';

  @override
  String get practiceNeedAnswer => '先写下答案';

  @override
  String get practiceAnswerHint => '写下你的答案，例如 -3、1/2、2√3';

  @override
  String get practiceNotSure => '我不会';

  @override
  String get practiceHintGive => '给我一个提示';

  @override
  String get practiceHintGiveDesc => '只指方向，不告诉你答案';

  @override
  String get practiceHintMore => '再给一点提示';

  @override
  String get practiceHintMoreDesc => '点出关键的一步';

  @override
  String practiceHintLabel(int level) {
    return '提示 L$level';
  }

  @override
  String get practiceHintLoading => '正在想提示…';

  @override
  String get practiceHintFailed => '没连上，提示取不到，再试一次';

  @override
  String get practiceAskAi => 'AI 带我做这题';

  @override
  String get practiceAskAiCompact => 'AI 帮我理解';

  @override
  String get practiceSavedMistakeShort => '已加入错题本';

  @override
  String get practiceSkip => '跳过这题';

  @override
  String get practiceSkipHint => '题目显示不对，或者暂时不想做，可以跳过（不影响掌握度）';

  @override
  String get practiceCorrectTitle => '答对了';

  @override
  String get practiceCorrectBody => '你自己想出来的，一个提示都没用';

  @override
  String get practiceCorrectWithHintBody => '用提示做出来的，下次试试不用提示';

  @override
  String get practiceWrongTitle => '还差一点';

  @override
  String get practiceWrongBody => '看看正确答案，再想想哪一步出了偏差';

  @override
  String get practiceCorrectAnswer => '正确答案';

  @override
  String get practiceViewSolution => '看完整解析';

  @override
  String get practiceSolutionTitle => '解析';

  @override
  String get practiceAddedToMistakes => '已加入错题本，明天开始复习';

  @override
  String get practiceExitTitle => '现在退出吗？';

  @override
  String get practiceExitMessage => '已经做完的题会保留，下次可以接着做。';

  @override
  String get practiceExitConfirm => '退出';

  @override
  String get practiceExitStay => '继续做题';

  @override
  String get practiceLoading => '正在准备题目…';

  @override
  String get practiceCheckFailed => '没连上，再点一次「检查」';

  @override
  String get practiceStruggleTitle => '这一块先放一放';

  @override
  String get practiceStruggleMessage => '连着几题都不顺，我们去看看前面的基础吧。';

  @override
  String get practiceStruggleAction => '去补基础';

  @override
  String practiceResultTitle(int correct, int total) {
    return '做对了 $correct / $total 题';
  }

  @override
  String practiceResultPerfect(int total) {
    return '$total 题全部独立完成';
  }

  @override
  String practiceResultSubtitle(int independent, int minutes) {
    return '其中 $independent 题独立完成 · 用时 $minutes 分钟';
  }

  @override
  String get practiceResultChanges => '掌握度变化';

  @override
  String get practiceResultNew => '新';

  @override
  String practiceResultStatusChange(String from, String to) {
    return '$from → $to';
  }

  @override
  String get practiceResultWeakTitle => '最需要加油的';

  @override
  String practiceResultWeakReason(int count) {
    return '这一组里这一章错了 $count 题';
  }

  @override
  String get practiceResultPracticeThis => '练这个';

  @override
  String get practiceResultAgain => '再来一组';

  @override
  String get practiceResultGraph => '看图谱';

  @override
  String get practiceResultDone => '完成';

  @override
  String practiceResultMistakes(int count) {
    return '$count 题已加入错题本，明天开始复习';
  }

  @override
  String get practiceRestSuggestion => '连着练了好几组，休息一下，让眼睛放松放松';

  @override
  String get practiceNothingChanged => '这一组没有计入掌握度的题';

  @override
  String get kpStatusNotStarted => '未学';

  @override
  String get kpStatusLearning => '学习中';

  @override
  String get kpStatusSolid => '有把握';

  @override
  String get kpStatusMastered => '已掌握';

  @override
  String get kpStatusDueReview => '该复习了';

  @override
  String get kpStatusStuck => '卡点';

  @override
  String practiceChapterCount(int count) {
    return '共 $count 道题';
  }

  @override
  String get practiceChapterNoProblems => '这一章的题还在准备中';

  @override
  String get practiceSkillNoProblems => '这个细则暂时没有专门的题，先给你这一章的题';

  @override
  String practiceSkillNow(String skill) {
    return '练：$skill';
  }

  @override
  String practiceSkillResultAll(int count, String skill) {
    return '这一组 $count 题都在练「$skill」';
  }

  @override
  String practiceSkillResultPart(int matched, String skill) {
    return '这一组 $matched 题直接练「$skill」，其余是这一章的题';
  }

  @override
  String get practiceKpPractice => '练这一章';

  @override
  String get practiceKpPrerequisites => '先要学会';

  @override
  String get practiceKpAllProblems => '这一章的全部题目';

  @override
  String get practiceKpFilterAll => '全部';

  @override
  String get practiceKpMasteryLabel => '掌握度';

  @override
  String get practiceKpNotStarted => '还没练过';

  @override
  String practiceKpProblemTitle(int index) {
    return '第 $index 题';
  }

  @override
  String get practiceKpFigure => '带图';

  @override
  String practiceKpLoadMore(int count) {
    return '再加载 $count 道';
  }

  @override
  String practiceKpMistakes(int count) {
    return '这一章有 $count 道错题在复习中';
  }

  @override
  String practiceKpWeakPrerequisite(String kp) {
    return '要学好这一章，先补「$kp」';
  }

  @override
  String get practiceKpPracticeOne => '做这一题';

  @override
  String get practiceTermUp => '上册';

  @override
  String get practiceTermDown => '下册';

  @override
  String get practiceByTextbook => '按教材目录';

  @override
  String get textbookTitle => '按教材目录看';

  @override
  String get textbookDraftNotice => '目录是整理的草稿，章节对应的知识点没有经过教研审核';

  @override
  String get textbookOnlyPep => '目前只有人教版的目录，先按人教版显示';

  @override
  String get textbookVersionLegacy => '旧版';

  @override
  String get textbookVersionRevised => '2024 新版';

  @override
  String get textbookVolumeVerified => '已对照出版社目录';

  @override
  String get textbookVolumeUnverified => '来自第三方目录，未核对';

  @override
  String textbookChapterTitle(int no, String name) {
    return '第 $no 章  $name';
  }

  @override
  String get textbookChapterKps => '整章涉及的知识点';

  @override
  String textbookSectionTitle(String no, String name) {
    return '$no  $name';
  }

  @override
  String get textbookEmptyVolume => '这一册还没有目录';

  @override
  String get graphTitle => 'AI 知识图谱';

  @override
  String get graphMasteryValueLabel => '掌握程度';

  @override
  String get graphChapterMasteryValueLabel => '所在章掌握度';

  @override
  String get graphUntested => '未测试';

  @override
  String get graphUntestedChapters => '未测试图谱';

  @override
  String get graphMasteredOfAll => '已掌握 / 全部图谱';

  @override
  String graphSkillMasteryScope(String name) {
    return '按所在章「$name」的作答评估，细则暂无独立掌握度。';
  }

  @override
  String get graphKnowledgeDetails => '知识详情';

  @override
  String get graphModeMap => '地图';

  @override
  String get graphViewSelect => '显示方式';

  @override
  String get graphGradeSelect => '年级';

  @override
  String get graphModeList => '列表';

  @override
  String get graphFilterAll => '全部';

  @override
  String get graphFilterWeak => '薄弱点';

  @override
  String get graphFindBlocker => '找卡点';

  @override
  String get graphLegend => '图例';

  @override
  String graphBlockerFound(String kp) {
    return '找到了：「$kp」是拖后腿的地方，先从它补起';
  }

  @override
  String get graphBlockerNone => '没有发现明显的卡点，继续保持';

  @override
  String get graphColdStartTitle => '做一组 6 题的小测，点亮你的图谱';

  @override
  String get graphColdStartAction => '开始小测';

  @override
  String graphSummary(int mastered, int solid, int learning) {
    return '已掌握 $mastered · 有把握 $solid · 学习中 $learning';
  }

  @override
  String get graphPanelWhy => '为什么';

  @override
  String get graphPanelRecent => '最近 5 次';

  @override
  String get graphPanelPrerequisites => '前置知识';

  @override
  String get graphPanelSuccessors => '学了它之后能学';

  @override
  String get graphPanelPractice => '练这个';

  @override
  String graphPanelPracticeFirst(String kp) {
    return '先补「$kp」';
  }

  @override
  String get graphPanelOpenChapter => '看这一章的题';

  @override
  String get graphPanelFirstHere => '先补这个';

  @override
  String graphSkillsTitle(int count) {
    return '本章的知识点（$count）';
  }

  @override
  String graphSkillPitfalls(String text) {
    return '易错：$text';
  }

  @override
  String graphSkillExample(String text) {
    return '例：$text';
  }

  @override
  String graphSkillRequires(String names) {
    return '先学：$names';
  }

  @override
  String graphSkillConfused(String names) {
    return '易混：$names';
  }

  @override
  String get graphPreviousTopic => '上一个知识点';

  @override
  String get graphNextTopic => '下一个知识点';

  @override
  String graphLocalScope(String name, int count) {
    return '$name · $count 个细则';
  }

  @override
  String get graphLocalPrerequisites => '先要会';

  @override
  String graphSkillWithChapter(String name, String chapter) {
    return '$name · $chapter';
  }

  @override
  String graphBackTo(String name) {
    return '返回 $name';
  }

  @override
  String get graphAfterThis => '学完之后';

  @override
  String graphAfterMore(int count) {
    return '+$count';
  }

  @override
  String get graphExpandSkills => '展开细则';

  @override
  String get graphSkillLegend => '细则颜色表示所在章的整体状态，细则暂无独立作答证据。';

  @override
  String graphSkillSemantics(String name, String kp) {
    return '$name，暂无独立作答证据，所在章：$kp';
  }

  @override
  String get graphSkillSectionPitfalls => '常见易错';

  @override
  String get graphSkillSectionExamples => '例子';

  @override
  String get graphSkillSectionRequires => '先学';

  @override
  String get graphSkillSectionRequiredBy => '学了它之后能学';

  @override
  String get graphSkillSectionConfused => '容易混淆';

  @override
  String graphSkillChapter(String kp) {
    return '所在章：$kp';
  }

  @override
  String get graphSkillPractice => '练这个细则';

  @override
  String get graphSkillPracticeChapter => '练这一章';

  @override
  String get graphWhyNotStarted => '还没练过，做一组题就知道了';

  @override
  String graphWhyLearning(Object total, Object wrong) {
    return '练了 $total 次里答错 $wrong 次，还在巩固';
  }

  @override
  String graphWhyLearningWeak(String kp, int percent) {
    return '还在巩固；前置「$kp」只有 $percent%，先补它更快';
  }

  @override
  String graphWhySolid(int total, int wrong) {
    return '最近 $total 次里答错 $wrong 次，比较稳';
  }

  @override
  String graphWhySolidClean(Object total) {
    return '最近 $total 次都独立做对';
  }

  @override
  String get graphWhyMastered => '隔了 30 天还能做对，真正掌握了';

  @override
  String get graphWhyDue => '已经有把握，但到了复习的时间，隔久了会忘';

  @override
  String graphWhyStuck(int total, int wrong, String kp, int percent) {
    return '最近 $total 次错了 $wrong 次；前置「$kp」只有 $percent%';
  }

  @override
  String graphWhyStuckNoPrereq(int total, int wrong) {
    return '最近 $total 次错了 $wrong 次，换个方法再看看这一章';
  }

  @override
  String graphNodeLabel(String name, String status, int percent) {
    return '$name，$status，掌握度 $percent%';
  }

  @override
  String graphNodeLabelNew(String name, String status) {
    return '$name，$status';
  }

  @override
  String get graphEmptyHint => '点任何一个知识点，看它的前置和后续';

  @override
  String graphGradeColumn(String grade, String term) {
    return '$grade$term';
  }

  @override
  String get homeNextStepTitle => 'AI 推荐';

  @override
  String get homeGraphTitle => '我的知识点';

  @override
  String get homeGraphAction => '看图谱';

  @override
  String homeGraphCounts(int mastered, int notMastered) {
    return '已掌握 $mastered\n未掌握 $notMastered';
  }

  @override
  String get homeGraphCold => '小测后点亮图谱';

  @override
  String homeGraphSummary(int mastered, int solid, int learning) {
    return '已掌握 $mastered · 有把握 $solid · 学习中 $learning';
  }

  @override
  String homeStuckHint(int count) {
    return '$count 个知识点卡住了，去图谱里找找原因';
  }

  @override
  String get practiceChaptersBlockTitle => '按章节练';

  @override
  String get practiceChaptersBlockBody => '按课本章节练习';

  @override
  String hubWeeklySummary(int sessions, int independent) {
    return '讲完 $sessions 道 · 独立完成 $independent 道';
  }

  @override
  String hubWeeklyMastered(int count) {
    return '新掌握 $count 道';
  }

  @override
  String get mistakesHubAll => '全部错题';

  @override
  String mistakesHubTotal(int count, int added) {
    return '共 $count 道 · 本周新增 $added 道';
  }

  @override
  String get mistakesHubByKnowledge => '按知识点';

  @override
  String get mistakesHubByCause => '按错因';

  @override
  String mistakesHubMasteredBody(int count) {
    return '$count 道已经真正掌握';
  }

  @override
  String get mistakesHubRecent => '最近错题';

  @override
  String mistakesHubRow(String name, int count) {
    return '$name · $count 道';
  }

  @override
  String get meHubSettingsTitle => '设置';

  @override
  String get meHubSettingsBody => '显示、声音与隐私';

  @override
  String get meHubParentBody => '学习报告与每日限制';

  @override
  String meHubAboutBody(String version) {
    return '版本 $version';
  }

  @override
  String get meHubDevBody => '服务与题库';

  @override
  String get hubDiagnosticTitle => '摸底小测';

  @override
  String get hubQuotaBody => '休息一下吧，到期错题仍可复习';

  @override
  String get hubDueLabel => '道待复习';

  @override
  String hubDueEstimate(int minutes) {
    return '道待复习 · 约 $minutes 分钟';
  }

  @override
  String hubDueTitle(int count) {
    return '$count 道待复习';
  }

  @override
  String get hubMistakesLabel => '道错题';

  @override
  String hubWeeklyDetail(int count) {
    return '已讲完\n独立完成 $count 道';
  }

  @override
  String get mistakesPendingAnswer => '待补全答案';

  @override
  String parentEvidenceSummary(int assisted, int consolidated) {
    return '其中辅助完成 $assisted 题 · 已巩固错题 $consolidated 道';
  }

  @override
  String graphChapterStatus(String status) {
    return '本章整体：$status';
  }

  @override
  String get graphFilterCurrentTerm => '本学期';

  @override
  String graphRecentFocus(String name) {
    return '最近练习：$name';
  }

  @override
  String graphChangedEvidence(String name, int before, int after) {
    return '$name · 本次练习 $before% → $after%';
  }

  @override
  String get tutorContinuePractice => '继续练习';

  @override
  String get tutorReturnPractice => '返回练习';

  @override
  String get tutorResponseExpand => '展开答题面板';

  @override
  String get tutorResponseCollapse => '点按收起答题面板以手动输入';

  @override
  String get tutorResponseResize => '拖动调整答题面板高度';

  @override
  String get tutorResponseShrink => '收起答题面板';

  @override
  String get tutorThinking => '正在思考';

  @override
  String get tutorThinkingDone => '讲解已准备好';

  @override
  String get tutorActivityPrepare => '准备当前题的讲解';

  @override
  String get tutorActivitySolve => '独立核对题目';

  @override
  String get tutorActivityJudge => '核对你的回答';

  @override
  String get tutorActivityDecide => '选择适合你的讲法';

  @override
  String get tutorActivityReview => '核验接下来的问题';

  @override
  String get tutorActivityRespond => '生成讲解';

  @override
  String get tutorActivityGeneric => '处理当前学习任务';

  @override
  String get tutorActivityValidation => '整理讲解内容';

  @override
  String get tutorActivityTool => '验算数学关系';

  @override
  String get tutorActivityFailed => '本次尝试未完成';

  @override
  String get tutorActivityLocal => '选择互动问题';

  @override
  String get tutorThinkingStopped => '本轮思考已暂停';

  @override
  String get tutorActivityBackground => '后台继续核验';

  @override
  String get tutorPreparingTitle => '正在理解你的问题';

  @override
  String get tutorPreparingSubtitle => '先读懂题目，再想好怎么带你做';

  @override
  String tutorPreparingAnnounce(String step) {
    return '正在理解你的问题，$step';
  }

  @override
  String get circleAskTitle => '圈选问 AI';

  @override
  String get circleReselect => '重新圈选';

  @override
  String get circleInstruction => '用笔或手指圈住不懂的地方，圈完整后抬起即可提问';

  @override
  String get circleReading => '正在读你圈出的内容…';

  @override
  String get circleThinking => '正在想怎么讲清楚…';

  @override
  String get circlePanelMove => '拖动标题栏移动面板，也可用方向键移动';

  @override
  String get circleRecognized => '识别内容';

  @override
  String get circleInvalid => '请圈出一个完整区域，尽量贴近想问的内容';

  @override
  String get circleUnreadable => '这块没看清，请重新圈选，保留完整的公式或文字';

  @override
  String get circleCaptureFailed => '暂时无法获取当前画面，请稍后再试';

  @override
  String get circleQuestion => '请帮我理解圈出的这一块，重点解释局部；如果缺少条件，请先问我。';

  @override
  String circleTutorQuestion(String text) {
    return '我圈出的内容是：$text。请结合当前题目和我们刚才的过程，解释这一块。';
  }

  @override
  String get historyNewChat => '新建对话';

  @override
  String get historyTitle => 'AI 会话';

  @override
  String get historyEmpty => '还没有 AI 会话';

  @override
  String get historyEmptyBody => '讲题、问 AI 和圈选解答会保存在这里。';

  @override
  String get historyTutor => '一对一讲题';

  @override
  String get historyAsk => '问 AI';

  @override
  String get historyCircle => '圈选解答';

  @override
  String get historyReadOnly => '历史回看';

  @override
  String get historyContinue => '继续对话';

  @override
  String get historyClosed => '已结束';

  @override
  String get historyInterrupted => '有未完成的回复';

  @override
  String get historyOngoing => '可查看或继续';

  @override
  String get historyUnavailable => '原会话已结束、已过期或连接已改变，可以继续回看本机记录。';

  @override
  String get historyReadOnlyNotice => '这条记录无法确认属于当前账号或服务，只能查看，不能继续追问。';

  @override
  String get historyDeleteTitle => '删除这段会话？';

  @override
  String get historyDeleteBody =>
      '将删除这段历史和专属圈选图片，已产生的学情与错题会保留。离线时，远端记录将在重新连接原服务后清理。';

  @override
  String get historyDeleted => '会话已删除';

  @override
  String get historyMissing => '这段会话已删除或没有保存';

  @override
  String get historyParent => '查看来源会话';

  @override
  String get historyChild => '查看后续讲题';

  @override
  String get historySource => '当时圈选的内容';

  @override
  String get historyNoMessages => '这条旧记录没有保存对话正文。';

  @override
  String get historyDeleting => '正在删除';

  @override
  String solveReadingMore(int count) {
    return '已读出 $count 道题，还在读后面的题…';
  }

  @override
  String solveReadInterrupted(int count) {
    return '已读出 $count 道题，后面的题没读完';
  }

  @override
  String get solveRetryPage => '重试整页';

  @override
  String get solveRetryPageConfirm => '重试会重新识别整页，当前讲题和草稿会保留在记录里。';

  @override
  String get solveRetryingPage => '正在重新识别整页…';

  @override
  String get solveThinkWhilePreparing => '先自己想一想，可以在草稿纸上试一试';

  @override
  String get solveOpenScratchpad => '打开草稿纸';

  @override
  String get solveOpenScratchpadSemantics => '打开当前题的草稿纸';

  @override
  String get solvePageImageUnavailable => '整页图没能加载，可以先从题号选题';

  @override
  String get mistakesInfo => '错题信息';

  @override
  String get mistakesEdit => '编辑';

  @override
  String get mistakesViewAnalysis => '查看解析';

  @override
  String get mistakesCloseAnalysis => '关闭解析';

  @override
  String get mistakesTransfer => '举一反三';

  @override
  String get mistakesReferenceAnswer => '参考答案';

  @override
  String get mistakesResources => '学习资源';

  @override
  String get mistakesTextAnalysis => '文字解析';

  @override
  String get mistakesQuestionAnalysis => '试题解析';

  @override
  String get mistakesViewAnswer => '查看答案';

  @override
  String get mistakesStartExplanation => '开始讲解';

  @override
  String get mistakesLessonTitle => '不明白这道题的“解题思路”';

  @override
  String get mistakesAddImage => '新增图片';

  @override
  String get mistakesSource => '来源';

  @override
  String get mistakesChapter => '章节';

  @override
  String get mistakesKnowledge => '知识点';

  @override
  String get mistakesCause => '错因';

  @override
  String get mistakesUnmastered => '未掌握';

  @override
  String get mistakesPrevious => '上一题';

  @override
  String get mistakesNext => '下一题';

  @override
  String get mistakesPersonalNote => '我的补充';

  @override
  String get mistakesEditNote => '补充解析';

  @override
  String get mistakesNoteHint => '记下自己的理解或解题方法';

  @override
  String get mistakesNoMethod => '暂时没有文字解析';

  @override
  String get mistakesNoKnowledge => '未分类';

  @override
  String get mistakesSourceTutor => '一对一讲题';

  @override
  String get mistakesSourceManual => '手动收藏';

  @override
  String get mistakesSourcePractice => '练习';

  @override
  String get mistakesSourceGrading => '整页批改';

  @override
  String get mistakesLessonSubtitle => '快来看看 AI 讲解吧';

  @override
  String get mistakesNextReview => '下次复习';

  @override
  String get mistakesRemoveImage => '移除图片';

  @override
  String get mistakesRemoveImageTitle => '移除这张图片？';

  @override
  String get mistakesRemoveImageMessage => '图片会从这道错题里删除，无法恢复。';

  @override
  String get mistakesSourceClassroom => '课堂';

  @override
  String get classroomEntry => '上课';

  @override
  String get classroomTitle => '课堂';

  @override
  String get classroomScanHint => '对准大屏上的二维码';

  @override
  String get classroomCameraUnavailable => '相机不能用，请粘贴大屏上的加入链接';

  @override
  String get classroomPasteHint => '扫不了时，粘贴大屏上的加入链接';

  @override
  String get classroomPasteAction => '加入';

  @override
  String get classroomBadLink => '这不是课堂的二维码';

  @override
  String get classroomConnecting => '正在连大屏…';

  @override
  String get classroomUnreachable => '连不上大屏：请确认平板和大屏连的是同一个网络';

  @override
  String get classroomReconnecting => '网断了，正在重连。作答会先存在平板上';

  @override
  String get classroomRetry => '重新连';

  @override
  String get classroomSeatTitle => '第一次加入：你的座号是几号？';

  @override
  String get classroomSeatHint => '座号';

  @override
  String get classroomSeatAction => '加入';

  @override
  String get classroomParentTitle => '请家长确认';

  @override
  String get classroomParentMessage =>
      '孩子要加入这个班级的课堂：课上的作答会记进孩子自己的学情和错题本，名字只在老师的大屏上。请家长输入家长 PIN 确认。';

  @override
  String get classroomParentNoPin => '还没有设置家长 PIN：请家长在「我的 → 家长模式」里设置后再加入';

  @override
  String get classroomParentWrong => 'PIN 不对';

  @override
  String classroomPending(String seat) {
    return '等老师确认（$seat 号）';
  }

  @override
  String get classroomRejectedToken => '二维码过期了，请重新扫';

  @override
  String get classroomRejectedEnded => '这节课已经下课';

  @override
  String get classroomRejectedSeatTaken => '这个座号已经有人在用，请找老师';

  @override
  String get classroomRejectedSeatUnknown => '名册里没有这个座号，请重新输入';

  @override
  String get classroomRejectedDeclined => '老师没有确认，请重新输入座号';

  @override
  String get classroomRejectedVersion => '请先更新 App 再加入';

  @override
  String get classroomRejectedFull => '班里的人数已满';

  @override
  String get classroomLocked => '请看大屏';

  @override
  String get classroomFree => '老师已经放开平板';

  @override
  String get classroomWaiting => '等老师发题';

  @override
  String get classroomSubmit => '交卷';

  @override
  String get classroomResubmit => '改答案';

  @override
  String get classroomSubmitted => '已交';

  @override
  String get classroomSubmitting => '正在交…';

  @override
  String get classroomOfflineSaved => '网断了，作答先存在平板上，连上后自动交';

  @override
  String get classroomRejectedClosed => '已经收卷，这份没交上';

  @override
  String get classroomRejectedLocked => '这道题交了就不能改';

  @override
  String get classroomClosed => '已收卷，等老师揭晓';

  @override
  String classroomTimeLeft(String time) {
    return '还剩 $time';
  }

  @override
  String get classroomNumberHint => '写数值，如 0.5 或 1/2';

  @override
  String get classroomExpressionHint => '写式子';

  @override
  String get classroomTrue => '对';

  @override
  String get classroomFalse => '错';

  @override
  String get classroomPhotoAction => '拍照交作业';

  @override
  String get classroomPhotoUploading => '正在上传照片…';

  @override
  String get classroomPhotoFailed => '照片没传上去，请再试一次';

  @override
  String get classroomCorrect => '答对了';

  @override
  String get classroomWrong => '答错了';

  @override
  String get classroomNotGraded => '这道题不判分';

  @override
  String get classroomNotSubmitted => '这道题你没交';

  @override
  String classroomKey(String label) {
    return '答案：$label';
  }

  @override
  String get classroomActivityOnly => '答案还没核验：这次只记作答，不算进掌握度';

  @override
  String get classroomAiFix => 'AI 带我订正';

  @override
  String get classroomAiAfterClass => '已加进错题本，下课后可以让 AI 带你订正';

  @override
  String get classroomBuzzWait => '准备…';

  @override
  String get classroomBuzzGo => '抢！';

  @override
  String get classroomBuzzWon => '你抢到了';

  @override
  String get classroomBuzzLost => '被抢先了';

  @override
  String get classroomBuzzNone => '没人抢';

  @override
  String get classroomBuzzCancelled => '老师取消了抢答';

  @override
  String get classroomBuzzSkip => '这次你不参加';

  @override
  String get classroomPicked => '老师点到你了';

  @override
  String get classroomViewed => '老师正在看你的作答';

  @override
  String get classroomShared => '你的作答正在大屏上展示（匿名）';

  @override
  String get classroomSharedNamed => '你的作答正在大屏上展示';

  @override
  String get classroomHand => '举手';

  @override
  String get classroomHandDown => '放下手';

  @override
  String get classroomStuck => '我卡住了';

  @override
  String get classroomStuckDone => '不卡了';

  @override
  String get classroomEnded => '下课了';

  @override
  String classroomPracticeSuggest(String name) {
    return '老师推荐课后练：$name';
  }

  @override
  String get classroomPracticeAction => '去练';

  @override
  String get classroomBackHome => '回首页';

  @override
  String classroomItemN(int n) {
    return '第 $n 题';
  }

  @override
  String classroomSetProgress(int done, int total) {
    return '已交 $done / $total';
  }

  @override
  String get classroomScene => '大屏上的内容';

  @override
  String get classroomRejectedInvalid => '这份作答的格式不对，请改一下再交';

  @override
  String get classroomLeaveTitle => '退出课堂？';

  @override
  String get classroomLeaveConfirm => '退出';

  @override
  String get classroomRescan => '重新扫码';

  @override
  String get classroomReenterSeat => '重新输入座号';

  @override
  String get classroomBuzzPressed => '已抢';

  @override
  String classroomOptionLabel(String letter) {
    return '选项 $letter';
  }

  @override
  String get practiceReportProblem => '这道题有问题';

  @override
  String get practiceReportDone => '已反馈';

  @override
  String get practiceReportTitle => '这道题哪里有问题？';

  @override
  String get practiceReportWrongAnswer => '答案不对';

  @override
  String get practiceReportUnclear => '看不懂或条件不全';

  @override
  String get practiceReportDisplay => '显示不对';

  @override
  String get practiceReportOther => '其他问题';

  @override
  String get practiceReportThanks => '收到了，我们会检查这道题';

  @override
  String get studentSchoolName => '学校';

  @override
  String get studentClassroomSeat => '座号（可不填）';

  @override
  String get classroomAutoJoin => '自动加入本班课堂';

  @override
  String get classroomFind => '查找课堂';

  @override
  String get classroomProfile => '补充班级资料';

  @override
  String get classroomDiscoverWaiting => '等待老师上课';

  @override
  String get classroomChooseRoom => '选择课堂';

  @override
  String get classroomJoinAction => '加入课堂';

  @override
  String get classroomUseLink => '扫码或链接加入';

  @override
  String get classroomDiscoveryFailed => '暂时找不到课堂，请重试或扫码加入';
}
