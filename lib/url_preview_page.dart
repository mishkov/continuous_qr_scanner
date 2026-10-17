import 'dart:async';

import 'package:continuous_qr_scanner/analytics/analytics_scope.dart';
import 'package:continuous_qr_scanner/analytics/preview_analytics.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

class UrlPreviewPage extends StatefulWidget {
  const UrlPreviewPage({super.key, required this.url});

  final String url;

  @override
  State<UrlPreviewPage> createState() => _UrlPreviewPageState();
}

class _UrlPreviewPageState extends State<UrlPreviewPage>
    with WidgetsBindingObserver {
  late final WebViewController _controller;
  bool _loading = true;
  String? _error;
  PreviewAnalytics? _analytics;
  Uri? _mainDocument;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller = WebViewController();
  }

  // TODO: just question: can we do this initStae?
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_analytics != null) return;
    _analytics = PreviewAnalytics(
      AnalyticsScope.maybeOf(context),
      source: 'history',
    );
    unawaited(_openUrl());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _analytics?.finish('interrupted', reason: 'disposed');
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _analytics?.finish('interrupted', reason: 'background');
    }
  }

  Future<void> _openUrl() async {
    try {
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (url) {
            _mainDocument = Uri.tryParse(url);
            if (mounted) {
              setState(() {
                _loading = true;
                _error = null;
              });
            }
          },
          onPageFinished: (_) {
            _analytics?.finish('success');
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              _analytics?.finish('error', errorKind: 'network');
              setState(() {
                _error = error.description;
                _loading = false;
              });
            } else if (error.isForMainFrame != true) {
              _analytics?.resourceError('resource');
            }
          },
          onHttpError: (error) {
            final resource = error.request?.uri ?? error.response?.uri;
            if (resource != null && resource == _mainDocument) {
              _analytics?.finish(
                'error',
                errorKind: 'http',
                httpStatus: error.response?.statusCode,
              );
            } else {
              _analytics?.resourceError(
                'http',
                httpStatus: error.response?.statusCode,
              );
            }
          },
          onSslAuthError: (error) {
            _analytics?.finish('error', errorKind: 'ssl');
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
      _analytics?.finish('error', errorKind: 'initialization');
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
