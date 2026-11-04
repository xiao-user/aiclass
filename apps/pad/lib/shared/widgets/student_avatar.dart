import 'package:flutter/widgets.dart';

import '../../design_system/design_system.dart';
import '../../l10n/l10n.dart';
import '../domain/student_profile.dart';

ArtSlot _art(StudentAvatar avatar) => switch (avatar) {
  StudentAvatar.boyBlue || StudentAvatar.boySand => ArtSlots.studentBoy,
  StudentAvatar.girlSage || StudentAvatar.girlLilac => ArtSlots.studentGirl,
};

class StudentAvatarView extends StatelessWidget {
  const StudentAvatarView({super.key, required this.avatar});

  final StudentAvatar avatar;

  @override
  Widget build(BuildContext context) =>
      AppAvatar(image: AssetImage(_art(avatar).assetPath));
}

/// 引导和档案编辑共用的头像选择，不收集或推断学生性别。
class StudentAvatarPicker extends StatelessWidget {
  const StudentAvatarPicker({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final StudentAvatar selected;
  final ValueChanged<StudentAvatar> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.s,
    runSpacing: AppSpacing.s,
    children: [
      for (final avatar in StudentAvatar.choices)
        AppAvatarChoice(
          image: AssetImage(_art(avatar).assetPath),
          label: context.l10n.studentAvatarLabel(avatar),
          selected: selected.canonical == avatar,
          onPressed: () => onChanged(avatar),
        ),
    ],
  );
}
