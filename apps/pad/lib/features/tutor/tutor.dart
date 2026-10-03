/// 讲题功能的公开接口。其他功能只能通过这个文件使用讲题模块。
library;

export 'data/tutor_providers.dart'
    show
        prepareTutorProvider,
        recentSessionsProvider,
        resumableSessionProvider,
        tutorSessionRepositoryProvider;
export 'domain/tutor_protocol.dart' show SessionOutcome, TutorPhase;
export 'domain/tutor_repositories.dart' show TutorSessionRepository;
export 'domain/tutor_session.dart' show TutorSession;
