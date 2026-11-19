import 'dart:io';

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
  late Future<String?> _path = _load();

  Future<String?> _load() =>
      ref.read(classroomControllerProvider.notifier).figurePath(widget.url);

  @override
  void didUpdateWidget(ClassroomSceneView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) _path = _load();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _path,
      builder: (context, snapshot) {
        final path = snapshot.data;
        if (path == null) {
          return snapshot.connectionState == ConnectionState.done
              ? EmptyView(
                  icon: AppIcons.recognizeFailed,
                  title: context.l10n.classroomLocked,
                  tone: AppTone.neutral,
                )
              : const LoadingView();
        }
        return Semantics(
          label: context.l10n.classroomScene,
          image: true,
          child: InteractiveViewer(
            maxScale: 4,
            child: Center(
              child: Image.file(
                File(path),
                fit: BoxFit.contain,
                gaplessPlayback: true,
              ),
            ),
          ),
        );
      },
    );
  }
}
