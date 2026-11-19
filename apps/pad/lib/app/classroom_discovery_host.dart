import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/classroom/data/classroom_discovery.dart';
import '../features/classroom/presentation/classroom_controller.dart';
import '../shared/data/profile_repository.dart';
import 'router/app_routes.dart';

class ClassroomDiscoveryHost extends ConsumerStatefulWidget {
  const ClassroomDiscoveryHost({
    super.key,
    required this.router,
    required this.child,
  });
  final GoRouter router;
  final Widget child;
  @override
  ConsumerState<ClassroomDiscoveryHost> createState() =>
      _ClassroomDiscoveryHostState();
}

class _ClassroomDiscoveryHostState
    extends ConsumerState<ClassroomDiscoveryHost> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;
  bool _foreground = true;
  final _attempted = <String>{};

  @override
  void initState() {
    super.initState();
    widget.router.routeInformationProvider.addListener(_routeChanged);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        if (!mounted) return;
        setState(() => _foreground = state == AppLifecycleState.resumed);
        if (_foreground) ref.invalidate(classroomDiscoveryProvider);
      },
    );
    _timer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (_foreground && _enabled) ref.invalidate(classroomDiscoveryProvider);
    });
  }

  bool get _enabled {
    final profile = ref.read(currentProfileProvider);
    return (profile != null &&
            profile.schoolName.trim().isNotEmpty &&
            profile.className.trim().isNotEmpty) ||
        widget.router.routeInformationProvider.value.uri.path ==
            AppRoutes.classroom;
  }

  void _routeChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    widget.router.routeInformationProvider.removeListener(_routeChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentProfileProvider);
    if (_foreground && _enabled) {
      ref.listen(classroomDiscoveryProvider, (_, next) {
        final found = next.value;
        if (found != null && profile != null && profile.classroomSeat.isEmpty) {
          unawaited(
            ref
                .read(currentProfileProvider.notifier)
                .save(profile.copyWith(classroomSeat: found.seat)),
          );
        }
        if (profile?.autoJoinClassroom != true ||
            found == null ||
            found.rooms.length != 1) {
          return;
        }
        final link = found.rooms.single;
        final phase = ref.read(classroomControllerProvider).phase;
        if (phase != ClassroomPhase.scanning && phase != ClassroomPhase.ended) {
          return;
        }
        if (!_attempted.add(link.lessonId)) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_foreground) return;
          widget.router.go(AppRoutes.classroom);
          unawaited(
            ref
                .read(classroomControllerProvider.notifier)
                .start(link, seat: found.seat),
          );
        });
      });
      ref.watch(classroomDiscoveryProvider);
    }
    return widget.child;
  }
}
