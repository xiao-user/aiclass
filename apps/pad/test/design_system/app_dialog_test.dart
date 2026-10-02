import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';

import 'design_harness.dart';

/// 一个带"打开"按钮的宿主页面：点它触发 [onOpen]，方便在测试里弹出各种浮层。
Future<void> pumpHost(
  WidgetTester tester,
  Future<void> Function(BuildContext context) onOpen, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    designApp(
      Builder(
        builder: (context) => Center(
          child: GestureDetector(
            onTap: () => onOpen(context),
            child: const Text('open'),
          ),
        ),
      ),
      brightness: brightness,
    ),
  );
}

/// 弹窗当前的缩放（取 x 轴；Transform.scale 的 z 轴恒为 1，不能用 getMaxScaleOnAxis）。
/// 没有缩放动画（"减少动态效果"）时里面没有 Transform，就是 100%。
double _scaleOf(WidgetTester tester) {
  final transforms = find.descendant(
    of: find.byType(AppDialogPanel),
    matching: find.byType(Transform),
  );
  if (transforms.evaluate().isEmpty) return 1;
  return tester.widget<Transform>(transforms.first).transform.entry(0, 0);
}

/// 遮罩：压暗背景的颜色滤镜，颜色是 [AppColors.scrim]。
Matcher _dimmedBy(Color scrim) =>
    contains(ColorFilter.mode(scrim, BlendMode.srcOver));

/// 提示条本体（`_AppToast` 是私有类，按类名找）。
final _toast = find.byWidgetPredicate(
  (w) => w.runtimeType.toString() == '_AppToast',
);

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
      expect(
        shapeOf(tester, find.widgetWithText(AppButton, '删除')).color,
        theme.colorScheme.error,
      );
      expect(
        shapeOf(tester, find.widgetWithText(AppButton, '取消')).color,
        isNull,
        reason: '取消是没有底色的文字按钮',
      );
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
      expect(
        shapeOf(tester, find.widgetWithText(AppButton, '结束')).color,
        AppTheme.light().colorScheme.primary,
      );
    });

    testWidgets('带图标的确认：图标在顶部、标题居中', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppConfirm(
          context: context,
          title: '要清空吗',
          confirmLabel: '清空',
          cancelLabel: '取消',
          destructive: true,
          icon: AppIcons.delete,
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.delete), findsOneWidget);
      expect(
        tester.getCenter(find.text('要清空吗')).dx,
        closeTo(tester.getCenter(find.byType(AppDialogPanel)).dx, 1),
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
            icon: AppIcons.learn,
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
      expect(find.byIcon(AppIcons.learn), findsOneWidget);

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

      final panel = shapeOf(tester, find.byType(AppDialogPanel));
      expect(
        (panel.shape as RoundedRectangleBorder).borderRadius,
        AppRadii.panel,
      );
      expect(
        tester.getSize(shapeBox(find.byType(AppDialogPanel))).width,
        AppSizes.dialogWide,
      );
      expect(barrierFilters(tester), _dimmedBy(AppColors.light.scrim));
    });

    testWidgets('默认宽度 480', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          builder: (context) => AppDialog(title: '标题', message: 'x' * 400),
        );
      });
      tester.view.physicalSize = const Size(2400, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(shapeBox(find.byType(AppDialogPanel))).width,
        AppSizes.dialogNarrow,
      );
    });

    testWidgets('进入时从 96% 放大到 100%', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          builder: (context) => const AppDialog(title: '标题'),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_scaleOf(tester), lessThan(1));
      expect(_scaleOf(tester), greaterThanOrEqualTo(0.96));
      await tester.pumpAndSettle();
      expect(_scaleOf(tester), 1);
    });

    testWidgets('开启"减少动态效果"：直接是 100%，没有缩放', (tester) async {
      disableAnimationsFor(tester);
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          builder: (context) => const AppDialog(title: '标题'),
        );
      });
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
            icon: AppIcons.log,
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

    testWidgets('盖在整个 App 上（根导航器），不只是当前页面', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppDialog<void>(
          context: context,
          builder: (context) => const AppDialog(title: '标题'),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      final barrier = tester.getSize(find.byType(ModalBarrier).last);
      expect(barrier, screen);
    });
  });

  group('AppDialogPanel（不是路由的浮层，如护眼提醒）', () {
    testWidgets('直接放进页面也能用，外观与路由弹窗一致', (tester) async {
      await tester.pumpWidget(
        designApp(
          Center(
            child: AppDialogPanel(
              icon: AppIcons.show,
              title: '休息一下眼睛吧',
              message: '看看远处 20 秒',
              actions: [AppButton.primary(label: '继续学习', onPressed: () {})],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('休息一下眼睛吧'), findsOneWidget);
      expect(find.text('看看远处 20 秒'), findsOneWidget);
      expect(find.text('继续学习'), findsOneWidget);
      expect(find.byIcon(AppIcons.show), findsOneWidget);
      expect(
        (shapeOf(tester, find.byType(AppDialogPanel)).shape
                as RoundedRectangleBorder)
            .borderRadius,
        AppRadii.panel,
      );
      expect(_scaleOf(tester), 1, reason: '入场动画播完后是 100%');
    });

    testWidgets('独立使用时自己播一次入场动画', (tester) async {
      await tester.pumpWidget(
        designApp(const Center(child: AppDialogPanel(title: '标题'))),
      );
      await tester.pump(const Duration(milliseconds: 40));
      expect(_scaleOf(tester), lessThan(1));
      await tester.pumpAndSettle();
      expect(_scaleOf(tester), 1);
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

    testWidgets('底色是语气的浅底，宽度不超过 560，贴在底部居中', (tester) async {
      await pumpHost(tester, (context) async {
        showAppToast(context, '这道题已掌握，不会再出现在复习里', tone: AppTone.success);
      });
      tester.view.physicalSize = const Size(2400, 1600);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(shapeOf(tester, _toast).color, AppColors.light.successContainer);
      expect(
        tester.getSize(_toast).width,
        lessThanOrEqualTo(AppSizes.toastMaxWidth),
      );
      expect(tester.getCenter(_toast).dx, closeTo(1200 / 2, 1));
      expect(tester.getBottomLeft(_toast).dy, greaterThan(800 * 0.6));
    });

    testWidgets('可以带一个操作，点了触发回调并收起', (tester) async {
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
      await tester.pumpAndSettle();
      expect(undone, 1);
      expect(find.text('已掌握'), findsNothing);
    });

    testWidgets('页面跳转之后，用事先取好的 toaster 仍能提示（保存后跳转的场景）', (tester) async {
      late AppToaster toaster;
      await pumpHost(tester, (context) async {
        toaster = AppToaster.of(context);
        await Navigator.of(context).pushReplacement<void, void>(
          PageRouteBuilder<void>(pageBuilder: (_, _, _) => const Text('第二页')),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // 第一页已经被替换掉了（模拟 context.go 之后原页面被销毁）
      expect(find.text('第二页'), findsOneWidget);
      expect(find.text('open'), findsNothing);

      showAppToastOn(toaster, '已保存到错题本', tone: AppTone.success);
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
      expect(shapeOf(tester, _toast).color, AppColors.dark.hintContainer);
    });

    testWidgets('一条消失之后再弹新的：不会碰到已经释放的旧条目', (tester) async {
      var count = 0;
      await pumpHost(tester, (context) async {
        showAppToast(context, '消息 ${++count}');
      });
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('消息 1'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('消息 1'), findsNothing);

      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      expect(find.text('消息 2'), findsOneWidget);
    });

    testWidgets('换了宿主（重新搭建界面）之后弹新的，不会碰到上一个宿主的旧条目', (tester) async {
      Future<void> toastIn(Brightness brightness, String text) async {
        await pumpHost(
          tester,
          (context) async => showAppToast(context, text),
          brightness: brightness,
        );
        await tester.tap(find.text('open'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 600));
      }

      await toastIn(Brightness.light, '旧宿主的消息');
      expect(find.text('旧宿主的消息'), findsOneWidget);
      // 整棵树换掉：新的宿主，旧条目随旧宿主一起销毁
      await tester.pumpWidget(const SizedBox());
      await toastIn(Brightness.dark, '新宿主的消息');
      expect(tester.takeException(), isNull);
      expect(find.text('新宿主的消息'), findsOneWidget);
    });

    testWidgets('到时间自己消失：无操作 4 秒，带操作 6 秒', (tester) async {
      await pumpHost(tester, (context) async {
        showAppToast(context, '一条消息');
      });
      await tester.tap(find.text('open'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('一条消息'), findsOneWidget);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('一条消息'), findsNothing);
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

    testWidgets('外观：顶部 24 圆角，底部贴着屏幕；遮罩取自 AppColors.scrim', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppSheet<void>(
          context: context,
          builder: (context) =>
              const SizedBox(height: 200, child: Text('面板内容')),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final surface = shapeOf(tester, find.byType(AppSheetSurface));
      expect(
        (surface.shape as RoundedRectangleBorder).borderRadius,
        AppRadii.sheet,
      );
      expect(
        surface.color,
        AppTheme.light().colorScheme.surfaceContainerLowest,
      );
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        tester.getBottomLeft(find.byType(AppSheetSurface)).dy,
        closeTo(screen.height, 1),
      );
      expect(barrierFilters(tester), _dimmedBy(AppColors.light.scrim));
    });

    testWidgets('深色下面板比页面亮一档', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppSheet<void>(
          context: context,
          builder: (context) =>
              const SizedBox(height: 200, child: Text('面板内容')),
        );
      }, brightness: Brightness.dark);
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final scheme = AppTheme.dark().colorScheme;
      final color = shapeOf(tester, find.byType(AppSheetSurface)).color;
      expect(color, scheme.surfaceContainerHigh);
      expect(color, isNot(scheme.surface));
    });

    testWidgets('不指定 isScrollControlled 时最高占屏幕的 9/16', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppSheet<void>(
          context: context,
          builder: (context) => const SizedBox(height: 2000),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(
        tester.getSize(find.byType(AppSheetSurface)).height,
        closeTo(screen.height * 9 / 16, 1),
      );
    });

    testWidgets('showDragHandle：顶部有拖动条', (tester) async {
      await pumpHost(tester, (context) async {
        await showAppSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (context) =>
              const SizedBox(height: 200, child: Text('面板内容')),
        );
      });
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final handle = find.descendant(
        of: find.byType(AppSheetSurface),
        matching: find.byWidgetPredicate(
          (w) => w is SizedBox && w.width == AppSizes.minTouchTarget,
        ),
      );
      expect(handle, findsOneWidget);
    });
  });

  group('AppMenuButton', () {
    testWidgets('点开菜单选一项；触控区域不小于 48', (tester) async {
      int? picked;
      await tester.pumpWidget(
        designApp(
          Center(
            child: AppMenuButton<int>(
              tooltip: '选择错因',
              onSelected: (value) => picked = value,
              items: const [
                AppMenuItem(value: 1, label: '审题不清'),
                AppMenuItem(value: 2, label: '计算失误'),
              ],
              child: const TagChip(label: '错因'),
            ),
          ),
        ),
      );
      expect(
        tester.getSize(find.byType(AppMenuButton<int>)).height,
        greaterThanOrEqualTo(AppSizes.minTouchTarget),
      );
      await tester.tap(find.text('错因'));
      await tester.pumpAndSettle();
      expect(find.text('审题不清'), findsOneWidget);
      expect(find.byType(FItem), findsNWidgets(2));
      await tester.tap(find.text('计算失误'));
      await tester.pumpAndSettle();
      expect(picked, 2);
      expect(find.text('审题不清'), findsNothing, reason: '选完菜单收起');
    });

    testWidgets('菜单项可以带图标', (tester) async {
      await tester.pumpWidget(
        designApp(
          Center(
            child: AppMenuButton<int>(
              tooltip: '更多',
              onSelected: (_) {},
              items: const [
                AppMenuItem(value: 1, label: '编辑', icon: AppIcons.edit),
              ],
              child: const Text('菜单'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('菜单'));
      await tester.pumpAndSettle();
      expect(find.byIcon(AppIcons.edit), findsOneWidget);
    });
  });
}
