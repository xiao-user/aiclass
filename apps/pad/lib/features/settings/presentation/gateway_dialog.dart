import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/gateway_endpoint.dart';
import '../../../design_system/design_system.dart';
import '../../../l10n/l10n.dart';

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
  String? _verifiedToken;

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
      _verifiedToken = result is GatewayReachable ? token : null;
    });
  }

  Future<void> _save() async {
    if (ref.read(appConfigProvider).isProduction &&
        (_verifiedToken == null || _verifiedToken != _token.text.trim())) {
      return;
    }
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
    final production = ref.watch(appConfigProvider).isProduction;
    final result = _result;
    return AppDialog(
      title: production ? l10n.learningService : l10n.devGateway,
      maxWidth: AppSizes.dialogWide,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!production) ...[
            AppTextField(
              controller: _url,
              label: l10n.devGatewayAddress,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: AppSpacing.l),
          ],
          AppTextField(
            controller: _token,
            label: production
                ? l10n.learningServiceToken
                : l10n.devGatewayToken,
            helper: production ? null : l10n.devGatewayTokenHelper,
            onChanged: (_) {
              if (_result == null) return;
              setState(() {
                _result = null;
                _verifiedToken = null;
              });
            },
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
              GatewayWrongRole() => AppCallout(
                tone: AppTone.corrective,
                message: l10n.devGatewayWrongRole,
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
        if (!production)
          AppButton.text(onPressed: _useDefault, label: l10n.devGatewayDefault),
        AppButton.outline(
          onPressed: _testing ? null : _test,
          loading: _testing,
          label: l10n.devGatewayTest,
        ),
        AppButton.primary(
          onPressed:
              _testing ||
                  (production &&
                      (_verifiedToken == null ||
                          _verifiedToken != _token.text.trim()))
              ? null
              : _save,
          label: l10n.commonSave,
        ),
      ],
    );
  }
}
