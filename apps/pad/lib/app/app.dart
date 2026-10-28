import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/l10n.dart';
import '../shared/data/settings_providers.dart';
import '../shared/eye_care/eye_care_overlay.dart';
import '../shared/feedback/feedback_providers.dart';
import 'app_lifecycle_host.dart';
import 'circle_ask_host.dart';
import 'display_metrics_reporter.dart';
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
      // 固定简体中文：避免安卓上因系统语言不同而使用日文字形显示汉字
      locale: const Locale('zh', 'CN'),
      supportedLocales: AppLocalizations.supportedLocales,
      // 系统文案（Material / Cupertino / Widgets / forui）用设计系统给的那一组；
      // 生成的 AppLocalizations.localizationsDelegates 里是旧版框架里的那一套，不能用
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
                      CircleAskHost(
                        router: router,
                        child: child ?? const SizedBox.expand(),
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
        );
      },
    );
  }
}
