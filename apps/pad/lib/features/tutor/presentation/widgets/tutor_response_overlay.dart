import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../../../shared/circle/circle_source.dart';
import '../../domain/tutor_protocol.dart';
import '../tutor_controller.dart';
import 'tutor_choice_list.dart';

/// Lives at the page root, so the existing AI action panel spans both columns.
class TutorResponseOverlay extends ConsumerWidget {
  const TutorResponseOverlay({
    super.key,
    required this.sessionId,
    required this.child,
    this.onSend,
    this.held = false,
  });
  final String? sessionId;
  final Widget child;
  final VoidCallback? onSend;

  /// 草稿纸开着：作答面板先不出现，免得盖住学生正在写的画布，收纸后再出现。
  final bool held;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = sessionId;
    final vm = id == null ? null : ref.watch(tutorControllerProvider(id));
    final session = vm?.session;
    final choices = session?.awaiting.kind == AwaitingKind.choice
        ? session!.awaiting.choices
        : const <InputChoice>[];
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final visible =
        vm != null &&
        !vm.responding &&
        session != null &&
        !session.abandoned &&
        session.outcome == null &&
        choices.isNotEmpty &&
        !keyboardOpen &&
        !held;
    final dockKey = ValueKey(
      '$id/${session?.turns.lastOrNull?.id}/${choices.map((c) => '${c.key}:${c.text}').join('|')}',
    );
    final safe = MediaQuery.paddingOf(context);
    return CircleSource(
      content: CircleContent(
        id: 'tutor:$id',
        text: session == null
            ? ''
            : '${session.problem.stem}\n${session.turns.reversed.take(6).toList().reversed.expand((t) => t.blocks).map((b) => b.toJson()['markdown']).whereType<String>().join('\n')}',
        onAsk: session == null || session.outcome != null || session.abandoned
            ? null
            : (text) async {
                if (!context.mounted) return false;
                final current = ref.read(tutorControllerProvider(id!)).session;
                if (current == null || current.isCompleted) return false;
                onSend?.call();
                ref
                    .read(tutorControllerProvider(id).notifier)
                    .send(
                      StudentInput.command(
                        command: TutorCommand.dontUnderstand,
                        focusText: text,
                      ),
                      displayText: context.l10n.circleTutorQuestion(text),
                    );
                return true;
              },
      ),
      child: LayoutBuilder(
        builder: (context, bounds) => Stack(
          fit: StackFit.expand,
          clipBehavior: Clip.none,
          children: [
            child,
            Positioned(
              left: AppSpacing.l + safe.left,
              right: AppSpacing.l + safe.right,
              bottom: AppSpacing.l + safe.bottom,
              child: IgnorePointer(
                ignoring: !visible,
                child: ExcludeSemantics(
                  excluding: !visible,
                  child: AnimatedSwitcher(
                    duration: keyboardOpen
                        ? Duration.zero
                        : context.motion(AppMotion.normal),
                    switchInCurve: AppMotion.enter,
                    switchOutCurve: AppMotion.exit,
                    layoutBuilder: (current, outgoing) => Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        for (final old in outgoing)
                          IgnorePointer(child: ExcludeSemantics(child: old)),
                        ?current,
                      ],
                    ),
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween(
                          begin: const Offset(0, 1),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: !visible
                        ? const SizedBox.shrink()
                        : ConstrainedBox(
                            key: dockKey,
                            constraints: BoxConstraints(
                              maxHeight:
                                  (bounds.maxHeight -
                                          safe.vertical -
                                          AppSpacing.l * 2)
                                      .clamp(0.0, bounds.maxHeight) *
                                  AppSizes.tutorDockMaxShare,
                            ),
                            child: MediaQuery.removePadding(
                              context: context,
                              removeBottom: true,
                              removeLeft: true,
                              removeRight: true,
                              child: AppLightScope(
                                child: Builder(
                                  builder: (context) => DefaultTextStyle(
                                    style: context.textStyles.bodyMedium!,
                                    child: AppTutorResponseDock(
                                      resizeLabel:
                                          context.l10n.tutorResponseResize,
                                      expandHint:
                                          context.l10n.tutorResponseExpand,
                                      collapseHint:
                                          context.l10n.tutorResponseCollapse,
                                      child: TutorChoiceList(
                                        choices: choices,
                                        onChoose: (choice) {
                                          onSend?.call();
                                          ref
                                              .read(
                                                tutorControllerProvider(id!)
                                                    .notifier,
                                              )
                                              .send(
                                                StudentInput.choice(
                                                  key: choice.key,
                                                ),
                                                displayText:
                                                    '${choice.key.toUpperCase()}. ${choice.text}',
                                              );
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
