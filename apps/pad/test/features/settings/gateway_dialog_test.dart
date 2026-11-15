import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/core/network/gateway_endpoint.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/features/settings/presentation/gateway_dialog.dart';
import 'package:aiclass_pad/l10n/generated/app_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

AppConfig _config() => const AppConfig(
  environment: AppEnvironment.dev,
  apiBaseUrl: 'http://192.168.2.105:8787',
  useMockServices: false,
  seedDemoData: false,
  appVersion: 'test',
  nativeInk: false,
);

/// 弹出网关设置弹窗的宿主页；[check] 是假的"测试连接"。
Future<ProviderContainer> _open(
  WidgetTester tester,
  GatewayChecker check,
) async {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(_config()),
      secureStoreProvider.overrideWithValue(InMemorySecureStore()),
      gatewayCheckerProvider.overrideWithValue(check),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('zh', 'CN'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: [
          AppLocalizations.delegate,
          ...AppDesignScope.localizationsDelegates,
        ],
        builder: (context, child) => AppDesignScope(child: child!),
        home: Builder(
          builder: (context) => Center(
            child: GestureDetector(
              onTap: () => showAppDialog<void>(
                context: context,
                builder: (context) => const GatewayDialog(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return container;
}

Finder _field(int index) => find.byType(EditableText).at(index);

void main() {
  testWidgets('显示当前地址，改完测试、保存后网络层换到新地址', (tester) async {
    final asked = <(String, String?)>[];
    final container = await _open(tester, (url, token) async {
      asked.add((url, token));
      return const GatewayReachable(client: 'ipad-liu');
    });
    expect(find.text('网关地址与令牌'), findsOneWidget);
    expect(
      tester.widget<EditableText>(_field(0)).controller.text,
      'http://192.168.2.105:8787',
    );

    await tester.enterText(_field(0), '10.0.0.8:8787');
    await tester.enterText(_field(1), ' tok-1 ');
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    // 测试的是整理过的地址、去掉空白的令牌；还没保存
    expect(asked, [('http://10.0.0.8:8787', 'tok-1')]);
    expect(find.text('连接成功：ipad-liu'), findsOneWidget);
    expect(
      container.read(gatewayEndpointProvider).baseUrl,
      'http://192.168.2.105:8787',
    );

    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('网关地址与令牌'), findsNothing);
    final endpoint = container.read(gatewayEndpointProvider);
    expect(endpoint.baseUrl, 'http://10.0.0.8:8787');
    expect(endpoint.token, 'tok-1');
  });

  testWidgets('横屏点地址框弹出键盘：输入框不丢焦点，键盘不会刚升起就被收回', (tester) async {
    // iPad Air 横屏，系统键盘约 400 高：弹窗可用高度变小，会换成整体滚动的排法
    tester.view.physicalSize = const Size(1180, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await _open(tester, (_, _) async => const GatewayReachable());

    await tester.tap(_field(0));
    await tester.pump();
    final field = tester.state<EditableTextState>(_field(0));
    expect(field.widget.focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);

    tester.view.viewInsets = const FakeViewPadding(bottom: 400);
    await tester.pumpAndSettle();

    expect(tester.state<EditableTextState>(_field(0)), same(field));
    expect(field.widget.focusNode.hasFocus, isTrue);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('令牌不对、连不上时给出明确的提示', (tester) async {
    var result = const GatewayUnauthorized() as GatewayCheck;
    await _open(tester, (url, token) async => result);

    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(find.text('连上了，但令牌不对，或者还没填'), findsOneWidget);

    result = const GatewayUnreachable();
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(find.textContaining('连不上这个地址'), findsOneWidget);
    expect(find.text('连上了，但令牌不对，或者还没填'), findsNothing);
  });

  testWidgets('恢复默认：清掉改过的地址', (tester) async {
    final container = await _open(
      tester,
      (_, _) async => const GatewayReachable(),
    );
    await container
        .read(gatewayEndpointProvider.notifier)
        .update(baseUrl: 'http://x:1', token: 'tok');
    expect(container.read(gatewayEndpointProvider).baseUrl, 'http://x:1');

    await tester.tap(find.text('恢复默认'));
    await tester.pumpAndSettle();
    expect(
      container.read(gatewayEndpointProvider).baseUrl,
      'http://192.168.2.105:8787',
    );
    expect(container.read(gatewayEndpointProvider).token, isNull);
  });
}
