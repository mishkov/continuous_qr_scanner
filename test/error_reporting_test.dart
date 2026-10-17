import 'package:continuous_qr_scanner/error_reporting.dart';
import 'package:flutter_test/flutter_test.dart';

import 'sentry_recorder.dart';

void main() {
  test(
    'handled errors retain exception, stack trace, and operation in Sentry',
    () async {
      final sentry = SentryRecorder();
      await sentry.start();
      addTearDown(sentry.close);
      try {
        throw StateError('Preference storage unavailable');
      } catch (error, stackTrace) {
        await reportHandledError(error, stackTrace, 'save_privacy_acceptance');
      }
      final event = sentry.events.single;
      expect(event.tags?['operation'], 'save_privacy_acceptance');
      expect(
        event.exceptions?.single.value,
        contains('Preference storage unavailable'),
      );
      expect(event.exceptions?.single.stackTrace?.frames, isNotEmpty);
      expect(event.user?.id, isNull);
    },
  );
}
