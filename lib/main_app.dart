import 'dart:async';

import 'package:continuous_qr_scanner/analytics/analytics_controller.dart';
import 'package:continuous_qr_scanner/analytics/analytics_scope.dart';
import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/app_config.dart';
import 'package:continuous_qr_scanner/privacy_onboarding.dart';
import 'package:continuous_qr_scanner/scan_settings_store.dart';
import 'package:continuous_qr_scanner/scanner_page.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

class MainApp extends StatefulWidget {
  const MainApp({super.key, this.analytics, required this.settingsStore});

  final AnalyticsController? analytics;
  final ScanSettingsStore settingsStore;

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  bool _backgrounded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && !_backgrounded) {
      _backgrounded = true;
      unawaited(widget.analytics?.track(AnalyticsEvent.appBackgrounded));
    } else if (state == AppLifecycleState.resumed && _backgrounded) {
      _backgrounded = false;
      unawaited(widget.analytics?.track(AnalyticsEvent.appOpened));
    }
  }

  @override
  Widget build(BuildContext context) {
    final analytics = widget.analytics;
    final app = MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorObservers: [SentryNavigatorObserver()],
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: analytics != null
          ? PrivacyOnboarding(
              analytics: analytics,
              scannerBuilder: _buildScanner,
            )
          : _buildScanner(context),
    );
    return widget.analytics == null
        ? app
        : AnalyticsScope(controller: widget.analytics!, child: app);
  }

  Widget _buildScanner(BuildContext context) => ScannerPage(
    settingsStore: widget.settingsStore,
    initialValue: AppConfig.mockContentValue.isNotEmpty
        ? AppConfig.mockContentValue
        : AppConfig.mockQrValue,
    mockContentPreviewAssetPath: AppConfig.mockContentPreviewAssetPath,
    mockPreviewAssetPath: AppConfig.mockCameraPreviewAssetPath,
    useMockScanner: AppConfig.useMockScanner,
  );
}
