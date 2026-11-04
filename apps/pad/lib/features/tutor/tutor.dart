/// 讲题功能的公开接口。其他功能只能通过这个文件使用讲题模块。
library;

export 'data/tutor_providers.dart'
    show
        tutorContextProvider,
        prepareTutorProvider,
        recentSessionsProvider,
        resumableSessionProvider,
        tutorSessionRepositoryProvider;
export 'domain/tutor_protocol.dart'
    show SessionOutcome, TutorPhase, TutorProgress;
export 'domain/tutor_repositories.dart' show TutorSessionRepository;
export 'domain/tutor_session.dart' show TutorSession, TutorInitialAttempt;
// 拍题讲题页（capture）和讲题页共用的组件：对话区、输入区 / 结束卡、步骤条、草稿纸、提示音
export 'presentation/session_scratch.dart' show SessionScratch;
export 'presentation/tutor_controller.dart'
    show TutorViewState, tutorControllerProvider;
export 'presentation/tutor_reactions.dart' show reactToTutorChange;
export 'presentation/widgets/dialogue_view.dart' show DialogueView;
export 'presentation/widgets/end_tutor_dialog.dart' show confirmEndTutor;
export 'presentation/widgets/problem_explain_button.dart'
    show ProblemExplainButton;
export 'presentation/widgets/tutor_block_actions.dart' show TutorBlockActions;
export 'presentation/widgets/tutor_completion_overlay.dart'
    show TutorCompletionOverlay;
export 'presentation/widgets/tutor_dialogue.dart'
    show TutorDialogueList, TutorFooter;
export 'presentation/widgets/tutor_input_bar.dart'
    show TutorInputBar, TutorQuickReply;
export 'presentation/widgets/tutor_phase_bar.dart' show TutorPhaseBar;
export 'presentation/widgets/tutor_response_overlay.dart'
    show TutorResponseOverlay;
