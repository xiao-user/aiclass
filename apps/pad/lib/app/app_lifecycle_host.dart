import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/parent/presentation/parent_gate_controller.dart';
import '../shared/eye_care/eye_care_controller.dart';

/// 监听 App 前后台切换：暂停 / 恢复护眼计时；切到后台时立即锁上家长模式。
class AppLifecycleHost extends ConsumerStatefulWidget {
  const AppLifecycleHost({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLifecycleHost> createState() => _AppLifecycleHostState();
}

class _AppLifecycleHostState extends ConsumerState<AppLifecycleHost> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onHide: () {
        ref.read(eyeCareProvider.notifier).pause();
        ref.read(parentGateProvider.notifier).lock();
      },
      onShow: () => ref.read(eyeCareProvider.notifier).resume(),
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
