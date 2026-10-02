import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 一个带"打开"按钮的宿主页面：按钮触发 [onOpen]，方便在测试里弹出各种浮层。
Future<void> pumpHost(
  WidgetTester tester,
  Future<void> Function(BuildContext context) onOpen, {
  bool disableAnimations = false,
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: brightness == Brightness.light
          ? AppTheme.light()
          : AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(disableAnimations: disableAnimations),
        child: child!,
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => onOpen(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 弹窗当前的缩放（取 x 轴；Transform.scale 的 z 轴恒为 1，不能用 getMaxScaleOnAxis）。
double _scaleOf(WidgetTester tester) => tester
    .widget<Transform>(
      find
          .descendant(
            of: find.byType(AppDialogPanel),
            matching: find.byType(Transform),
          )
          .first,
    )
    .transform
    .entry(0, 0);

void main() {
  group('showAppConfirm', () {
    testWidgets('确认返回 true，取消返回 false', (tester) async {
      bool? result;
      await pumpHost(tester, (context) async {
        result = await showAppConfirm(
          context: context,
          title: '要保存吗',
          message: '保存后可以在错题本里找到',
          confirmLabel: '保存',
          cancelLabel: '取消',
        );
      });

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('要保存吗'), findsOneWidget);
      expect(find.text('保存后可以在错题本里找到'), findsOneWidget);
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
      expect(find.text('要保存吗'), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('点遮罩关闭也返回 false', (tester) async {
      bool? result;
      await pumpHost(tester, (context) async {
        result = await showAppConfirm(
          context: context,
          title: '要保存吗',
          confirmLabel: '保存',
          cancelLabel: '取消',
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(result, isFalse);
      expect(find.text('要保存吗'), findsNothing);
    });

    testWidgets('危险确认：确认是红色实心，取消是文字按钮，且取消在左', (tester) async {
      bool? result;
      await pumpHost(tester, (context) async {
        result = await showAppConfirm(
          context: context,
          title: '删除这道错题？',
          confirmLabel: '删除',
          cancelLabel: '取消',
          destructive: true,
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final theme = AppTheme.light();
      final confirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '删除'),
      );
      expect(
        confirm.style!.backgroundColor!.resolve({}),
        theme.colorScheme.error,
      );
      expect(find.widgetWithText(TextButton, '取消'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('取消')).dx,
        lessThan(tester.getTopLeft(find.text('删除')).dx),
      );

      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('普通确认：确认是品牌蓝主按钮', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppConfirm(
          context: context,
          title: '现在结束？',
          confirmLabel: '结束',
          cancelLabel: '取消',
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final confirm = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, '结束'),
      );
      expect(
        confirm.style!.backgroundColor!.resolve({}),
        AppTheme.light().colorScheme.primary,
      );
    });
  });

  group('AppDialog', () {
    testWidgets('自定义按钮和内容，返回值由按钮决定；点遮罩返回 null', (tester) async {
      String? result = 'unset';
      await pumpHost(tester, (context) async {
        result = await showAppDialog<String>(
          context: context,
          builder: (context) => AppDialog(
            title: '结束讲题',
            message: '这道题还没讲完',
            icon: Icons.school_outlined,
            content: const Text('自定义内容'),
            actions: [
              AppButton.text(
                label: '结束讲题',
                onPressed: () => Navigator.pop(context, 'end'),
              ),
              AppButton.primary(
                label: '继续讲',
                size: AppButtonSize.medium,
                onPressed: () => Navigator.pop(context, 'keep'),
              ),
            ],
          ),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('自定义内容'), findsOneWidget);
      expect(find.byIcon(Icons.school_outlined), findsOneWidget);

      await tester.tap(find.text('继续讲'));
      await tester.pumpAndSettle();
      expect(result, 'keep');

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('结束讲题').last);
      await tester.pumpAndSettle();
      expect(result, 'end');

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(result, isNull);
    });

    testWidgets('barrierDismissible: false 时点遮罩不会关闭', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (context) => const AppDialog(title: '必须选择'),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('必须选择'), findsOneWidget);
    });

    testWidgets('外观：24 圆角、最宽 480，宽版 640；遮罩取自 AppColors.scrim', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          builder: (context) => AppDialog(
            title: '很宽的窗口',
            message: 'x' * 400,
            maxWidth: AppSizes.dialogWide,
          ),
        );
      });
      tester.view.physicalSize = const Size(2400, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final panel = tester.widget<Material>(
        find.descendant(
          of: find.byType(AppDialogPanel),
          matching: find.byType(Material),
        ),
      );
      expect(
        (panel.shape! as RoundedRectangleBorder).borderRadius,
        AppRadii.panel,
      );
      expect(
        tester.getSize(find.byType(AppDialogPanel)).width,
        AppSizes.dialogWide,
      );
      final barrier = tester.widget<ModalBarrier>(
        find.byType(ModalBarrier).last,
      );
      expect(barrier.color, AppColors.light.scrim);
    });

    testWidgets('进入时从 96% 放大到 100%；开启"减少动态效果"时直接是 100%', (tester) async {
      Future<void> open(BuildContext context) => showAppDialog<void>(
        context: context,
        builder: (context) => const AppDialog(title: '标题'),
      );

      await pumpHost(tester, open);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_scaleOf(tester), lessThan(1));
      expect(_scaleOf(tester), greaterThanOrEqualTo(0.96));
      await tester.pumpAndSettle();
      expect(_scaleOf(tester), 1);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();

      await pumpHost(tester, open, disableAnimations: true);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1));
      expect(_scaleOf(tester), 1);
    });

    testWidgets('带图标时标题居中，按钮靠右；内容很高时可以滚动而不溢出', (tester) async {
      tester.view.physicalSize = const Size(1200, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          builder: (context) => AppDialog(
            title: '日志',
            icon: Icons.article_outlined,
            content: SingleChildScrollView(
              child: Column(
                children: [for (var i = 0; i < 60; i++) Text('第 $i 行')],
              ),
            ),
            actions: [AppButton.text(label: '关闭', onPressed: () {})],
          ),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final title = tester.getCenter(find.text('日志')).dx;
      final panel = tester.getCenter(find.byType(AppDialogPanel)).dx;
      expect(title, closeTo(panel, 1));
      expect(
        tester.getCenter(find.text('关闭')).dx,
        greaterThan(panel),
        reason: '按钮靠右',
      );
    });
  });

  group('AppDialogPanel（不是路由的浮层，如护眼提醒）', () {
    testWidgets('直接放进页面也能用，外观与路由弹窗一致', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: AppDialogPanel(
                icon: Icons.visibility_outlined,
                title: '休息一下眼睛吧',
                message: '看看远处 20 秒',
                actions: [AppButton.primary(label: '继续学习', onPressed: () {})],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('休息一下眼睛吧'), findsOneWidget);
      expect(find.text('看看远处 20 秒'), findsOneWidget);
      expect(find.text('继续学习'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    });
  });

  group('showAppToast', () {
    testWidgets('按语气显示图标和文字；同一时间只显示一条', (tester) async {
      await pumpHost(tester, (context) async {
        showAppToast(context, '第一条', tone: AppTone.success);
        showAppToast(context, '第二条', tone: AppTone.hint);
      });
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('第二条'), findsOneWidget);
      expect(find.text('第一条'), findsNothing);
      expect(find.byIcon(AppTone.hint.icon), findsOneWidget);
      expect(find.byIcon(AppTone.success.icon), findsNothing);
    });

    testWidgets('底色是语气的浅底，宽度不超过 560', (tester) async {
      await pumpHost(tester, (context) async {
        showAppToast(context, '这道题已掌握，不会再出现在复习里', tone: AppTone.success);
      });
      tester.view.physicalSize = const Size(2400, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.backgroundColor, AppColors.light.successContainer);
      // SnackBar 组件本身撑满一行，真正浮起的提示条是里面那块 Material
      final bar = find
          .descendant(
            of: find.byType(SnackBar),
            matching: find.byType(Material),
          )
          .first;
      expect(
        tester.getSize(bar).width,
        lessThanOrEqualTo(AppSizes.toastMaxWidth),
      );
    });

    testWidgets('可以带一个操作，点了触发回调', (tester) async {
      var undone = 0;
      await pumpHost(tester, (context) async {
        showAppToast(
          context,
          '已掌握',
          tone: AppTone.success,
          actionLabel: '撤销',
          onAction: () => undone++,
        );
      });
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.text('撤销'));
      await tester.pump();
      expect(undone, 1);
    });

    testWidgets('页面跳转之后，用事先取好的 messenger 仍能提示（保存后跳转的场景）', (tester) async {
      late ScaffoldMessengerState messenger;
      await pumpHost(tester, (context) async {
        messenger = ScaffoldMessenger.of(context);
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (context) => const Scaffold(body: Text('第二页')),
          ),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('第二页'), findsOneWidget);

      // 第二页已经不在了（模拟 context.go 之后原页面被销毁）
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      showAppToastOn(messenger, '已保存到错题本', tone: AppTone.success);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('已保存到错题本'), findsOneWidget);
    });

    testWidgets('深色主题下也是该语气的深色浅底', (tester) async {
      await pumpHost(tester, (context) async {
        showAppToast(context, '出错了', tone: AppTone.hint);
      }, brightness: Brightness.dark);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.backgroundColor, AppColors.dark.hintContainer);
    });
  });

  group('showAppSheet', () {
    testWidgets('弹出和关闭；返回值来自 pop', (tester) async {
      String? result;
      await pumpHost(tester, (context) async {
        result = await showAppSheet<String>(
          context: context,
          isScrollControlled: true,
          enableDrag: false,
          builder: (context) => SizedBox(
            height: 300,
            child: Center(
              child: AppButton.primary(
                label: '关闭面板',
                onPressed: () => Navigator.pop(context, 'done'),
              ),
            ),
          ),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('关闭面板'), findsOneWidget);
      await tester.tap(find.text('关闭面板'));
      await tester.pumpAndSettle();
      expect(result, 'done');
      expect(find.text('关闭面板'), findsNothing);
    });

    testWidgets('外观来自主题：顶部 24 圆角', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppSheet<void>(
          context: context,
          builder: (context) =>
              const SizedBox(height: 200, child: Text('面板内容')),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      // BottomSheet 自己不带 shape，用的是主题里的
      expect(sheet.shape, isNull);
      expect(
        (AppTheme.light().bottomSheetTheme.shape! as RoundedRectangleBorder)
            .borderRadius,
        AppRadii.sheet,
      );
    });
  });

  group('AppMenuButton', () {
    testWidgets('点开菜单选一项；触控区域不小于 48', (tester) async {
      int? picked;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: Center(
              child: AppMenuButton<int>(
                tooltip: '选择错因',
                onSelected: (value) => picked = value,
                itemBuilder: (context) => const [
                  PopupMenuItem(value: 1, child: Text('审题不清')),
                  PopupMenuItem(value: 2, child: Text('计算失误')),
                ],
                child: const TagChip(label: '错因'),
              ),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(PopupMenuButton<int>)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      await tester.tap(find.text('错因'));
      await tester.pumpAndSettle();
      expect(find.text('审题不清'), findsOneWidget);
      await tester.tap(find.text('计算失误'));
      await tester.pumpAndSettle();
      expect(picked, 2);
      expect(find.text('审题不清'), findsNothing);
    });
  });
}
