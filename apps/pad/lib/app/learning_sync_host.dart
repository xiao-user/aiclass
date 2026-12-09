import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/connectivity/connectivity.dart';
import '../core/logging/app_logger.dart';
import '../features/learning/learning.dart';
import '../shared/data/profile_repository.dart';

class LearningSyncHost extends ConsumerStatefulWidget {
  const LearningSyncHost({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<LearningSyncHost> createState() => _LearningSyncHostState();
}

class _LearningSyncHostState extends ConsumerState<LearningSyncHost> {
  final _log = AppLogger.get('learning-sync-host');
  Timer? _periodic;
  Timer? _debounce;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _periodic = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _schedule(immediate: true),
    );
    _lifecycle = AppLifecycleListener(
      onResume: () => _schedule(immediate: true),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _schedule());
  }

  @override
  void dispose() {
    _periodic?.cancel();
    _debounce?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _schedule({bool immediate = false}) {
    if (!mounted) return;
    _debounce?.cancel();
    _debounce = Timer(
      immediate ? Duration.zero : const Duration(seconds: 1),
      () {
        if (!mounted) return;
        if (ref.read(currentProfileProvider) == null) return;
        if (!ref.read(isOnlineProvider)) return;
        final service = ref.read(learningSyncServiceProvider);
        if (!service.remoteEnabled) return;
        unawaited(
          service.syncNow().catchError((Object error, StackTrace stack) {
            _log.fine('同步将在下一轮重试', error, stack);
          }),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(learningSyncOutboxCountProvider, (_, _) => _schedule());
    ref.listen(currentProfileProvider, (_, profile) {
      if (profile != null) _schedule(immediate: true);
    });
    ref.listen(isOnlineProvider, (_, online) {
      if (online) _schedule();
    });
    ref.watch(learningSyncServiceProvider);
    return widget.child;
  }
}
