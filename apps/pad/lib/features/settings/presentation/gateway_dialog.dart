import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/gateway_endpoint.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';

/// 开发者选项：改网关地址和访问令牌，并试一下能不能连上。
///
/// Mac 换了 IP、或者要换成云上的网关，在这里改就行，不用重新打包。
class GatewayDialog extends ConsumerStatefulWidget {
  const GatewayDialog({super.key});

  @override
  ConsumerState<GatewayDialog> createState() => _GatewayDialogState();
}

class _GatewayDialogState extends ConsumerState<GatewayDialog> {
  late final TextEditingController _url;
  late final TextEditingController _token;
  GatewayCheck? _result;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final endpoint = ref.read(gatewayEndpointProvider);
    _url = TextEditingController(text: endpoint.baseUrl);
    _token = TextEditingController(text: endpoint.token ?? '');
  }

  @override
  void dispose() {
    _url.dispose();
    _token.dispose();
    super.dispose();
  }

  Future<void> _test() async {
    final url = normalizeBaseUrl(_url.text);
    if (url == null) return;
    final token = _token.text.trim();
    final check = ref.read(gatewayCheckerProvider);
    setState(() {
      _testing = true;
      _result = null;
    });
    final result = await check(url, token.isEmpty ? null : token);
    if (!mounted) return;
    setState(() {
      _testing = false;
      _result = result;
    });
  }

  Future<void> _save() async {
    await ref
        .read(gatewayEndpointProvider.notifier)
        .update(baseUrl: _url.text, token: _token.text);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _useDefault() async {
    await ref.read(gatewayEndpointProvider.notifier).update();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final result = _result;
    return AppDialog(
      title: l10n.devGateway,
      maxWidth: AppSizes.dialogWide,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _url,
            label: l10n.devGatewayAddress,
            hint: 'http://hongsegeming.local:8787',
            keyboardType: TextInputType.url,
          ),
          const SizedBox(height: AppSpacing.l),
          AppTextField(
            controller: _token,
            label: l10n.devGatewayToken,
            helper: l10n.devGatewayTokenHelper,
            obscureText: true,
          ),
          if (result != null) ...[
            const SizedBox(height: AppSpacing.l),
            switch (result) {
              GatewayReachable(:final client) => AppCallout(
                tone: AppTone.success,
                message: client == null
                    ? l10n.devGatewayOk
                    : l10n.devGatewayOkAs(client),
              ),
              GatewayUnauthorized() => AppCallout(
                tone: AppTone.corrective,
                message: l10n.devGatewayUnauthorized,
              ),
              GatewayUnreachable() => AppCallout(
                tone: AppTone.corrective,
                message: l10n.devGatewayUnreachable,
              ),
            },
          ],
        ],
      ),
      actions: [
        AppButton.text(onPressed: _useDefault, label: l10n.devGatewayDefault),
        AppButton.outline(
          onPressed: _testing ? null : _test,
          loading: _testing,
          label: l10n.devGatewayTest,
        ),
        AppButton.primary(onPressed: _save, label: l10n.commonSave),
      ],
    );
  }
}
