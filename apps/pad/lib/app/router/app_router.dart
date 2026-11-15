import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../design_system/design_system.dart';
import '../../features/ask/presentation/ask_page.dart';
import '../../features/capture/presentation/camera_capture_page.dart';
import '../../features/capture/presentation/capture_solve_page.dart';
import '../../features/capture/presentation/crop_page.dart';
import '../../features/capture/presentation/handwrite_question_page.dart';
import '../../features/classroom/presentation/classroom_page.dart';
import '../../features/diagnosis/presentation/diagnosis_page.dart';
import '../../features/graph/presentation/graph_page.dart';
import '../../features/history/presentation/conversation_history_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/mistakes/presentation/mistake_book_page.dart';
import '../../features/mistakes/presentation/mistake_detail_view.dart';
import '../../features/mistakes/presentation/mistake_hub_page.dart';
import '../../features/mistakes/presentation/mistake_subjects_page.dart';
import '../../features/onboarding/presentation/onboarding_page.dart';
import '../../features/parent/presentation/parent_dashboard_page.dart';
import '../../features/parent/presentation/parent_gate_controller.dart';
import '../../features/parent/presentation/parent_gate_page.dart';
import '../../features/practice/presentation/kp_page.dart';
import '../../features/practice/presentation/practice_generating_page.dart';
import '../../features/practice/presentation/practice_home_page.dart';
import '../../features/practice/presentation/practice_session_page.dart';
import '../../features/practice/presentation/textbook_page.dart';
import '../../features/review/presentation/review_session_page.dart';
import '../../features/settings/presentation/bank_browser_page.dart';
import '../../features/settings/presentation/me_hub_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/tutor/presentation/explain_page.dart';
import '../../features/tutor/presentation/tutor_session_page.dart';
import '../../features/tutor/presentation/widgets/problem_explain_button.dart';
import '../../shared/circle/circle_source.dart';
import '../../shared/data/profile_repository.dart';
import '../../shared/domain/enums.dart';
import '../../shared/ink/ink_models.dart';
import '../shell/hub_shell.dart';
import 'app_routes.dart';
import 'root_modal_observer.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// 路由表。守卫规则：
/// 1. 没有学生档案 → 首次引导；
/// 2. 家长模式页面未通过 PIN 验证 → PIN 页。
final appRouterProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);

  GoRoute fullScreen(String path, Widget Function(GoRouterState state) build) =>
      GoRoute(
        path: path,
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => CircleBackHandler(child: build(state)),
      );

  /// 学习流程（一组练习）：从底部升起，像翻开一本练习册；返回时快速落下。
  /// "减少动态效果"时直接出现。
  GoRoute riseUp(String path, Widget Function(GoRouterState state) build) =>
      GoRoute(
        path: path,
        parentNavigatorKey: _rootNavigatorKey,
        pageBuilder: (context, state) => CustomTransitionPage<void>(
          key: state.pageKey,
          child: CircleBackHandler(child: build(state)),
          transitionDuration: AppMotion.rise,
          reverseTransitionDuration: AppMotion.normal,
          transitionsBuilder: (context, animation, secondary, child) {
            if (MediaQuery.disableAnimationsOf(context)) return child;
            return SlideTransition(
              position: Tween(begin: const Offset(0, 1), end: Offset.zero)
                  .animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: AppMotion.enter,
                      reverseCurve: AppMotion.exit,
                    ),
                  ),
              child: child,
            );
          },
        ),
      );

  final router = GoRouter(
    observers: [RootModalObserver(ref.read(rootModalProvider.notifier))],
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoutes.home,
    refreshListenable: refresh,
    redirect: (context, state) {
      final location = state.matchedLocation;
      final onboarded = ref.read(currentProfileProvider) != null;
      if (!onboarded) {
        return location == AppRoutes.onboarding ? null : AppRoutes.onboarding;
      }
      if (location == AppRoutes.onboarding) return AppRoutes.home;
      if (location == AppRoutes.parent &&
          !ref.read(parentGateProvider.notifier).isUnlocked) {
        return AppRoutes.parentGate;
      }
      // 复习并入了练习（错题复习）：老的入口跳过去
      if (location == AppRoutes.review) {
        return '${AppRoutes.practice}?tab=review';
      }
      if (location == '${AppRoutes.review}/session') {
        return AppRoutes.reviewSession;
      }
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingPage(),
      ),
      // 五个枢纽页可以左右滑动切换：分支的容器是 HubPager（不是 IndexedStack），
      // 五个分支都预先建好（preload），翻页时相邻的页已经有内容，不会露出空白
      StatefulShellRoute(
        builder: (context, state, shell) =>
            CircleBackHandler(child: HubShell(navigationShell: shell)),
        navigatorContainerBuilder: (context, shell, children) => HubPager(
          currentIndex: shell.currentIndex,
          onChanged: shell.goBranch,
          children: children,
        ),
        branches: [
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: AppRoutes.home,
                builder: (context, state) => const HomePage(),
                routes: [
                  fullScreen(
                    'capture',
                    (state) => CameraCapturePage(
                      openGallery:
                          state.uri.queryParameters['source'] == 'gallery',
                    ),
                  ),
                  fullScreen(
                    'ask',
                    (state) => AskPage(
                      initialQuestion: state.uri.queryParameters['q'],
                    ),
                  ),
                  fullScreen('solve', (_) => const CaptureSolvePage()),
                  fullScreen(
                    'ask-session/:sessionId',
                    (state) => ConversationResumeAskPage(
                      sessionId: state.pathParameters['sessionId']!,
                    ),
                  ),
                  fullScreen('crop', (_) => const CropPage()),
                  fullScreen(
                    'handwrite',
                    // 讲题页草稿纸的「当新题问」把笔迹放在 extra 里带过来
                    (state) => HandwriteQuestionPage(
                      initialStrokes: switch (state.extra) {
                        final List<InkStroke> strokes => strokes,
                        _ => const [],
                      },
                    ),
                  ),
                  fullScreen('diagnosis', (_) => const DiagnosisPage()),
                  fullScreen('classroom', (_) => const ClassroomPage()),
                  fullScreen(
                    'tutor/:sessionId',
                    (state) => TutorSessionPage(
                      sessionId: state.pathParameters['sessionId']!,
                    ),
                  ),
                  fullScreen(
                    'explain/:sessionId',
                    (state) => ExplainPage(
                      sessionId: state.pathParameters['sessionId']!,
                      problem:
                          (state.extra as ProblemExplanationRequest?)?.problem,
                      direct:
                          (state.extra as ProblemExplanationRequest?)?.direct ??
                          false,
                      onShown:
                          (state.extra as ProblemExplanationRequest?)?.onShown,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: AppRoutes.practice,
                builder: (context, state) => PracticeHomePage(
                  initialTab: switch (state.uri.queryParameters['tab']) {
                    'chapters' => PracticeTab.chapters,
                    'review' => PracticeTab.review,
                    _ => PracticeTab.recommend,
                  },
                ),
                routes: [
                  riseUp('session', (_) => const PracticeSessionPage()),
                  fullScreen(
                    'review-session',
                    (_) => const ReviewSessionPage(),
                  ),
                  // 功能区：盖住坞，全屏
                  fullScreen(
                    'kp/:id',
                    (state) => KpPage(kpId: state.pathParameters['id']!),
                  ),
                  fullScreen('textbook', (_) => const TextbookPage()),
                  fullScreen(
                    'generating',
                    (state) => PracticeGeneratingPage(
                      kpId: state.uri.queryParameters['kp'],
                      skillId: state.uri.queryParameters['skill'],
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: AppRoutes.graph,
                builder: (context, state) => const GraphPage(),
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: AppRoutes.mistakes,
                builder: (context, state) => const MistakeHubPage(),
                routes: [
                  // 功能区：列表 + 详情（筛选条件在进入前设好）。要写在 :id 前面
                  fullScreen('subjects', (_) => const MistakeSubjectsPage()),
                  fullScreen(
                    'list',
                    (state) => MistakeBookPage(
                      subject: Subject.values
                          .where(
                            (s) =>
                                s.name == state.uri.queryParameters['subject'],
                          )
                          .firstOrNull,
                    ),
                  ),
                  fullScreen(
                    ':id',
                    (state) => MistakeDetailPage(
                      mistakeId: state.pathParameters['id']!,
                      mistakeIds: state.extra is List<String>
                          ? state.extra as List<String>
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            preload: true,
            routes: [
              GoRoute(
                path: AppRoutes.me,
                builder: (context, state) => const MeHubPage(),
                routes: [
                  fullScreen('settings', (_) => const SettingsPage()),
                  fullScreen(
                    'conversations',
                    (_) => const ConversationHistoryPage(),
                  ),
                  fullScreen(
                    'conversations/:sessionId',
                    (state) => ConversationHistoryPage(
                      sessionId: state.pathParameters['sessionId'],
                    ),
                  ),
                  fullScreen('parent-gate', (_) => const ParentGatePage()),
                  fullScreen('parent', (_) => const ParentDashboardPage()),
                  fullScreen('dev-bank', (_) => const BankBrowserPage()),
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );

  ref.onDispose(() {
    router.dispose();
    refresh.dispose();
  });
  return router;
});

/// 学生档案或家长验证状态变化时，让路由重新执行守卫。
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref
      ..listen(
        currentProfileProvider.select((p) => p != null),
        (_, _) => notifyListeners(),
      )
      ..listen(parentGateProvider, (_, _) => notifyListeners());
  }
}
