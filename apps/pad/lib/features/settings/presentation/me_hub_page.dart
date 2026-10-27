import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router/app_routes.dart';
import '../../../core/config/app_config.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/eye_care/eye_care_controller.dart';
import 'profile_dialog.dart';

/// 我的（枢纽页，docs/product/features/settings.md、06-hub-style.md 第 4.5 节）：
/// 档案（主推，点开修改）+ 设置 / 家长模式 / 关于（开发版还有开发者）几个块，一屏装得下，不滚动。
/// 点块进入设置（功能区，原来的设置列表）、家长模式（要 PIN）。
class MeHubPage extends ConsumerWidget {
  const MeHubPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final profile = ref.watch(currentProfileProvider);
    final config = ref.watch(appConfigProvider);
    final minutes = ref.watch(eyeCareProvider.select((s) => s.todayMinutes));

    return Column(
      children: [
        HubTopBar(title: l10n.navMe),
        Expanded(
          child: HubMosaic(
            arrangement: HubMosaicArrangement.centered,
            hero: profile == null
                ? null
                : HubHeroBlock(
                    art: const HubIllustration(asset: HubAssets.me),
                    hue: HubHue.cyan,
                    tag: HubPill(
                      icon: AppIcons.learn,
                      label:
                          '${l10n.gradeLabel(profile.grade)} · ${l10n.textbookLabel(profile.textbook)}',
                    ),
                    title: profile.nickname,
                    body: l10n.homeTodayMinutes(minutes),
                    ring: AppAvatar(
                      initial: profile.nickname.characters.firstOrNull,
                    ),
                    semanticsLabel:
                        '${profile.nickname}，${l10n.settingsEditProfile}',
                    onTap: () => showEditProfileDialog(context, ref),
                  ),
            blocks: [
              HubSummaryPanel(
                onTap: () => context.push(AppRoutes.settings),
                builder: (context, inner) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    HubSummaryRow(
                      icon: AppIcons.settings,
                      title: l10n.meHubSettingsTitle,
                      value: config.showDeveloperOptions ? l10n.devTitle : null,
                      onTap: () => context.push(AppRoutes.settings),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    HubSummaryRow(
                      icon: AppIcons.ai,
                      title: l10n.historyTitle,
                      onTap: () => context.push(AppRoutes.conversations),
                    ),
                    const SizedBox(height: AppSpacing.m),
                    HubSummaryRow(
                      icon: AppIcons.info,
                      title: l10n.settingsAbout,
                      value: l10n.meHubAboutBody(config.appVersion),
                    ),
                  ],
                ),
              ),
              HubBlock(
                hue: HubHue.rose,
                backgroundArt: ArtSlots.meParent,
                icon: AppIcons.family,
                title: l10n.parentTitle,
                onTap: () => context.push(AppRoutes.parentGate),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
