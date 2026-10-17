import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/analytics/posthog_analytics_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:posthog_flutter/posthog_flutter.dart';

import '../sentry_recorder.dart';

class FailingShutdownPosthog implements Posthog {
  final shutdownSteps = <String>[];

  @override
  Future<void> setup(PostHogConfig config) async {}

  @override
  Future<void> optIn() async {}

  @override
  Future<void> identify({
    required String userId,
    Map<String, Object>? userProperties,
    Map<String, Object>? userPropertiesSetOnce,
  }) async {}

  Future<void> _fail(String step) async {
    shutdownSteps.add(step);
    throw StateError('$step failed');
  }

  @override
  Future<void> optOut() => _fail('opt_out');
  @override
  Future<void> reset() => _fail('reset');
  @override
  Future<void> close() => _fail('close');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('posthog_flutter');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test(
    'manual setup disables automatic capture and identifies with bounded state',
    () async {
      final service = PostHogAnalyticsService(
        projectToken: 'phc_test',
        host: 'https://eu.i.posthog.com',
      );
      final systemState = await service.loadSystemState();
      expect(calls, isEmpty);
      final state = {...systemState, 'scan_signal': 'sound'};
      await service.initialize('installation-id', state);
      final setup =
          calls.firstWhere((call) => call.method == 'setup').arguments as Map;
      expect(setup['optOut'], isTrue);
      expect(setup['captureApplicationLifecycleEvents'], isFalse);
      expect(setup['preloadFeatureFlags'], isFalse);
      expect(setup['sessionReplay'], isFalse);
      expect(setup['surveys'], isFalse);
      expect(setup['rageClickConfig']['enabled'], isFalse);
      await service.capture(AnalyticsEvent.scanAccepted, {
        'content_category': 'wifi',
      });
      await service.updateState({'scan_signal': 'vibration'});
      final identify =
          calls.firstWhere((call) => call.method == 'identify').arguments
              as Map;
      expect(identify['userId'], 'installation-id');
      expect(identify['userProperties'], state);
      final beforeLogs = calls.length;
      await Posthog().captureLog(body: 'sensitive text that must be dropped');
      expect(calls.length, beforeLogs);
      await service.stop();
      expect(
        calls.map((call) => call.method).toList().sublist(calls.length - 3),
        ['disable', 'reset', 'close'],
      );
      expect(calls.any((call) => call.method == 'flush'), isFalse);
    },
  );

  test(
    'shutdown reports each failure and still attempts all cleanup steps',
    () async {
      final sentry = SentryRecorder();
      await sentry.start();
      addTearDown(sentry.close);
      final sdk = FailingShutdownPosthog();
      final service = PostHogAnalyticsService(
        projectToken: 'phc_test',
        host: 'https://eu.i.posthog.com',
        sdk: sdk,
      );
      await service.initialize('installation-id', {});
      await service.stop();
      expect(sdk.shutdownSteps, ['opt_out', 'reset', 'close']);
      await sentry.waitForEvents(3);
      expect(sentry.events.map((event) => event.tags?['operation']), [
        'posthog_opt_out',
        'posthog_reset',
        'posthog_close',
      ]);
    },
  );
}
