import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/student_profile.dart';
import '../../../shared/widgets/student_avatar.dart';

/// 修改档案：昵称、年级、教材。保存后立即生效（首页的问候、练习的年级都跟着变）。
Future<void> showEditProfileDialog(BuildContext context, WidgetRef ref) async {
  final profile = ref.read(currentProfileProvider);
  if (profile == null) return;
  // 弹窗关闭之后才用：先取好
  final notifier = ref.read(currentProfileProvider.notifier);
  final edited = await showAppDialog<StudentProfile>(
    context: context,
    builder: (context) => _EditProfileDialog(profile: profile),
  );
  if (edited != null) await notifier.save(edited);
}

/// 输入框的控制器归这个弹窗自己管：弹窗关闭有退出动画，动画没走完时输入框还在用它，
/// 所以要等弹窗真的消失（`dispose`）再释放。
class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.profile});

  final StudentProfile profile;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  late final TextEditingController _nickname = TextEditingController(
    text: widget.profile.nickname,
  );
  late Grade _grade = widget.profile.grade;
  late final TextEditingController _className = TextEditingController(
    text: widget.profile.className,
  );
  late StudentAvatar _avatar = widget.profile.avatar;
  late TextbookEdition _textbook = widget.profile.textbook;

  @override
  void dispose() {
    _nickname.dispose();
    _className.dispose();
    super.dispose();
  }

  void _save() {
    final name = _nickname.text.trim();
    Navigator.pop(
      context,
      widget.profile.copyWith(
        nickname: name.isEmpty ? widget.profile.nickname : name,
        grade: _grade,
        className: _className.text.trim(),
        avatar: _avatar,
        textbook: _textbook,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDialog(
      title: l10n.settingsEditProfile,
      maxWidth: AppSizes.dialogWide,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.studentAvatarTitle, style: context.textStyles.titleSmall),
            const SizedBox(height: AppSpacing.s),
            StudentAvatarPicker(
              selected: _avatar,
              onChanged: (avatar) => setState(() => _avatar = avatar),
            ),
            const SizedBox(height: AppSpacing.l),
            AppTextField(
              controller: _nickname,
              maxLength: 12,
              label: l10n.onboardingNickname,
            ),
            const SizedBox(height: AppSpacing.l),
            AppTextField(
              controller: _className,
              maxLength: 12,
              label: l10n.studentClassName,
              hint: l10n.studentClassHint,
            ),
            const SizedBox(height: AppSpacing.l),
            Text(l10n.onboardingGrade, style: context.textStyles.titleSmall),
            const SizedBox(height: AppSpacing.s),
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                for (final g in Grade.values)
                  AppChip(
                    label: l10n.gradeLabel(g),
                    selected: _grade == g,
                    onPressed: () => setState(() => _grade = g),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.l),
            Text(l10n.onboardingTextbook, style: context.textStyles.titleSmall),
            const SizedBox(height: AppSpacing.s),
            Wrap(
              spacing: AppSpacing.s,
              runSpacing: AppSpacing.s,
              children: [
                for (final t in TextbookEdition.values)
                  AppChip(
                    label: l10n.textbookLabel(t),
                    selected: _textbook == t,
                    onPressed: () => setState(() => _textbook = t),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        AppButton.text(
          onPressed: () => Navigator.pop(context),
          label: l10n.commonCancel,
        ),
        AppButton.primary(
          size: AppButtonSize.medium,
          onPressed: _save,
          label: l10n.commonSave,
        ),
      ],
    );
  }
}
