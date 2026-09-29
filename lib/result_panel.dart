import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:webview_flutter/webview_flutter.dart';

class ResultPanel extends StatelessWidget {
  const ResultPanel({
    super.key,
    this.mockContentPreviewAssetPath,
    required this.value,
    required this.isUrl,
    required this.webViewController,
  });

  final String? mockContentPreviewAssetPath;
  final String? value;
  final bool isUrl;
  final WebViewController? webViewController;

  @override
  Widget build(BuildContext context) {
    final String normalizedMockPreviewPath =
        mockContentPreviewAssetPath?.trim() ?? '';

    return ConstrainedBox(
      constraints: BoxConstraints.expand(),
      child: value != null && normalizedMockPreviewPath.isNotEmpty
          ? Image.asset(
              normalizedMockPreviewPath,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) {
                unawaited(
                  Sentry.captureException(
                    error,
                    stackTrace: stackTrace,
                    withScope: (scope) =>
                        scope.setTag('operation', 'load_content_preview_asset'),
                  ),
                );
                return _buildDefaultContent();
              },
            )
          : _buildDefaultContent(),
    );
  }

  Widget _buildDefaultContent() {
    return value == null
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
        ? webViewController == null
              ? const Center(child: CircularProgressIndicator())
              : WebViewWidget(controller: webViewController!)
        : SingleChildScrollView(
            padding: const EdgeInsets.all(8.0),
            child: SelectableText(value!),
          );
  }
}
