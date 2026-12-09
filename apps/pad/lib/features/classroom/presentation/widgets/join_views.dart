import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import 'qr_scanner.dart';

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

class ClassroomSeatView extends ConsumerStatefulWidget {
  const ClassroomSeatView({super.key, required this.onSeat});

  final ValueChanged<String> onSeat;

  @override
  ConsumerState<ClassroomSeatView> createState() => _ClassroomSeatViewState();
}

class _ClassroomSeatViewState extends ConsumerState<ClassroomSeatView> {
  final _seat = TextEditingController();

  @override
  void dispose() {
    _seat.dispose();
    super.dispose();
  }

  void _join() {
    final seat = _seat.text.trim();
    if (seat.isEmpty) return;
    widget.onSeat(seat);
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
              onSubmitted: (_) => _join(),
            ),
            const SizedBox(height: AppSpacing.l),
            AppButton.primary(
              label: l10n.classroomSeatAction,
              onPressed: _seat.text.trim().isEmpty ? null : _join,
            ),
          ],
        ),
      ),
    );
  }
}
