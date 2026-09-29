import 'package:continuous_qr_scanner/main_app.dart';
import 'package:flutter/material.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

Future<void> main() async {
  await SentryFlutter.init((options) {
    options.dsn =
        'https://84bb0c735890bf7722e9504f16554366@o4504197551554560.ingest.us.sentry.io/4512165017616384';
    options.sampleRate = 1.0;
    options.sendDefaultPii = true;
  }, appRunner: () => runApp(const MainApp()));
}
