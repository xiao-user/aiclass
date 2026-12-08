import 'package:classroom_protocol/classroom_protocol.dart' as cp;

sealed class ClassroomStage {
  const ClassroomStage();
}

final class BuzzStage extends ClassroomStage {
  const BuzzStage(this.buzz);
  final cp.BuzzState buzz;
}

final class AnsweringStage extends ClassroomStage {
  const AnsweringStage(this.items);

  final List<cp.OpenItem> items;
}

final class RevealStage extends ClassroomStage {
  const RevealStage(this.results);

  final List<({cp.ItemRevealedBody body, cp.ItemPublic? item})> results;
}

final class ClosedStage extends ClassroomStage {
  const ClosedStage();
}

final class SceneStage extends ClassroomStage {
  const SceneStage(this.image);

  final String image;
}

final class IdleStage extends ClassroomStage {
  const IdleStage(this.focus);
  final cp.FocusSetting focus;
}

ClassroomStage stageOf(cp.ClientSession session, List<String> batch) {
  final buzz = session.buzz;
  if (buzz != null && buzz.result == null) return BuzzStage(buzz);
  if (session.openItems.isNotEmpty) {
    return AnsweringStage(List.of(session.openItems));
  }
  final scene = session.scene;
  final image = scene?.image;
  if (scene != null && image != null && scene.kind != cp.SceneKind.blank) {
    return SceneStage(image.url);
  }
  final results = [
    for (final id in batch)
      if (session.revealed[id] case final body?)
        (body: body, item: session.items[id]),
  ];
  if (results.isNotEmpty) return RevealStage(results);
  if (batch.any((id) => session.itemStates[id] == cp.ItemState.closed)) {
    return const ClosedStage();
  }
  return IdleStage(session.focus);
}
