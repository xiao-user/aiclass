import 'dart:convert';
import 'dart:io';
import 'dart:ui' show ImageByteFormat;

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'design_harness.dart';

Future<void> _fonts(WidgetTester tester) async {
  if (!const bool.fromEnvironment('DIALOG_VISUAL_PROOF')) return;
  await tester.runAsync(() async {
    final manifest =
        jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
    for (final entry in manifest.cast<Map<String, dynamic>>()) {
      final loader = FontLoader(entry['family'] as String);
      for (final font
          in (entry['fonts'] as List).cast<Map<String, dynamic>>()) {
        loader.addFont(rootBundle.load(font['asset'] as String));
      }
      await loader.load();
    }
  });
}

Future<void> _proof(WidgetTester tester, String name) async {
  const path = String.fromEnvironment('DIALOG_PROOF_DIR');
  if (!const bool.fromEnvironment('DIALOG_VISUAL_PROOF') || path.isEmpty) {
    return;
  }
  await tester.runAsync(() async {
    final context = tester.element(find.byType(AppDialogFrame));
    final illustrations = find.descendant(
      of: find.byType(AppDialogFrame),
      matching: find.byType(Image),
    );
    for (final image in tester.widgetList<Image>(illustrations)) {
      await precacheImage(image.image, context);
    }
  });
  await tester.pump();
  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final image = await (view.debugLayer! as OffsetLayer).toImage(
      view.paintBounds,
    );
    final bytes = await image.toByteData(format: ImageByteFormat.png);
    await Directory(path).create(recursive: true);
    await File('$path/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  for (final size in [
    const Size(1180, 820),
    const Size(820, 1180),
    const Size(320, 568),
  ]) {
    for (final form in [false, true]) {
      testWidgets('异形弹窗 $size，表单=$form：内容可滚动，长操作始终可达', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _fonts(tester);
        var saved = false;
        await tester.pumpWidget(
          designApp(
            Builder(
              builder: (context) => Center(
                child: AppButton.primary(
                  label: '打开',
                  onPressed: () => showAppDialog<void>(
                    context: context,
                    builder: (dialog) => AppDialog(
                      title: form ? '编辑并保存这道题的个人解析与学习记录' : '作答未完成，是否确认退出？',
                      message: form
                          ? '内容按实际长度排版，不拉伸顶部角色和圆角。' * 12
                          : '退出后会暂存已经提交的作答记录。',
                      content: form
                          ? const Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AppTextField(label: '个人解析'),
                                SizedBox(height: AppSpacing.l),
                                Text('保留原答案，仅保存自己的补充。'),
                              ],
                            )
                          : null,
                      actions: [
                        AppButton.outline(
                          label: form ? '返回继续修改这道题的解析' : '暂存并退出',
                          onPressed: () => Navigator.pop(dialog),
                        ),
                        AppButton.primary(
                          label: form ? '确认保存个人解析与学习记录' : '继续作答',
                          onPressed: () {
                            saved = true;
                            Navigator.pop(dialog);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            textScaler: const TextScaler.linear(1.3),
          ),
        );
        await tester.tap(find.text('打开'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AppDialogFrame), findsOneWidget);
        final surface = tester.getRect(
          find.byKey(const ValueKey('app-dialog-surface')),
        );
        expect(surface.width, lessThanOrEqualTo(AppSizes.dialogNarrow));
        if (!form) await _proof(tester, 'confirm-${size.width.toInt()}');
        final save = find.widgetWithText(
          AppButton,
          form ? '确认保存个人解析与学习记录' : '继续作答',
        );
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(saved, isTrue);
        expect(find.byType(AppDialogFrame), findsNothing);
      });
    }
  }

  testWidgets('软键盘、长表单和多行按钮，确认关闭后输入控件安全释放', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      designApp(
        Builder(
          builder: (context) => Center(
            child: AppButton.primary(
              label: '编辑',
              onPressed: () => showAppDialog<void>(
                context: context,
                builder: (dialog) => AppDialog(
                  title: '保存解析',
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppTextField(
                        controller: controller,
                        label: '内容',
                        maxLines: 6,
                        minLines: 3,
                      ),
                      Text('一段需要完整阅读的说明。' * 40),
                    ],
                  ),
                  actions: [
                    AppButton.primary(
                      label: '保存',
                      onPressed: () => Navigator.pop(dialog),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        textScaler: const TextScaler.linear(1.3),
      ),
    );
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 350);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), '我的解析');
    expect(tester.takeException(), isNull);
    final save = find.widgetWithText(AppButton, '保存');
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(controller.text, '我的解析');
    expect(find.byType(AppDialog), findsNothing);
  });

  testWidgets('点输入框后键盘升起又收起：两种排法来回切换，输入框不重建、焦点和键盘都在', (tester) async {
    // iPad 横屏 + 三个按钮的表单弹窗：键盘升起后剩余高度不够，换成整体滚动
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      designApp(
        Builder(
          builder: (context) => Center(
            child: AppButton.primary(
              label: '设置',
              onPressed: () => showAppDialog<void>(
                context: context,
                builder: (dialog) => AppDialog(
                  title: '网关地址与令牌',
                  maxWidth: AppSizes.dialogWide,
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(controller: controller, label: '网关地址'),
                      const SizedBox(height: AppSpacing.l),
                      const AppTextField(label: '访问令牌', helper: '开了令牌校验时必填'),
                    ],
                  ),
                  actions: [
                    AppButton.text(label: '恢复默认', onPressed: () {}),
                    AppButton.outline(label: '测试连接', onPressed: () {}),
                    AppButton.primary(
                      label: '保存',
                      onPressed: () => Navigator.pop(dialog),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('设置'));
    await tester.pumpAndSettle();
    final input = find.byType(EditableText).first;
    bool scrollsWithButtons() => find
        .ancestor(
          of: find.byType(AppDialogActions),
          matching: find.byType(SingleChildScrollView),
        )
        .evaluate()
        .isNotEmpty;
    expect(scrollsWithButtons(), isFalse);

    await tester.tap(input);
    await tester.pump();
    await tester.enterText(input, 'http://home.local:8787');
    final field = tester.state<EditableTextState>(input);
    expect(field.widget.focusNode.hasFocus, isTrue);

    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await tester.pumpAndSettle();
    expect(scrollsWithButtons(), isTrue);
    expect(tester.state<EditableTextState>(input), same(field));
    expect(field.widget.focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(tester.getRect(input).bottom, lessThanOrEqualTo(820 - 400));

    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(scrollsWithButtons(), isFalse);
    expect(tester.state<EditableTextState>(input), same(field));
    expect(field.widget.focusNode.hasFocus, isTrue);
    expect(controller.text, 'http://home.local:8787');
    expect(tester.takeException(), isNull);
  });

  testWidgets('暗色主题与可选顶部槽位，装饰不进入读屏内容', (tester) async {
    await _fonts(tester);
    await tester.pumpWidget(
      designApp(
        const Center(
          child: AppDialogPanel(
            title: '休息一下眼睛',
            message: '看看远处，再继续学习。',
            header: AppChip(label: '护眼休息'),
          ),
        ),
        brightness: Brightness.dark,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('护眼休息'), findsOneWidget);
    final surface = tester.widget<DecoratedBox>(
      find.byKey(const ValueKey('app-dialog-surface')),
    );
    expect((surface.decoration as ShapeDecoration).color, AppColors.dark.block);
    await _proof(tester, 'dark');
    expect(tester.takeException(), isNull);
  });
}
