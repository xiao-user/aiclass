import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../design_system/design_system.dart';
import '../../../../l10n/l10n.dart';
import '../../domain/tutor_block.dart';

/// 互动内容块：在 WebView 中运行网关下发的 HTML（几何演示、课件、AI 生成的可视化）。
///
/// 安全：只允许加载内嵌内容，禁止跳转到任何外部链接；页面通过 `AiClass.postMessage`
/// 回报内容高度，容器随之调整。
class InteractiveBlockView extends StatefulWidget {
  const InteractiveBlockView({super.key, required this.block});

  final InteractiveBlock block;

  static const shellAsset = 'assets/web/interactive_shell.html';

  @override
  State<InteractiveBlockView> createState() => _InteractiveBlockViewState();
}

class _InteractiveBlockViewState extends State<InteractiveBlockView> {
  WebViewController? _controller;
  late double _height = widget.block.height;
  bool _loaded = false;

  bool get _supported => WebViewPlatform.instance != null;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_supported && !_loaded) {
      _loaded = true;
      _load(Theme.of(context).brightness == Brightness.dark);
    }
  }

  Future<void> _load(bool dark) async {
    final shell = await rootBundle.loadString(InteractiveBlockView.shellAsset);
    final html = shell
        .replaceFirst('{{THEME}}', dark ? 'dark' : 'light')
        .replaceFirst('{{CONTENT}}', widget.block.html);
    final controller = WebViewController();
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await controller.setBackgroundColor(Colors.transparent);
    await controller.setNavigationDelegate(
      NavigationDelegate(
        onNavigationRequest: (request) =>
            request.url.startsWith('about:') || request.url.startsWith('data:')
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ),
    );
    await controller.addJavaScriptChannel(
      'AiClass',
      onMessageReceived: (message) {
        final height = double.tryParse(message.message);
        if (height != null && mounted) {
          setState(() => _height = height.clamp(120, 900).toDouble());
        }
      },
    );
    await controller.loadHtmlString(html);
    if (mounted) setState(() => _controller = controller);
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.block.title != null) ...[
          Text(widget.block.title!, style: context.textStyles.titleSmall),
          const SizedBox(height: AppSpacing.s),
        ],
        ClipRRect(
          borderRadius: AppRadii.control,
          child: SizedBox(
            height: _height,
            child: !_supported
                ? Center(child: Text(context.l10n.tutorInteractiveUnavailable))
                : controller == null
                ? const Center(child: CircularProgressIndicator())
                : WebViewWidget(controller: controller),
          ),
        ),
      ],
    );
  }
}
