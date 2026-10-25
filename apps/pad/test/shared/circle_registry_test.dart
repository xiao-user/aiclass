import 'dart:async';

import 'package:aiclass_pad/shared/circle/circle_selection.dart';
import 'package:aiclass_pad/shared/circle/circle_source.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _source(String id) => CircleSource(
  content: CircleContent(id: id, text: id.toUpperCase()),
  child: const SizedBox.expand(),
);

PageRouteBuilder<void> _route(
  String id, {
  bool opaque = true,
  Widget Function()? body,
}) => PageRouteBuilder<void>(
  opaque: opaque,
  pageBuilder: (_, _, _) => body?.call() ?? _source(id),
);

void main() {
  late CircleRegistry registry;
  final navigator = GlobalKey<NavigatorState>();

  setUp(() => registry = CircleRegistry());

  Future<void> pumpApp(WidgetTester tester, Widget Function() home) =>
      tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: CircleRegistryScope(
            registry: registry,
            child: Navigator(
              key: navigator,
              onGenerateRoute: (_) => _route('home', body: home),
            ),
          ),
        ),
      );

  List<String> ids() =>
      registry.snapshot().map((r) => r.content.id).toList()..sort();

  testWidgets('a page covered by an opaque route leaves the registry', (
    tester,
  ) async {
    await pumpApp(tester, () => _source('home'));
    expect(ids(), ['home']);
    unawaited(navigator.currentState!.push(_route('second')));
    await tester.pumpAndSettle();
    expect(ids(), ['second'], reason: '被盖住的页面还挂在树里，但看不见');
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(ids(), ['home']);
  });

  testWidgets('a popup keeps the page below it', (tester) async {
    await pumpApp(tester, () => _source('home'));
    unawaited(navigator.currentState!.push(_route('sheet', opaque: false)));
    await tester.pumpAndSettle();
    expect(ids(), ['home', 'sheet']);
  });

  testWidgets('nested navigators are covered with their parent page', (
    tester,
  ) async {
    await pumpApp(
      tester,
      () => Stack(
        children: [
          _source('home'),
          Positioned(
            left: 0,
            top: 0,
            width: 100,
            height: 100,
            child: Navigator(onGenerateRoute: (_) => _route('inner')),
          ),
        ],
      ),
    );
    expect(ids(), ['home', 'inner']);
    unawaited(navigator.currentState!.push(_route('second')));
    await tester.pumpAndSettle();
    expect(ids(), ['second']);
  });

  test('a region is hit by the lasso polygon, not its bounding box', () {
    // 一个“L”形的闭合圈线：外接矩形 300x300，右下角整块都在圈线围出的区域之外
    final points = <Offset>[];
    void edge(Offset a, Offset b) {
      for (var i = 0; i < 20; i++) {
        points.add(Offset.lerp(a, b, i / 20)!);
      }
    }

    edge(const Offset(100, 100), const Offset(400, 100));
    edge(const Offset(400, 100), const Offset(400, 150));
    edge(const Offset(400, 150), const Offset(150, 150));
    edge(const Offset(150, 150), const Offset(150, 400));
    edge(const Offset(150, 400), const Offset(100, 400));
    edge(const Offset(100, 400), const Offset(100, 100));
    points.add(const Offset(100, 100));
    final selection = CircleSelection.from(points, const Size(1180, 820));
    expect(selection, isNotNull);
    expect(selection!.overlaps(const Rect.fromLTWH(110, 110, 30, 30)), isTrue);
    expect(
      selection.overlaps(const Rect.fromLTWH(250, 250, 100, 100)),
      isFalse,
      reason: '在外接矩形里，但圈线没有围住这块',
    );
  });
}
