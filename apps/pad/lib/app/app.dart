import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/l10n.dart';
import '../shared/data/settings_providers.dart';
import '../shared/eye_care/eye_care_overlay.dart';
import '../shared/feedback/feedback_providers.dart';
import 'app_lifecycle_host.dart';
import 'circle_ask_host.dart';
import 'classroom_discovery_host.dart';
import 'display_metrics_reporter.dart';
import 'learning_sync_host.dart';
import 'perf_host.dart';
import 'router/app_router.dart';

class AiClassApp extends ConsumerWidget {
  const AiClassApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final textScale = ref.watch(preferencesProvider.select((p) => p.textScale));
    final warmFilter = ref.watch(
      preferencesProvider.select((p) => p.warmFilter),
    );

    return MaterialApp.router(
      onGenerateTitle: (context) => context.l10n.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: [
        AppLocalizations.delegate,
        ...AppDesignScope.localizationsDelegates,
      ],
      routerConfig: router,
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return AppLifecycleHost(
          child: PerfHost(
            child: DisplayMetricsReporter(
              child: LearningSyncHost(
                child: MediaQuery(
                  data: media.copyWith(
                    textScaler: TextScaler.linear(
                      media.textScaler.scale(1) * textScale.factor,
                    ),
                  ),
                  child: AppDesignScope(
                    feedback: ref.watch(appFeedbackProvider),
                    child: Stack(
                      children: [
                        ClassroomDiscoveryHost(
                          router: router,
                          child: CircleAskHost(
                            router: router,
                            child: child ?? const SizedBox.expand(),
                          ),
                        ),
                        if (warmFilter)
                          IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: AppPalette.warmFilter.withValues(
                                  alpha: 0.14,
                                ),
                                backgroundBlendMode: BlendMode.multiply,
                              ),
                              child: const SizedBox.expand(),
                            ),
                          ),
                        const EyeCareOverlay(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
