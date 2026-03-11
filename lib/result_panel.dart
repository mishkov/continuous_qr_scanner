import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ResultPanel extends StatelessWidget {
  const ResultPanel({
    required this.value,
    required this.isUrl,
    required this.webViewController,
  });

  final String? value;
  final bool isUrl;
  final WebViewController webViewController;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints.expand(),
      child: value == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Waiting for QR code...',
                  style: TextStyle(color: Colors.white70, fontSize: 16),
                ),
              ),
            )
          : isUrl
          ? WebViewWidget(controller: webViewController)
          : SingleChildScrollView(
              padding: const EdgeInsets.all(8.0),
              child: SelectableText(value!),
            ),
    );
  }
}
