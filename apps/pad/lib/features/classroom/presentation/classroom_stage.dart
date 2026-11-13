import 'package:classroom_protocol/classroom_protocol.dart' as cp;

/// 课堂页此刻显示什么：按优先级只取一个（docs/product/features/classroom.md「课堂页的几种状态」）。
///
/// 抢答 > 作答 > 揭晓结果 > 已收卷 > 投屏 > 空闲（请看大屏 / 等发题 / 已放开）。
/// 课上默认是"请看大屏"（锁定），所以揭晓结果和已收卷排在它前面，不然学生永远看不到自己的对错。
sealed class ClassroomStage {
  const ClassroomStage();
}

final class BuzzStage extends ClassroomStage {
  const BuzzStage(this.buzz);
  final cp.BuzzState buzz;
}

final class AnsweringStage extends ClassroomStage {
  const AnsweringStage(this.items);

  /// 开着的题，按发出的先后。
  final List<cp.OpenItem> items;
}

final class RevealStage extends ClassroomStage {
  const RevealStage(this.results);

  /// 这一批里已经揭晓的题；`item` 为 null 表示学生没见过这道题（迟到）。
  final List<({cp.ItemRevealedBody body, cp.ItemPublic? item})> results;
}

final class ClosedStage extends ClassroomStage {
  const ClosedStage();
}

final class SceneStage extends ClassroomStage {
  const SceneStage(this.image);

  /// 大屏投下来的截图（中枢上的地址）。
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
  final results = [
    for (final id in batch)
      if (session.revealed[id] case final body?)
        (body: body, item: session.items[id]),
  ];
  if (results.isNotEmpty) return RevealStage(results);
  if (batch.any((id) => session.itemStates[id] == cp.ItemState.closed)) {
    return const ClosedStage();
  }
  final scene = session.scene;
  final image = scene?.image;
  if (scene != null && image != null && scene.kind != cp.SceneKind.blank) {
    return SceneStage(image.url);
  }
  return IdleStage(session.focus);
}
