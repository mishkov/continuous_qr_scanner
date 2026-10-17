import 'package:flutter/foundation.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

Future<void> reportHandledError(
  Object error,
  StackTrace stackTrace,
  String operation,
) async {
  try {
    await Sentry.captureException(
      error,
      stackTrace: stackTrace,
      withScope: (scope) => scope.setTag('operation', operation),
    );
  } catch (_) {
    // Reporting must not interrupt error recovery or create another error loop.
    debugPrint('Could not report handled error: $operation');
  }
}
