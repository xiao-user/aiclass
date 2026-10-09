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
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/app_preferences.dart';
import '../../../shared/domain/enums.dart';
import 'gateway_dialog.dart';

/// 我的与设置（docs/product/features/settings.md）。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final config = ref.watch(appConfigProvider);
    final prefs = ref.watch(preferencesProvider);
    final parent = ref.watch(parentSettingsProvider);
    final profile = ref.watch(currentProfileProvider);
    final updatePrefs = ref.read(preferencesProvider.notifier).update;

    return AppScaffold(
      title: Text(l10n.navMe),
      body: ListView(
        children: [
          PageBody(
            maxWidth: AppSizes.contentNarrow,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (profile != null)
                  AppCard(
                    onTap: () => _editProfile(context, ref),
                    child: Row(
                      children: [
                        AppAvatar(
                          initial: profile.nickname.characters.firstOrNull,
                        ),
                        const SizedBox(width: AppSpacing.l),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.nickname,
                                style: context.textStyles.titleLarge,
                              ),
                              Text(
                                '${l10n.gradeLabel(profile.grade)} · ${l10n.textbookLabel(profile.textbook)}',
                                style: context.textStyles.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                        const Icon(AppIcons.edit),
                      ],
                    ),
                  ),
                _Section(
                  title: l10n.settingsEyeCare,
                  children: [
                    AppSwitchTile(
                      value: prefs.warmFilter,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(warmFilter: v)),
                      title: Text(l10n.settingsWarmFilter),
                      subtitle: Text(l10n.settingsWarmFilterDesc),
                    ),
                    AppListTile(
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
                      title: Text(l10n.settingsBreakReminder),
                      subtitle: Text(l10n.settingsSetByParent),
                      trailing: Text(
                        l10n.minutesValue(parent.breakIntervalMinutes),
                      ),
                    ),
                  ],
                ),
                _Section(
                  title: l10n.settingsSoundAndPrivacy,
                  children: [
                    AppSwitchTile(
                      value: prefs.soundEnabled,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(soundEnabled: v)),
                      title: Text(l10n.settingsSound),
                      subtitle: Text(l10n.settingsSoundDesc),
                    ),
                    if (prefs.soundEnabled)
                      AppListTile(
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
                      value: prefs.hapticsEnabled,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(hapticsEnabled: v)),
                      title: Text(l10n.settingsHaptics),
                      subtitle: Text(l10n.settingsHapticsDesc),
                    ),
                    AppSwitchTile(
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
                  title: l10n.settingsAbout,
                  children: [
                    AppListTile(
                      title: Text(l10n.settingsVersion),
                      trailing: Text(config.appVersion),
                    ),
                    AppListTile(title: Text(l10n.settingsAgreements)),
                  ],
                ),
                if (config.showDeveloperOptions) const _DeveloperSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _editProfile(BuildContext context, WidgetRef ref) async {
    final profile = ref.read(currentProfileProvider);
    if (profile == null) return;
    final l10n = context.l10n;
    final nickname = TextEditingController(text: profile.nickname);
    var grade = profile.grade;
    var textbook = profile.textbook;
    final saved = await showAppDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AppDialog(
          title: l10n.settingsEditProfile,
          maxWidth: AppSizes.dialogWide,
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppTextField(
                  controller: nickname,
                  maxLength: 12,
                  label: l10n.onboardingNickname,
                ),
                const SizedBox(height: AppSpacing.l),
                Text(
                  l10n.onboardingGrade,
                  style: context.textStyles.titleSmall,
                ),
                const SizedBox(height: AppSpacing.s),
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    for (final g in Grade.values)
                      AppChip(
                        label: l10n.gradeLabel(g),
                        selected: grade == g,
                        onPressed: () => setState(() => grade = g),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.l),
                Text(
                  l10n.onboardingTextbook,
                  style: context.textStyles.titleSmall,
                ),
                const SizedBox(height: AppSpacing.s),
                Wrap(
                  spacing: AppSpacing.s,
                  runSpacing: AppSpacing.s,
                  children: [
                    for (final t in TextbookEdition.values)
                      AppChip(
                        label: l10n.textbookLabel(t),
                        selected: textbook == t,
                        onPressed: () => setState(() => textbook = t),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            AppButton.text(
              onPressed: () => Navigator.pop(context, false),
              label: l10n.commonCancel,
            ),
            AppButton.primary(
              size: AppButtonSize.medium,
              onPressed: () => Navigator.pop(context, true),
              label: l10n.commonSave,
            ),
          ],
        ),
      ),
    );
    final name = nickname.text.trim();
    nickname.dispose();
    if (saved != true) return;
    await ref
        .read(currentProfileProvider.notifier)
        .save(
          profile.copyWith(
            nickname: name.isEmpty ? profile.nickname : name,
            grade: grade,
            textbook: textbook,
          ),
        );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
    );
  }
}

/// 开发者选项：切换模拟 / 远程服务、重新填充示例数据、清空数据、查看日志。
class _DeveloperSection extends ConsumerWidget {
  const _DeveloperSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final mode = ref.watch(serviceModeProvider);
    return _Section(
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
            await ref.read(appDatabaseProvider).clearAll();
            await ref.read(problemImageStoreProvider).deleteAll();
            ref.read(currentProfileProvider.notifier).reset();
          },
        ),
      ],
    );
  }
}
