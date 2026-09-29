import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class UrlPreviewPage extends StatefulWidget {
  const UrlPreviewPage({super.key, required this.url});

  final String url;

  @override
  State<UrlPreviewPage> createState() => _UrlPreviewPageState();
}

class _UrlPreviewPageState extends State<UrlPreviewPage> {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = WebViewController();
    unawaited(_openUrl());
  }

  Future<void> _openUrl() async {
    try {
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) {
              setState(() {
                _loading = true;
                _error = null;
              });
            }
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              setState(() {
                _error = error.description;
                _loading = false;
              });
            }
          },
          onSslAuthError: (error) {
            unawaited(error.cancel());
            if (mounted) {
              setState(() {
                _error = 'SSL authentication failed.';
                _loading = false;
              });
            }
          },
        ),
      );
      await _controller.loadRequest(Uri.parse(widget.url));
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = 'Could not open this URL.';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('URL preview')),
      body: Stack(
        children: [
          WebViewWidget(controller: _controller),
          if (_loading) const Center(child: CircularProgressIndicator()),
          if (_error != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_error!, textAlign: TextAlign.center),
              ),
            ),
        ],
      ),
    );
  }
}
