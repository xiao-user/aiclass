import 'dart:async';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/data/parent_pin_service.dart';
import 'qr_scanner.dart';

/// 扫码加入：取景框；扫不了（相机不能用、模拟器）时粘贴加入链接。
class ClassroomJoinView extends StatefulWidget {
  const ClassroomJoinView({super.key, required this.onLink});

  final ValueChanged<cp.JoinLink> onLink;

  @override
  State<ClassroomJoinView> createState() => _ClassroomJoinViewState();
}

class _ClassroomJoinViewState extends State<ClassroomJoinView> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _paste() {
    final link = cp.JoinLink.parse(_text.text);
    if (link == null) {
      setState(() => _error = context.l10n.classroomBadLink);
      return;
    }
    widget.onLink(link);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      child: PageBody(
        maxWidth: AppSizes.practiceAnswerWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SizedBox(
                width: AppSizes.classroomScanner,
                child: ClassroomQrScanner(onLink: widget.onLink),
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            AppTextField(
              controller: _text,
              hint: l10n.classroomPasteHint,
              errorText: _error,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => _paste(),
            ),
            const SizedBox(height: AppSpacing.m),
            AppButton.secondary(
              label: l10n.classroomPasteAction,
              onPressed: _paste,
            ),
          ],
        ),
      ),
    );
  }
}

/// 第一次加入这块大屏：输座号 → 家长输 PIN 确认（G 第 2 节）→ 报给老师。
class ClassroomSeatView extends ConsumerStatefulWidget {
  const ClassroomSeatView({super.key, required this.onSeat});

  final ValueChanged<String> onSeat;

  @override
  ConsumerState<ClassroomSeatView> createState() => _ClassroomSeatViewState();
}

class _ClassroomSeatViewState extends ConsumerState<ClassroomSeatView> {
  final _seat = TextEditingController();
  bool _confirming = false;

  @override
  void dispose() {
    _seat.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final seat = _seat.text.trim();
    if (seat.isEmpty || _confirming) return;
    setState(() => _confirming = true);
    try {
      final pins = ref.read(parentPinServiceProvider);
      final hasPin = await pins.hasPin();
      if (!mounted) return;
      if (!hasPin) {
        showAppToast(
          context,
          context.l10n.classroomParentNoPin,
          tone: AppTone.hint,
          icon: AppIcons.family,
        );
        return;
      }
      final ok = await showAppDialog<bool>(
        context: context,
        builder: (_) => _ParentConfirmDialog(pins: pins),
      );
      if (ok == true && mounted) widget.onSeat(seat);
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      child: PageBody(
        maxWidth: AppSizes.practiceAnswerWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.classroomSeatTitle, style: context.textStyles.titleLarge),
            const SizedBox(height: AppSpacing.xl),
            AppTextField(
              controller: _seat,
              hint: l10n.classroomSeatHint,
              autofocus: true,
              maxLength: 8,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z-]')),
              ],
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => unawaited(_join()),
            ),
            const SizedBox(height: AppSpacing.l),
            AppButton.primary(
              label: l10n.classroomSeatAction,
              loading: _confirming,
              onPressed: _seat.text.trim().isEmpty
                  ? null
                  : () => unawaited(_join()),
            ),
          ],
        ),
      ),
    );
  }
}

class _ParentConfirmDialog extends StatefulWidget {
  const _ParentConfirmDialog({required this.pins});

  final ParentPinService pins;

  @override
  State<_ParentConfirmDialog> createState() => _ParentConfirmDialogState();
}

class _ParentConfirmDialogState extends State<_ParentConfirmDialog> {
  final _pad = GlobalKey<PinPadState>();
  String? _error;
  bool _checking = false;

  Future<void> _verify(String pin) async {
    setState(() => _checking = true);
    final ok = await widget.pins.verify(pin);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    _pad.currentState?.clear();
    setState(() {
      _checking = false;
      _error = context.l10n.classroomParentWrong;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDialog(
      icon: AppIcons.family,
      title: l10n.classroomParentTitle,
      message: l10n.classroomParentMessage,
      content: PinPad(
        key: _pad,
        enabled: !_checking,
        errorText: _error,
        backspaceLabel: l10n.commonDelete,
        onCompleted: (pin) => unawaited(_verify(pin)),
      ),
      actions: [
        AppButton.text(
          label: l10n.commonCancel,
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ],
    );
  }
}
