import 'package:aiclass_pad/app/app.dart';
import 'package:aiclass_pad/core/connectivity/connectivity.dart';
import 'package:aiclass_pad/core/storage/app_database.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/enums.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// 以 iPad Pro 13 寸横屏（1366 × 1024）启动整个 App。
Future<void> pumpApp(WidgetTester tester, {StudentProfile? profile}) async {
  tester.view
    ..physicalSize = const Size(2732, 2048)
    ..devicePixelRatio = 2;
  addTearDown(tester.view.reset);

  final database = await tester.runAsync(AppDatabase.inMemory);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(database!),
        secureStoreProvider.overrideWithValue(InMemorySecureStore()),
        connectivityProvider.overrideWith((ref) => Stream.value(true)),
        initialProfileProvider.overrideWithValue(profile),
      ],
      retry: (_, _) => null,
      child: const AiClassApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('没有学生档案时进入首次引导', (tester) async {
    await pumpApp(tester);
    expect(find.text('你好，我是你的 AI 学习伙伴'), findsOneWidget);

    await tester.tap(find.text('开始'));
    await tester.pumpAndSettle();
    expect(find.text('先认识一下你'), findsOneWidget);
    expect(find.text('七年级'), findsOneWidget);

    // 卸载页面并让计时器（护眼计时等）跑完：入场动画让这个测试多走了一会儿假时间，
    // 护眼计时已经攒了几秒，卸载时要写盘
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('已有档案时进入首页：显示底部的坞和首页的拍题卡片（坞里没有拍题球）', (tester) async {
    await pumpApp(
      tester,
      profile: StudentProfile(
        id: 'u1',
        nickname: '小明',
        grade: Grade.grade8,
        textbook: TextbookEdition.pep,
        createdAt: DateTime(2026, 9),
      ),
    );
    expect(find.byType(HubDock), findsOneWidget);
    expect(find.text('拍题问 AI'), findsOneWidget);
    expect(find.textContaining('小明'), findsOneWidget);

    await tester.tap(find.text('错题本').first);
    await tester.pumpAndSettle();
    expect(find.text('还没有错题'), findsOneWidget);

    // 卸载页面并让计时器跑完（按压反馈、护眼计时）
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
  });
}
