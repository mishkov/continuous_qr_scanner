import 'dart:async';

import 'package:sentry_flutter/sentry_flutter.dart';

class SentryRecorder {
  final events = <SentryEvent>[];
  Completer<void>? _changed;

  Future<void> start() => Sentry.init((options) {
    options.dsn = 'https://public@example.com/1';
    options.debug = false;
    options.enableDeduplication = false;
    for (final integration in options.integrations) {
      options.removeIntegration(integration);
    }
    options.beforeSend = (event, hint) {
      events.add(event);
      _changed?.complete();
      _changed = null;
      // Tests inspect SDK events locally; nothing is uploaded.
      return null;
    };
  });

  Future<void> waitForEvents(int count) async {
    while (events.length < count) {
      await (_changed ??= Completer<void>()).future.timeout(
        const Duration(seconds: 3),
      );
    }
  }

  Future<void> close() => Sentry.close();
}
