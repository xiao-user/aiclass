import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../classroom_controller.dart';
import '../classroom_stage.dart';
import 'answer_panel.dart';
import 'buzz_panel.dart';
import 'reveal_view.dart';
import 'scene_view.dart';

/// 上课中：常驻提示（断线、老师在看、作答在投屏）+ 此刻的内容（[stageOf]）+ 举手 / 我卡住了。
class ClassroomLessonView extends ConsumerWidget {
  const ClassroomLessonView({super.key, required this.buzzResult});

  /// 刚出的抢答结果（页面显示几秒）。
  final cp.BuzzResult? buzzResult;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(classroomControllerProvider);
    final controller = ref.read(classroomControllerProvider.notifier);
    final session = controller.session;
    if (session == null) return const LoadingView();
    final l10n = context.l10n;
    final stage = stageOf(session, controller.batch);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) {
        controller.presence(cp.PresenceState.active, presencePageOf(stage));
      }
    });

    final banners = [
      if (state.reconnecting)
        AppCallout.banner(
          tone: AppTone.hint,
          icon: AppIcons.offline,
          message: l10n.classroomReconnecting,
        ),
      if (session.beingViewed)
        AppCallout.banner(
          tone: AppTone.brand,
          icon: AppIcons.show,
          message: l10n.classroomViewed,
        ),
      if (session.shared)
        AppCallout.banner(
          tone: AppTone.brand,
          icon: AppIcons.show,
          message: session.sharedAnonymous
              ? l10n.classroomShared
              : l10n.classroomSharedNamed,
        ),
    ];

    final buzzResult = this.buzzResult;
    final Widget content = switch (stage) {
      AnsweringStage(:final items) => _Scrolling(
        child: ClassroomAnswering(items: items, offline: state.reconnecting),
      ),
      _ when buzzResult != null => _BuzzResultView(result: buzzResult),
      BuzzStage(:final buzz) => ClassroomBuzzPanel(
        buzz: buzz,
        nowMs: () => controller.nowMs,
        onPress: controller.buzz,
      ),
      RevealStage(:final results) => _Scrolling(
        child: ClassroomRevealView(
          results: results,
          aiAllowed: !state.aiLocked,
        ),
      ),
      ClosedStage() => EmptyView(
        icon: AppIcons.done,
        title: l10n.classroomClosed,
        tone: AppTone.neutral,
      ),
      SceneStage(:final image) => ClassroomSceneView(url: image),
      IdleStage(:final focus) => switch (focus.mode) {
        cp.FocusMode.locked => EmptyView(
          icon: AppIcons.show,
          title: l10n.classroomLocked,
          message: focus.message,
          tone: AppTone.neutral,
        ),
        cp.FocusMode.answering => EmptyView(
          icon: AppIcons.timer,
          title: l10n.classroomWaiting,
          tone: AppTone.neutral,
        ),
        cp.FocusMode.free => EmptyView(
          icon: AppIcons.done,
          title: l10n.classroomFree,
          message: focus.message,
        ),
      },
    };

    final hand = controller.signalOn(cp.SignalKind.hand);
    final stuck = controller.signalOn(cp.SignalKind.stuck);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final banner in banners) PageBody(child: banner),
        Expanded(child: content),
        PageBody(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.m),
            child: Wrap(
              spacing: AppSpacing.m,
              runSpacing: AppSpacing.m,
              children: [
                AppButton.tonal(
                  tone: hand ? AppTone.brand : AppTone.neutral,
                  icon: AppIcons.wave,
                  label: hand ? l10n.classroomHandDown : l10n.classroomHand,
                  onPressed: () =>
                      controller.setSignal(cp.SignalKind.hand, on: !hand),
                ),
                if (stage is AnsweringStage || stuck)
                  AppButton.tonal(
                    tone: stuck ? AppTone.hint : AppTone.neutral,
                    icon: AppIcons.help,
                    label: stuck
                        ? l10n.classroomStuckDone
                        : l10n.classroomStuck,
                    onPressed: () =>
                        controller.setSignal(cp.SignalKind.stuck, on: !stuck),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// 老师格子里显示的"在哪一页"。
cp.PresencePage presencePageOf(ClassroomStage stage) => switch (stage) {
  AnsweringStage() => cp.PresencePage.item,
  RevealStage() => cp.PresencePage.result,
  _ => cp.PresencePage.waiting,
};

class _Scrolling extends StatelessWidget {
  const _Scrolling({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: PageBody(maxWidth: AppSizes.practiceStageWidth, child: child),
  );
}

class _BuzzResultView extends StatelessWidget {
  const _BuzzResultView({required this.result});

  final cp.BuzzResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return switch (result) {
      cp.BuzzResult.won => EmptyView(
        icon: AppIcons.trophy,
        title: l10n.classroomBuzzWon,
        tone: AppTone.success,
      ),
      cp.BuzzResult.lost => EmptyView(
        icon: AppIcons.rest,
        title: l10n.classroomBuzzLost,
        tone: AppTone.neutral,
      ),
      cp.BuzzResult.none => EmptyView(
        icon: AppIcons.rest,
        title: l10n.classroomBuzzNone,
        tone: AppTone.neutral,
      ),
      cp.BuzzResult.cancelled => EmptyView(
        icon: AppIcons.rest,
        title: l10n.classroomBuzzCancelled,
        tone: AppTone.neutral,
      ),
    };
  }
}
