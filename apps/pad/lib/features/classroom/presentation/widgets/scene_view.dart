import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../classroom_controller.dart';

class ClassroomSceneView extends ConsumerStatefulWidget {
  const ClassroomSceneView({super.key, required this.url});

  final String url;

  @override
  ConsumerState<ClassroomSceneView> createState() => _ClassroomSceneViewState();
}

class _ClassroomSceneViewState extends ConsumerState<ClassroomSceneView> {
  MemoryImage? _image;
  Timer? _retry;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading) return;
    _retry?.cancel();
    _retry = null;
    _loading = true;
    final controller = ref.read(classroomControllerProvider.notifier);
    while (mounted) {
      final url = widget.url;
      final bytes = await controller.screenImage(url);
      if (!mounted) return;
      if (url != widget.url) continue;
      final previous = _image;
      setState(() {
        _loading = false;
        if (bytes != null) _image = MemoryImage(bytes);
      });
      if (previous != null && previous != _image) unawaited(previous.evict());
      if (bytes == null) {
        _retry = Timer(const Duration(seconds: 3), () {
          unawaited(_load());
        });
      }
      return;
    }
  }

  @override
  void didUpdateWidget(ClassroomSceneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url && !_loading) unawaited(_load());
  }

  @override
  void dispose() {
    _retry?.cancel();
    final image = _image;
    if (image != null) unawaited(image.evict());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    if (image == null) {
      if (_loading) return const LoadingView();
      return Center(
        child: AppButton.secondary(
          label: context.l10n.commonRetry,
          onPressed: () => setState(() => unawaited(_load())),
        ),
      );
    }
    return Semantics(
      label: context.l10n.classroomScene,
      image: true,
      child: InteractiveViewer(
        maxScale: 4,
        child: Center(
          child: Image(
            image: image,
            fit: BoxFit.contain,
            gaplessPlayback: true,
          ),
        ),
      ),
    );
  }
}
