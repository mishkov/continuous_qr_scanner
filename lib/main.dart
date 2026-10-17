import 'package:continuous_qr_scanner/analytics/analytics_controller.dart';
import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/analytics/analytics_store.dart';
import 'package:continuous_qr_scanner/analytics/posthog_analytics_service.dart';
import 'package:continuous_qr_scanner/app_config.dart';
import 'package:continuous_qr_scanner/main_app.dart';
import 'package:continuous_qr_scanner/scan_settings_store.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

Future<void> main() async {
  await SentryFlutter.init((options) {
    options.dsn =
        'https://84bb0c735890bf7722e9504f16554366@o4504197551554560.ingest.us.sentry.io/4512165017616384';
    options.sampleRate = 1.0;
    options.sendDefaultPii = false;
  }, appRunner: _startApp);
}

Future<void> _startApp() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settingsStore = PreferencesScanSettingsStore();
  final analytics = AnalyticsController(
    store: PreferencesAnalyticsStore(),
    settingsStore: settingsStore,
    serviceFactory: () => AppConfig.analyticsConfigured
        ? PostHogAnalyticsService(
            projectToken: AppConfig.posthogProjectToken,
            host: AppConfig.posthogHost,
          )
        : const NoopAnalyticsService(),
    isConfigured: AppConfig.analyticsConfigured,
  );
  runApp(MainApp(analytics: analytics, settingsStore: settingsStore));
}
