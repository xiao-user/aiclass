import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Router 的返回守卫先关闭圈选，再让下一次返回执行页面导航。
class CircleDismiss {
  VoidCallback? close;
  bool consumeBack() {
    final callback = close;
    if (callback == null) return false;
    callback();
    return true;
  }
}

final circleDismissProvider = Provider<CircleDismiss>((ref) => CircleDismiss());

class CircleBackHandler extends ConsumerWidget {
  const CircleBackHandler({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) => BackButtonListener(
    onBackButtonPressed: () async =>
        ref.read(circleDismissProvider).consumeBack(),
    child: child,
  );
}

/// 页面公开的学习材料，不放标准答案或尚未展示的讲解。
class CircleContent {
  const CircleContent({
    required this.id,
    required this.text,
    this.onAsk,
    this.onHelpReceived,
  });
  final String id;
  final String text;
  final Future<bool> Function(String text)? onAsk;
  final VoidCallback? onHelpReceived;
}

class CircleRegion {
  const CircleRegion(this.rect, this.content, {this.ancestorIds = const []});
  final Rect rect;
  final CircleContent content;
  final List<String> ancestorIds;
}

class CircleRegistry {
  final _sources = <_CircleSourceState>{};
  List<CircleRegion> snapshot() {
    final result = <CircleRegion>[];
    for (final source in _sources) {
      if (!source.mounted) continue;
      // 被不透明路由盖住的页面还挂在树里（Overlay 不再布局、不再绘制，位置是上次布局的旧位置），
      // 只是把它们的 ticker 关了。看不见的页面既不能被圈中，它的文字也不能当背景发出去。
      // 用 getValuesNotifier 读：不建立依赖，在 build 之外调用也没问题。
      if (!TickerMode.getValuesNotifier(source.context).value.enabled) continue;
      final box = source.context.findRenderObject();
      if (box is RenderBox && box.attached && box.hasSize) {
        RenderObject? ancestor = box;
        var hidden = false;
        while (ancestor != null) {
          if (ancestor is RenderOffstage && ancestor.offstage) {
            hidden = true;
            break;
          }
          ancestor = ancestor.parent;
        }
        if (hidden) continue;
        final ancestors = <String>[];
        source.context.visitAncestorElements((element) {
          final widget = element.widget;
          if (widget is CircleSource) ancestors.add(widget.content.id);
          return true;
        });
        result.add(
          CircleRegion(
            box.localToGlobal(Offset.zero) & box.size,
            source.widget.content,
            ancestorIds: ancestors,
          ),
        );
      }
    }
    return result;
  }
}

class CircleRegistryScope extends InheritedWidget {
  const CircleRegistryScope({
    super.key,
    required this.registry,
    required super.child,
  });
  final CircleRegistry registry;
  @override
  bool updateShouldNotify(CircleRegistryScope oldWidget) =>
      registry != oldWidget.registry;
}

/// 注册命中范围；画面冻结时读取快照，不把之后更新的题目拼到旧图上。
class CircleSource extends StatefulWidget {
  const CircleSource({super.key, required this.content, required this.child});
  final CircleContent content;
  final Widget child;
  @override
  State<CircleSource> createState() => _CircleSourceState();
}

class _CircleSourceState extends State<CircleSource> {
  CircleRegistry? _registry;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _registry?._sources.remove(this);
    _registry = context
        .dependOnInheritedWidgetOfExactType<CircleRegistryScope>()
        ?.registry;
    _registry?._sources.add(this);
  }

  @override
  void dispose() {
    _registry?._sources.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
