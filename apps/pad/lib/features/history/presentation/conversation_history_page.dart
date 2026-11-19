import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/app_exception.dart';
import '../../../core/utils/ids.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/circle/circle_math.dart';
import '../../../shared/data/problem_image_store.dart';
import '../../../shared/history/conversation_entry.dart';
import '../../../shared/history/conversation_store.dart';
import '../../../shared/widgets/problem_view.dart';
import '../../tutor/domain/tutor_protocol.dart';
import '../../tutor/tutor.dart';
import 'conversation_chat_controller.dart';

class ConversationHistoryPage extends ConsumerStatefulWidget {
  const ConversationHistoryPage({super.key, this.sessionId});
  final String? sessionId;
  @override
  ConsumerState<ConversationHistoryPage> createState() =>
      _ConversationHistoryPageState();
}

class _ConversationHistoryPageState
    extends ConsumerState<ConversationHistoryPage> {
  String? _selected;
  final _drafts = <String, TextEditingController>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _selected = widget.sessionId;
  }

  @override
  void didUpdateWidget(ConversationHistoryPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sessionId != widget.sessionId) _selected = widget.sessionId;
  }

  @override
  void dispose() {
    for (final draft in _drafts.values) {
      draft.dispose();
    }
    super.dispose();
  }

  void _newChat() => setState(() => _selected = newId());

  Future<void> _delete(ConversationEntry entry) async {
    final l10n = context.l10n;
    final ok = await showAppConfirm(
      context: context,
      title: l10n.historyDeleteTitle,
      message: l10n.historyDeleteBody,
      confirmLabel: l10n.commonDelete,
      cancelLabel: l10n.commonCancel,
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      ref.invalidate(conversationChatProvider(entry.id));
      await ref.read(conversationStoreProvider).delete(entry);
      if (mounted) setState(() => _selected = null);
    } on Object catch (error) {
      if (mounted) showAppToast(context, l10n.errorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final entries = ref.watch(conversationsProvider);
    final rows = entries.value ?? const <ConversationEntry>[];
    final wide = context.windowSize.atLeastExpanded;
    final id = _selected;
    final entry = rows.where((e) => e.id == id).firstOrNull;
    final listing = entries.isLoading && entries.value == null
        ? const Center(child: AppSpinner())
        : entries.hasError
        ? Center(child: Text(l10n.errorMessage(entries.error!)))
        : rows.isEmpty
        ? EmptyView(
            icon: AppIcons.ai,
            title: l10n.historyEmpty,
            message: l10n.historyEmptyBody,
          )
        : ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) {
              final row = rows[index];
              return AppListTile(
                key: ValueKey('history-${row.id}'),
                selected: row.id == id,
                leading: const Icon(AppIcons.ai),
                title: MathText(row.title, maxLines: 2),
                subtitle: Text(
                  '${_kind(context, row.kind)} · ${_date(row.updatedAt)}',
                ),
                onTap: () => setState(() => _selected = row.id),
              );
            },
          );
    final chat = id == null
        ? Center(
            child: AppButton.primary(
              label: l10n.historyNewChat,
              onPressed: _newChat,
            ),
          )
        : _ConversationChat(
            key: ValueKey(id),
            id: id,
            entry: entry,
            draft: _drafts.putIfAbsent(id, TextEditingController.new),
          );
    return AppScaffold(
      title: MathText(entry?.title ?? l10n.historyTitle, maxLines: 1),
      leading: !wide && id != null
          ? AppIconButton(
              icon: AppIcons.arrowBack,
              tooltip: l10n.historyTitle,
              onPressed: () => setState(() => _selected = null),
            )
          : null,
      actions: [
        AppButton.text(label: l10n.historyNewChat, onPressed: _newChat),
        if (entry != null)
          AppIconButton(
            icon: AppIcons.delete,
            tooltip: l10n.commonDelete,
            onPressed: _busy ? null : () => _delete(entry),
          ),
      ],
      body: wide
          ? Row(
              children: [
                SizedBox(
                  width: AppSizes.conversationSidebarWidth,
                  child: listing,
                ),
                Expanded(child: chat),
              ],
            )
          : id == null
          ? listing
          : chat,
    );
  }
}

class _ConversationChat extends ConsumerWidget {
  const _ConversationChat({
    super.key,
    required this.id,
    required this.entry,
    required this.draft,
  });
  final String id;
  final ConversationEntry? entry;
  final TextEditingController draft;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final vm = ref.watch(conversationChatProvider(id));
    final controller = ref.read(conversationChatProvider(id).notifier);
    final l10n = context.l10n;
    final readOnly =
        entry != null &&
        !ref.watch(conversationStoreProvider).canResume(entry!);
    return Column(
      children: [
        Expanded(
          child: vm.loading
              ? const Center(child: AppSpinner())
              : DialogueView(
                  key: ValueKey('messages-$id'),
                  turns: vm.session?.turns ?? const [],
                  header: entry == null
                      ? null
                      : _HistoryMaterial(entry: entry!),
                  responding: vm.responding,
                  statusText: vm.status,
                  activities: vm.activities,
                ),
        ),
        if (readOnly)
          AppCallout.banner(
            key: ValueKey('read-only-$id'),
            tone: AppTone.hint,
            message: l10n.historyReadOnlyNotice,
          )
        else ...[
          if (vm.error != null)
            AppCallout.banner(
              tone: AppTone.hint,
              message:
                  vm.error is ServerException &&
                      (vm.error! as ServerException).code == 'session_not_found'
                  ? l10n.historyUnavailable
                  : l10n.errorMessage(vm.error!),
              actionLabel: l10n.commonRetry,
              onAction: controller.retry,
            ),
          IgnorePointer(
            ignoring: vm.loading,
            child: TutorInputBar(
              key: ValueKey('composer-$id'),
              textController: draft,
              awaiting: AwaitingInput(placeholder: l10n.askInputHint),
              hint: const HintState(available: false),
              responding: vm.responding,
              showHint: false,
              quickReplies: const [],
              onSend: (_, text) {
                if (vm.responding) controller.stop();
                controller.send(text);
              },
              onStop: controller.stop,
            ),
          ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.l,
            AppSpacing.s,
            AppSpacing.l,
            AppSpacing.l,
          ),
          child: Center(
            child: AppTutorAttribution(label: l10n.tutorAiGeneratedFooter),
          ),
        ),
      ],
    );
  }
}

String _kind(BuildContext context, ConversationKind kind) => switch (kind) {
  ConversationKind.tutor => context.l10n.historyTutor,
  ConversationKind.ask => context.l10n.historyAsk,
  ConversationKind.circle => context.l10n.historyCircle,
};
String _date(DateTime value) {
  final date = value.toLocal();
  return '${date.month}/${date.day} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
}

final _imageProvider = FutureProvider.autoDispose.family<File?, String>((
  ref,
  path,
) async {
  final file = await ref.watch(problemImageStoreProvider).resolve(path);
  return file.existsSync() ? file : null;
});

class _HistoryMaterial extends ConsumerWidget {
  const _HistoryMaterial({required this.entry});
  final ConversationEntry entry;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = entry.origin['imagePath'] as String?;
    final image = path == null ? null : ref.watch(_imageProvider(path)).value;
    final session = TutorSession.fromJson(entry.payload);
    final selection = entry.context['selection'] as Map?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (entry.kind == ConversationKind.tutor) ...[
          ProblemView(problem: session.problem, showImage: true),
          const SizedBox(height: AppSpacing.m),
          ProblemExplainButton(problem: session.problem),
        ],
        if (selection != null) ...[
          Text(
            context.l10n.historySource,
            style: context.textStyles.labelMedium,
          ),
          if (image != null) Image.file(image, fit: BoxFit.contain),
          MathText(circleMathSource(selection['text'] as String? ?? '')),
        ],
        if (session.turns.isEmpty) Text(context.l10n.historyNoMessages),
      ],
    );
  }
}

class ConversationResumeAskPage extends StatelessWidget {
  const ConversationResumeAskPage({super.key, required this.sessionId});
  final String sessionId;
  @override
  Widget build(BuildContext context) =>
      ConversationHistoryPage(sessionId: sessionId);
}
