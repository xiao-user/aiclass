import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/capture/presentation/camera_capture_page.dart';
import '../../features/capture/presentation/confirm_problem_page.dart';
import '../../features/capture/presentation/crop_page.dart';
import '../../features/capture/presentation/handwrite_question_page.dart';
import '../../features/capture/presentation/page_select_page.dart';
import '../../features/diagnosis/presentation/diagnosis_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/mistakes/presentation/mistake_book_page.dart';
import '../../features/mistakes/presentation/mistake_detail_view.dart';
import '../../features/onboarding/presentation/onboarding_page.dart';
import '../../features/parent/presentation/parent_dashboard_page.dart';
import '../../features/parent/presentation/parent_gate_controller.dart';
import '../../features/parent/presentation/parent_gate_page.dart';
import '../../features/review/presentation/review_page.dart';
import '../../features/review/presentation/review_session_page.dart';
import '../../features/settings/presentation/bank_browser_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/tutor/presentation/tutor_session_page.dart';
import '../../shared/data/profile_repository.dart';
import '../shell/adaptive_shell.dart';
import 'app_routes.dart';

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
        builder: (context, state) => build(state),
      );

  final router = GoRouter(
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
      return null;
    },
    routes: [
      GoRoute(
        path: AppRoutes.onboarding,
        builder: (context, state) => const OnboardingPage(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) =>
            AdaptiveShell(navigationShell: shell),
        branches: [
          StatefulShellBranch(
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
                  fullScreen('crop', (_) => const CropPage()),
                  fullScreen('pick', (_) => const PageSelectPage()),
                  fullScreen('confirm', (_) => const ConfirmProblemPage()),
                  fullScreen('handwrite', (_) => const HandwriteQuestionPage()),
                  fullScreen('diagnosis', (_) => const DiagnosisPage()),
                  fullScreen(
                    'tutor/:sessionId',
                    (state) => TutorSessionPage(
                      sessionId: state.pathParameters['sessionId']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.mistakes,
                builder: (context, state) => const MistakeBookPage(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, state) => MistakeDetailPage(
                      mistakeId: state.pathParameters['id']!,
                    ),
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.review,
                builder: (context, state) => const ReviewPage(),
                routes: [
                  fullScreen('session', (_) => const ReviewSessionPage()),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.me,
                builder: (context, state) => const SettingsPage(),
                routes: [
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
