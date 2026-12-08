import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/demo_seeder.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/config/app_config.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/gateway_endpoint.dart';
import '../../../core/storage/app_database.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/learning_memory_access.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/app_preferences.dart';
import 'gateway_dialog.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final config = ref.watch(appConfigProvider);
    final prefs = ref.watch(preferencesProvider);
    final parent = ref.watch(parentSettingsProvider);
    final updatePrefs = ref.read(preferencesProvider.notifier).update;

    return AppScaffold(
      title: Text(l10n.meHubSettingsTitle),
      body: ListView(
        children: [
          PageBody(
            maxWidth: AppSizes.contentNarrow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Section(
                  index: 0,
                  title: l10n.settingsEyeCare,
                  children: [
                    AppSwitchTile(
                      leading: const Icon(AppIcons.rest),
                      value: prefs.warmFilter,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(warmFilter: v)),
                      title: Text(l10n.settingsWarmFilter),
                    ),
                    AppListTile(
                      leading: const Icon(AppIcons.textSize),
                      title: Text(l10n.settingsTextSize),
                      trailing: AppSegmented<TextScaleOption>(
                        segments: [
                          AppSegment(
                            value: TextScaleOption.standard,
                            label: l10n.settingsTextStandard,
                          ),
                          AppSegment(
                            value: TextScaleOption.large,
                            label: l10n.settingsTextLarge,
                          ),
                          AppSegment(
                            value: TextScaleOption.extraLarge,
                            label: l10n.settingsTextExtraLarge,
                          ),
                        ],
                        selected: prefs.textScale,
                        onChanged: (v) =>
                            updatePrefs((p) => p.copyWith(textScale: v)),
                      ),
                    ),
                    AppListTile(
                      leading: const Icon(AppIcons.timer),
                      title: Text(l10n.settingsBreakReminder),
                      subtitle: Text(l10n.settingsSetByParent),
                      trailing: Text(
                        l10n.minutesValue(parent.breakIntervalMinutes),
                      ),
                    ),
                  ],
                ),
                _Section(
                  index: 1,
                  title: l10n.settingsSoundAndPrivacy,
                  children: [
                    AppSwitchTile(
                      leading: const Icon(AppIcons.sound),
                      value: prefs.soundEnabled && parent.soundAllowed,
                      onChanged: parent.soundAllowed
                          ? (v) =>
                                updatePrefs((p) => p.copyWith(soundEnabled: v))
                          : null,
                      title: Text(l10n.settingsSound),
                      subtitle: Text(
                        parent.soundAllowed
                            ? l10n.settingsSoundDesc
                            : l10n.settingsSoundParentOff,
                      ),
                    ),
                    if (prefs.soundEnabled && parent.soundAllowed)
                      AppListTile(
                        leading: const SizedBox(width: AppIconSizes.m),
                        title: Text(l10n.settingsSoundVolume),
                        trailing: AppSegmented<SoundVolume>(
                          segments: [
                            AppSegment(
                              value: SoundVolume.standard,
                              label: l10n.settingsSoundStandard,
                            ),
                            AppSegment(
                              value: SoundVolume.light,
                              label: l10n.settingsSoundLight,
                            ),
                          ],
                          selected: prefs.soundVolume,
                          onChanged: (v) =>
                              updatePrefs((p) => p.copyWith(soundVolume: v)),
                        ),
                      ),
                    AppSwitchTile(
                      leading: const Icon(AppIcons.haptics),
                      value: prefs.hapticsEnabled,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(hapticsEnabled: v)),
                      title: Text(l10n.settingsHaptics),
                    ),
                    AppSwitchTile(
                      leading: const Icon(AppIcons.gallery),
                      value: prefs.saveProblemImages,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(saveProblemImages: v)),
                      title: Text(l10n.settingsSaveImages),
                      subtitle: Text(l10n.settingsSaveImagesDesc),
                    ),
                    AppListTile(
                      leading: const Icon(AppIcons.info),
                      title: Text(l10n.settingsParentVisibility),
                    ),
                  ],
                ),
                _Section(
                  index: 2,
                  title: l10n.parentTitle,
                  children: [
                    AppListTile(
                      leading: const Icon(AppIcons.family),
                      title: Text(l10n.settingsEnterParent),
                      trailing: const Icon(AppIcons.chevronRight),
                      onTap: () => context.push(AppRoutes.parentGate),
                    ),
                  ],
                ),
                _Section(
                  index: 3,
                  title: l10n.settingsAbout,
                  children: [
                    AppListTile(
                      title: Text(l10n.settingsVersion),
                      trailing: Text(config.fullVersion),
                    ),
                    AppListTile(title: Text(l10n.settingsAgreements)),
                    if (config.isProduction)
                      AppListTile(
                        leading: const Icon(AppIcons.gateway),
                        title: Text(l10n.learningService),
                        onTap: () => showAppDialog<void>(
                          context: context,
                          builder: (context) => const GatewayDialog(),
                        ),
                      ),
                  ],
                ),
                if (config.showDeveloperOptions)
                  const _DeveloperSection(index: 4),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.index,
    required this.title,
    required this.children,
  });

  final int index;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return StaggerIn(
      index: index,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.xs,
                bottom: AppSpacing.s,
              ),
              child: Text(title, style: context.textStyles.titleSmall),
            ),
            AppCard(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
              child: Column(children: children),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeveloperSection extends ConsumerWidget {
  const _DeveloperSection({required this.index});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mode = ref.watch(serviceModeProvider);
    return _Section(
      index: index,
      title: l10n.devTitle,
      children: [
        AppListTile(
          title: Text(l10n.devServiceMode),
          trailing: AppSegmented<ServiceMode>(
            segments: [
              AppSegment(value: ServiceMode.mock, label: l10n.devModeMock),
              AppSegment(value: ServiceMode.remote, label: l10n.devModeRemote),
            ],
            selected: mode,
            onChanged: (v) => ref.read(serviceModeProvider.notifier).select(v),
          ),
        ),
        AppListTile(
          leading: const Icon(AppIcons.gateway),
          title: Text(l10n.devGateway),
          subtitle: Text(ref.watch(gatewayEndpointProvider).baseUrl),
          onTap: () => showAppDialog<void>(
            context: context,
            builder: (context) => const GatewayDialog(),
          ),
        ),
        if (mode == ServiceMode.remote)
          AppListTile(
            leading: const Icon(AppIcons.questionBank),
            title: Text(l10n.devBank),
            subtitle: Text(l10n.devBankDesc),
            onTap: () => context.push(AppRoutes.devBank),
          ),
        AppListTile(
          leading: const Icon(AppIcons.ai),
          title: Text(l10n.devSeedDemo),
          onTap: () async {
            await DemoSeeder(ref.read(appDatabaseProvider)).seed(force: true);
            if (context.mounted) {
              showAppToast(context, l10n.devSeedDone, tone: AppTone.success);
            }
          },
        ),
        AppListTile(
          leading: const Icon(AppIcons.log),
          title: Text(l10n.devLogs),
          onTap: () => showAppDialog<void>(
            context: context,
            builder: (context) => AppDialog(
              title: l10n.devLogs,
              maxWidth: AppSizes.dialogWide,
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 480),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final r in AppLogger.recent.reversed)
                      Text(
                        '${r.time.toIso8601String().substring(11, 19)} '
                        '${r.level.name} ${r.loggerName}: ${r.message}',
                        style: context.textStyles.bodySmall,
                      ),
                  ],
                ),
              ),
              actions: [
                AppButton.text(
                  onPressed: () => Navigator.pop(context),
                  label: l10n.commonClose,
                ),
              ],
            ),
          ),
        ),
        AppListTile(
          leading: Icon(
            AppIcons.reset,
            color: context.tone(AppTone.danger).accent,
          ),
          title: Text(l10n.devReset),
          subtitle: Text(l10n.devResetDesc),
          onTap: () async {
            final memory = ref.read(learningMemoryAccessProvider);
            final database = ref.read(appDatabaseProvider);
            final images = ref.read(problemImageStoreProvider);
            final profile = ref.read(currentProfileProvider.notifier);
            await memory?.forget();
            await database.clearAll();
            await images.deleteAll();
            if (context.mounted) profile.reset();
          },
        ),
      ],
    );
  }
}
