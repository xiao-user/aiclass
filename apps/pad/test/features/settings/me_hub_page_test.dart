import 'package:aiclass_pad/app/router/app_routes.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/shared/data/profile_repository.dart';
import 'package:aiclass_pad/shared/domain/student_profile.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_harness.dart';

void main() {
  Future<AppHarness> open(WidgetTester tester) async {
    final h = AppHarness(tester);
    await h.start();
    h.go(AppRoutes.me);
    await h.settle(30);
    return h;
  }

  testWidgets('主推块是档案：昵称、年级和教材、今天学了多久、「修改档案」；一屏不滚动', (tester) async {
    final h = await open(tester);
    expect(find.text('小明'), findsOneWidget);
    expect(find.text('八年级 · 人教版'), findsOneWidget);
    expect(find.textContaining('今天已使用'), findsOneWidget);
    expect(find.text('修改档案'), findsNothing);
    expect(find.byType(HubActionPill), findsNothing);
    expect(
      find.descendant(
        of: find.byType(HubMosaic),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    for (final text in ['设置', '家长模式', '关于', '开发者选项']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('版本'), findsOneWidget);
    await h.finish();
  });

  testWidgets('点档案：弹出修改档案的弹窗，改昵称保存后马上生效', (tester) async {
    final h = await open(tester);
    await tester.tap(find.byType(HubHeroBlock));
    await h.settle(20);
    expect(find.byType(AppDialog), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, '小红');
    await tester.enterText(find.byType(EditableText).last, '3班');
    final avatarChoice = find.byWidgetPredicate(
      (w) => w is AppAvatarChoice && w.label == '女生头像',
    );
    await tester.ensureVisible(avatarChoice);
    await tester.tap(avatarChoice);
    await h.settle(4);
    await tester.tap(find.text('保存'));
    await h.settle(30);
    expect(h.container.read(currentProfileProvider)!.nickname, '小红');
    expect(find.text('小红'), findsOneWidget);
    expect(find.text('小明'), findsNothing);
    final saved = await tester.runAsync(
      () => h.container.read(profileRepositoryProvider).loadCurrent(),
    );
    expect(saved!.className, '3班');
    expect(saved.avatar, StudentAvatar.girlSage);
    h.go(AppRoutes.home);
    await h.settle(24);
    expect(find.text('小红'), findsOneWidget);
    expect(find.text('八年级  3班'), findsOneWidget);
    final avatar = tester.widget<AppAvatar>(find.byType(AppAvatar));
    expect(avatar.image, AssetImage(ArtSlots.studentGirl.assetPath));
    await h.finish();
  });

  testWidgets('点设置：进设置列表（功能区，全屏），标题是"设置"，返回回到"我的"', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('设置'));
    await h.settle(30);
    expect(h.location, AppRoutes.settings);
    expect(find.byType(HubDock), findsNothing);
    expect(find.text('护眼与显示'), findsWidgets);
    await tester.tap(find.byIcon(AppIcons.arrowBack));
    await h.settle(30);
    expect(h.location, AppRoutes.me);
    await h.finish();
  });

  testWidgets('点家长模式：先过 PIN', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('家长模式'));
    await h.settle(30);
    expect(h.location, AppRoutes.parentGate);
    await h.finish();
  });

  testWidgets('开发者选项块也进设置（开发者分组在设置列表里）', (tester) async {
    final h = await open(tester);
    await tester.tap(find.text('开发者选项'));
    await h.settle(30);
    expect(h.location, AppRoutes.settings);
    await h.finish();
  });
}
