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
    required this.errors,
  });

  final String? mockContentPreviewAssetPath;
  final String? value;
  final bool isUrl;
  final WebViewController? webViewController;
  final List<String> errors;

  @override
  Widget build(BuildContext context) {
    final String normalizedMockPreviewPath =
        mockContentPreviewAssetPath?.trim() ?? '';

    return Stack(
      fit: StackFit.expand,
      children: [
        value != null && normalizedMockPreviewPath.isNotEmpty
            ? Image.asset(
                normalizedMockPreviewPath,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  unawaited(
                    Sentry.captureException(
                      error,
                      stackTrace: stackTrace,
                      withScope: (scope) => scope.setTag(
                        'operation',
                        'load_content_preview_asset',
                      ),
                    ),
                  );
                  return _buildDefaultContent();
                },
              )
            : _buildDefaultContent(),
        if (errors.isNotEmpty)
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 200),
                  child: Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline,
                            color: Theme.of(
                              context,
                            ).colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Error',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onErrorContainer,
                                    ),
                                  ),
                                  for (final error in errors)
                                    Text(
                                      error,
                                      style: TextStyle(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onErrorContainer,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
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
              ? errors.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : const SizedBox.expand()
              : WebViewWidget(controller: webViewController!)
        : SingleChildScrollView(
            padding: const EdgeInsets.all(8.0),
            child: SelectableText(value!),
          );
  }
}
