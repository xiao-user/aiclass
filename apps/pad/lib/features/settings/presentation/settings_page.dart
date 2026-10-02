import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/demo_seeder.dart';
import '../../../app/router/app_routes.dart';
import '../../../core/config/app_config.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/storage/app_database.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/data/settings_providers.dart';
import '../../../shared/domain/app_preferences.dart';
import '../../../shared/domain/enums.dart';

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

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navMe)),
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
                        const Icon(Icons.edit_outlined),
                      ],
                    ),
                  ),
                _Section(
                  title: l10n.settingsEyeCare,
                  children: [
                    SwitchListTile(
                      value: prefs.warmFilter,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(warmFilter: v)),
                      title: Text(l10n.settingsWarmFilter),
                      subtitle: Text(l10n.settingsWarmFilterDesc),
                    ),
                    ListTile(
                      title: Text(l10n.settingsTextSize),
                      trailing: SegmentedButton<TextScaleOption>(
                        showSelectedIcon: false,
                        segments: [
                          ButtonSegment(
                            value: TextScaleOption.standard,
                            label: Text(l10n.settingsTextStandard),
                          ),
                          ButtonSegment(
                            value: TextScaleOption.large,
                            label: Text(l10n.settingsTextLarge),
                          ),
                          ButtonSegment(
                            value: TextScaleOption.extraLarge,
                            label: Text(l10n.settingsTextExtraLarge),
                          ),
                        ],
                        selected: {prefs.textScale},
                        onSelectionChanged: (v) =>
                            updatePrefs((p) => p.copyWith(textScale: v.first)),
                      ),
                    ),
                    ListTile(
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
                    SwitchListTile(
                      value: prefs.soundEnabled,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(soundEnabled: v)),
                      title: Text(l10n.settingsSound),
                    ),
                    SwitchListTile(
                      value: prefs.saveProblemImages,
                      onChanged: (v) =>
                          updatePrefs((p) => p.copyWith(saveProblemImages: v)),
                      title: Text(l10n.settingsSaveImages),
                      subtitle: Text(l10n.settingsSaveImagesDesc),
                    ),
                    ListTile(
                      leading: const Icon(Icons.info_outline_rounded),
                      title: Text(l10n.settingsParentVisibility),
                    ),
                  ],
                ),
                _Section(
                  title: l10n.parentTitle,
                  children: [
                    ListTile(
                      leading: const Icon(Icons.family_restroom_rounded),
                      title: Text(l10n.settingsEnterParent),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.parentGate),
                    ),
                  ],
                ),
                _Section(
                  title: l10n.settingsAbout,
                  children: [
                    ListTile(
                      title: Text(l10n.settingsVersion),
                      trailing: Text(config.appVersion),
                    ),
                    ListTile(title: Text(l10n.settingsAgreements)),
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
                TextField(
                  controller: nickname,
                  maxLength: 12,
                  decoration: InputDecoration(
                    labelText: l10n.onboardingNickname,
                  ),
                ),
                const SizedBox(height: AppSpacing.m),
                DropdownMenu<Grade>(
                  label: Text(l10n.onboardingGrade),
                  initialSelection: grade,
                  onSelected: (v) => setState(() => grade = v ?? grade),
                  dropdownMenuEntries: [
                    for (final g in Grade.values)
                      DropdownMenuEntry(value: g, label: l10n.gradeLabel(g)),
                  ],
                ),
                const SizedBox(height: AppSpacing.m),
                DropdownMenu<TextbookEdition>(
                  label: Text(l10n.onboardingTextbook),
                  initialSelection: textbook,
                  onSelected: (v) => setState(() => textbook = v ?? textbook),
                  dropdownMenuEntries: [
                    for (final t in TextbookEdition.values)
                      DropdownMenuEntry(value: t, label: l10n.textbookLabel(t)),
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
        ListTile(
          title: Text(l10n.devServiceMode),
          trailing: SegmentedButton<ServiceMode>(
            segments: [
              ButtonSegment(
                value: ServiceMode.mock,
                label: Text(l10n.devModeMock),
              ),
              ButtonSegment(
                value: ServiceMode.remote,
                label: Text(l10n.devModeRemote),
              ),
            ],
            selected: {mode},
            onSelectionChanged: (v) =>
                ref.read(serviceModeProvider.notifier).select(v.first),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.auto_awesome_outlined),
          title: Text(l10n.devSeedDemo),
          onTap: () async {
            await DemoSeeder(ref.read(appDatabaseProvider)).seed(force: true);
            if (context.mounted) {
              showAppToast(context, l10n.devSeedDone, tone: AppTone.success);
            }
          },
        ),
        ListTile(
          leading: const Icon(Icons.article_outlined),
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
        ListTile(
          leading: Icon(
            Icons.restart_alt_rounded,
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
