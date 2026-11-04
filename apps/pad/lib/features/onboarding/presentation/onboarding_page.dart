import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/storage/app_database.dart';
import '../../../core/storage/settings_store.dart';
import '../../../core/utils/clock.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/data/parent_pin_service.dart';
import '../../../shared/data/profile_repository.dart';
import '../../../shared/domain/enums.dart';
import '../../../shared/domain/student_profile.dart';
import '../../../shared/widgets/student_avatar.dart';

/// 引导进度草稿：中途退出后回来停在同一步。
final _draftStoreProvider = Provider<SettingsStore<Map<String, dynamic>>>(
  (ref) => SettingsStore(
    database: ref.watch(appDatabaseProvider),
    key: 'onboarding_draft',
    fromJson: (json) => json,
    toJson: (value) => value,
    defaults: const {},
  ),
);

/// 首次使用引导（docs/product/features/onboarding.md）：欢迎 → 学生档案 → 家长设置 → 完成。
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  static const _stepCount = 4;

  final _nickname = TextEditingController();
  final _className = TextEditingController();
  StudentAvatar _avatar = StudentAvatar.boyBlue;
  final _padKey = GlobalKey<PinPadState>();
  final _startedAt = DateTime.now();

  int _step = 0;
  Grade? _grade;
  TextbookEdition? _textbook;
  String? _firstPin;
  bool _pinSet = false;
  bool _consent = false;
  String? _pinError;

  @override
  void initState() {
    super.initState();
    unawaited(_restoreDraft());
  }

  @override
  void dispose() {
    _nickname.dispose();
    _className.dispose();
    super.dispose();
  }

  Future<void> _restoreDraft() async {
    final draft = await ref.read(_draftStoreProvider).load();
    final hasPin = await ref.read(parentPinServiceProvider).hasPin();
    if (!mounted) return;
    setState(() {
      _step = (draft['step'] as int?) ?? 0;
      _nickname.text = (draft['nickname'] as String?) ?? '';
      _className.text = (draft['className'] as String?) ?? '';
      _avatar =
          StudentAvatar.values
              .where((a) => a.name == draft['avatar'])
              .firstOrNull ??
          StudentAvatar.boyBlue;
      _grade = Grade.values.where((g) => g.name == draft['grade']).firstOrNull;
      _textbook = TextbookEdition.values
          .where((t) => t.name == draft['textbook'])
          .firstOrNull;
      _pinSet = hasPin && _step >= 2;
    });
    ref.read(analyticsProvider).track('onboarding_step_view', {'step': _step});
  }

  Future<void> _saveDraft() => ref.read(_draftStoreProvider).save({
    'step': _step,
    'nickname': _nickname.text,
    'className': _className.text,
    'avatar': _avatar.name,
    'grade': _grade?.name,
    'textbook': _textbook?.name,
  });

  bool get _canContinue => switch (_step) {
    1 => _grade != null && _textbook != null,
    2 => _pinSet && _consent,
    _ => true,
  };

  Future<void> _next() async {
    if (_step == _stepCount - 1) {
      await _finish();
      return;
    }
    setState(() => _step++);
    ref.read(analyticsProvider).track('onboarding_step_view', {'step': _step});
    await _saveDraft();
  }

  void _back() {
    if (_step == 0) return;
    setState(() => _step--);
    unawaited(_saveDraft());
  }

  Future<void> _onPin(String pin) async {
    final l10n = context.l10n;
    if (_firstPin == null) {
      setState(() {
        _firstPin = pin;
        _pinError = null;
      });
      _padKey.currentState?.clear();
      return;
    }
    if (_firstPin != pin) {
      setState(() {
        _firstPin = null;
        _pinError = l10n.pinMismatch;
      });
      _padKey.currentState?.clear();
      return;
    }
    await ref.read(parentPinServiceProvider).setPin(pin);
    if (mounted) setState(() => _pinSet = true);
  }

  Future<void> _finish() async {
    final l10n = context.l10n;
    final now = ref.read(clockProvider).now();
    final nickname = _nickname.text.trim();
    final profile = StudentProfile(
      id: newId(),
      nickname: nickname.isEmpty ? l10n.defaultNickname : nickname,
      grade: _grade ?? Grade.grade7,
      textbook: _textbook ?? TextbookEdition.pep,
      createdAt: now,
      className: _className.text.trim(),
      avatar: _avatar,
    );
    ref.read(analyticsProvider).track('onboarding_complete', {
      'grade': profile.grade.name,
      'textbook': profile.textbook.name,
      'duration_s': DateTime.now().difference(_startedAt).inSeconds,
    });
    await ref.read(_draftStoreProvider).save(const {});
    // 保存档案后路由守卫会自动跳转到首页
    await ref.read(currentProfileProvider.notifier).save(profile);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppScaffold(
      showHeader: false,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSizes.contentNarrow),
            child: Padding(
              padding: AppInsets.cardRoomy,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SegmentedProgress(
                    semanticsLabel: l10n.onboardingProgress(
                      _step + 1,
                      _stepCount,
                    ),
                    segments: [
                      for (var i = 0; i < _stepCount; i++)
                        if (i < _step)
                          SegmentState.success
                        else if (i == _step)
                          SegmentState.current
                        else
                          SegmentState.pending,
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Expanded(
                    // 欢迎页和完成页在大屏上垂直居中；表单类步骤从顶部开始
                    child: LayoutBuilder(
                      builder: (context, constraints) => SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Align(
                            alignment: _step == 0 || _step == _stepCount - 1
                                ? Alignment.center
                                : Alignment.topCenter,
                            // key 随步骤变：换一步时里面的入场动画从头来一遍
                            child: KeyedSubtree(
                              key: ValueKey(_step),
                              child: switch (_step) {
                                0 => _welcome(context),
                                1 => _profile(context),
                                2 => _parent(context),
                                _ => _done(context),
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.l),
                  _bottomBar(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// 欢迎页和完成页只有一个按钮，居中；表单步骤是「返回」在左、「下一步」在右。
  Widget _bottomBar(BuildContext context) {
    final l10n = context.l10n;
    final label = switch (_step) {
      0 => l10n.onboardingStart,
      3 => l10n.onboardingEnter,
      _ => l10n.commonNext,
    };
    final onlyButton = _step == 0 || _step == _stepCount - 1;
    if (onlyButton) {
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppSizes.primaryActionMaxWidth,
          ),
          child: AppButton.primary(
            expand: true,
            onPressed: _canContinue ? _next : null,
            label: label,
          ),
        ),
      );
    }
    return Row(
      children: [
        AppButton.text(onPressed: _back, label: l10n.commonBack),
        const Spacer(),
        AppButton.primary(onPressed: _canContinue ? _next : null, label: label),
      ],
    );
  }

  Widget _welcome(BuildContext context) {
    final l10n = context.l10n;
    final brand = context.tone(AppTone.brand);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopIn(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: brand.container,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: AppIconSizes.hero,
              child: Icon(
                AppIcons.learn,
                size: AppIconSizes.xl,
                color: brand.onContainer,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        StaggerIn(
          index: 1,
          child: Text(
            l10n.onboardingWelcomeTitle,
            style: context.textStyles.headlineMedium,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        StaggerIn(
          index: 2,
          child: Text(
            l10n.onboardingWelcomeMessage,
            style: context.textStyles.bodyLarge,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }

  Widget _profile(BuildContext context) {
    final l10n = context.l10n;
    final wide = context.windowSize.atLeastMedium;
    Widget grid(List<Widget> tiles) => GridView.count(
      crossAxisCount: wide ? 3 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.s,
      crossAxisSpacing: AppSpacing.s,
      childAspectRatio: 3.2,
      children: tiles,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        StaggerIn(
          index: 0,
          child: Text(
            l10n.onboardingProfileTitle,
            style: context.textStyles.headlineSmall,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        StaggerIn(
          index: 1,
          child: AppTextField(
            controller: _nickname,
            maxLength: 12,
            label: l10n.onboardingNickname,
            hint: l10n.defaultNickname,
          ),
        ),
        const SizedBox(height: AppSpacing.l),
        AppTextField(
          controller: _className,
          maxLength: 12,
          label: l10n.studentClassName,
          hint: l10n.studentClassHint,
        ),
        const SizedBox(height: AppSpacing.l),
        Text(l10n.studentAvatarTitle, style: context.textStyles.titleMedium),
        const SizedBox(height: AppSpacing.s),
        StudentAvatarPicker(
          selected: _avatar,
          onChanged: (avatar) => setState(() => _avatar = avatar),
        ),
        const SizedBox(height: AppSpacing.l),
        StaggerIn(
          index: 2,
          child: Text(
            l10n.onboardingGrade,
            style: context.textStyles.titleMedium,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        StaggerIn(
          index: 3,
          child: grid([
            for (final grade in Grade.values)
              ChoiceTile(
                title: Text(l10n.gradeLabel(grade)),
                selected: _grade == grade,
                onTap: () => setState(() => _grade = grade),
              ),
          ]),
        ),
        const SizedBox(height: AppSpacing.l),
        StaggerIn(
          index: 4,
          child: Text(
            l10n.onboardingTextbook,
            style: context.textStyles.titleMedium,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        StaggerIn(
          index: 5,
          child: grid([
            for (final textbook in TextbookEdition.values)
              ChoiceTile(
                title: Text(l10n.textbookLabel(textbook)),
                selected: _textbook == textbook,
                onTap: () => setState(() => _textbook = textbook),
              ),
          ]),
        ),
      ],
    );
  }

  Widget _parent(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StaggerIn(
          index: 0,
          child: Text(
            l10n.onboardingParentTitle,
            style: context.textStyles.headlineSmall,
          ),
        ),
        const SizedBox(height: AppSpacing.s),
        StaggerIn(
          index: 1,
          child: Text(
            l10n.onboardingParentMessage,
            style: context.textStyles.bodyLarge,
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        if (_pinSet)
          AppCallout(tone: AppTone.success, message: l10n.onboardingPinDone)
        else
          Column(
            children: [
              Text(
                _firstPin == null ? l10n.pinSetTitle : l10n.pinConfirmTitle,
                style: context.textStyles.titleMedium,
              ),
              const SizedBox(height: AppSpacing.m),
              PinPad(
                key: _padKey,
                errorText: _pinError,
                backspaceLabel: l10n.commonDelete,
                onCompleted: _onPin,
              ),
            ],
          ),
        const SizedBox(height: AppSpacing.l),
        AppCheckboxTile(
          value: _consent,
          onChanged: (value) => setState(() => _consent = value),
          title: Text(l10n.onboardingConsent),
          subtitle: Text(l10n.onboardingConsentDetail),
        ),
      ],
    );
  }

  Widget _done(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // 里程碑：档案建好了，可以开始了
        const MilestoneBadge(),
        const SizedBox(height: AppSpacing.xl),
        StaggerIn(
          index: 2,
          child: Text(
            l10n.onboardingDoneTitle,
            style: context.textStyles.headlineMedium,
            textAlign: TextAlign.center,
          ),
        ),
        const SizedBox(height: AppSpacing.m),
        StaggerIn(
          index: 3,
          child: Text(
            l10n.onboardingDoneMessage,
            style: context.textStyles.bodyLarge,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
