import 'dart:async';

import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/scan_signal.dart';
import 'package:flutter_test/flutter_test.dart';

import '../sentry_recorder.dart';
import 'fakes.dart';

void main() {
  late SentryRecorder sentry;
  setUp(() async {
    sentry = SentryRecorder();
    await sentry.start();
  });
  tearDown(() => sentry.close());

  test(
    'a preference can be saved before initialization without starting an SDK',
    () async {
      final store = MemoryAnalyticsStore();
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      expect(await analytics.setEnabled(true), isTrue);
      await analytics.track(AnalyticsEvent.appOpened);
      await analytics.replaceService(() => service);
      expect(store.enabled, isTrue);
      expect(service.starts, 0);
      expect(service.systemStateLoads, 0);
      expect(service.events, isEmpty);
      expect(store.identifier, isNull);
      await analytics.initialize();
      expect(service.starts, 1);
      expect(service.events.single.$1, AnalyticsEvent.appOpened);
    },
  );

  test(
    'missing preference prevents metadata loading, identification, and events',
    () async {
      final store = MemoryAnalyticsStore();
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      await analytics.track(AnalyticsEvent.scanAccepted);
      await analytics.updateSettings(scanSignal: ScanSignal.sound);
      await analytics.replaceService(() => service);
      expect(analytics.enabled, isFalse);
      expect(analytics.isCollecting, isFalse);
      expect(service.starts, 0);
      expect(service.systemStateLoads, 0);
      expect(store.identifier, isNull);
      expect(store.enabled, isNull);
      expect(service.events, isEmpty);
    },
  );

  test(
    'a failed preference read does not override a possible opt-out',
    () async {
      final store = MemoryAnalyticsStore()..failReads = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      expect(analytics.enabled, isFalse);
      expect(service.systemStateLoads, 0);
      expect(service.starts, 0);
      expect(store.identifier, isNull);
      await sentry.waitForEvents(1);
      expect(sentry.events.single.tags?['operation'], 'initialize_analytics');
    },
  );

  test('withdrawal is persisted even when provider shutdown fails', () async {
    final store = MemoryAnalyticsStore()..enabled = true;
    final service = RecordingAnalyticsService();
    final analytics = createAnalytics(store, service);
    await analytics.initialize();
    service.failStop = true;
    await analytics.setEnabled(false);
    expect(store.enabled, isFalse);
    expect(store.identifier, isNull);
    expect(analytics.isCollecting, isFalse);
    final nextService = RecordingAnalyticsService();
    await createAnalytics(store, nextService).initialize();
    expect(nextService.starts, 0);
    await sentry.waitForEvents(1);
    expect(sentry.events.single.tags?['operation'], 'stop_analytics');
  });
  test(
    'saved opt-out prevents metadata loading, identification, and collection',
    () async {
      final store = MemoryAnalyticsStore()..enabled = false;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      await analytics.track(AnalyticsEvent.scanAccepted);
      await analytics.updateSettings(scanSignal: ScanSignal.sound);
      expect(analytics.enabled, isFalse);
      expect(service.systemStateLoads, 0);
      expect(service.starts, 0);
      expect(service.events, isEmpty);
      expect(store.identifier, isNull);
    },
  );

  test(
    'refreshes custom launch state and preserves installation identity',
    () async {
      final store = MemoryAnalyticsStore()
        ..enabled = true
        ..signal = 'sound';
      final first = RecordingAnalyticsService();
      await createAnalytics(store, first).initialize();
      final identifier = first.identifier;
      expect(identifier, isNotNull);
      expect(first.states.single['scan_signal'], 'sound');
      final second = RecordingAnalyticsService()
        ..systemState = {'flutter_version': '2.0'};
      await createAnalytics(store, second).initialize();
      expect(second.identifier, identifier);
      expect(second.states.single['flutter_version'], '2.0');
      expect(first.systemStateLoads, 1);
      expect(second.systemStateLoads, 1);
      expect(second.events.single.$1, AnalyticsEvent.appOpened);
    },
  );

  for (final initiallyEnabled in [false, true]) {
    test(
      'privacy toggles do not count as app opens when initially $initiallyEnabled',
      () async {
        final store = MemoryAnalyticsStore()..enabled = initiallyEnabled;
        final service = RecordingAnalyticsService();
        final analytics = createAnalytics(store, service);
        await analytics.initialize();

        await analytics.setEnabled(true);
        await analytics.setEnabled(false);
        await analytics.setEnabled(true);
        await analytics.setEnabled(false);
        await analytics.setEnabled(true);
        await analytics.track(AnalyticsEvent.scanAccepted);

        expect(analytics.isCollecting, isTrue);
        expect(service.events.map((event) => event.$1), [
          if (initiallyEnabled) AnalyticsEvent.appOpened,
          AnalyticsEvent.scanAccepted,
        ]);

        // Returning from the background still records a real app open.
        await analytics.track(AnalyticsEvent.appOpened);
        expect(service.events.last.$1, AnalyticsEvent.appOpened);
      },
    );
  }

  test(
    'snapshots state at event time and updates the latest profile settings',
    () async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      final firstEvent = analytics.track(AnalyticsEvent.scanAccepted);
      final settings = analytics.updateSettings(
        scanSignal: ScanSignal.vibration,
        cameraFacing: 'back',
      );
      final secondEvent = analytics.track(AnalyticsEvent.scanAccepted);
      await Future.wait([firstEvent, settings, secondEvent]);
      expect(service.events[1].$2['scan_signal'], 'none');
      expect(service.events[2].$2['scan_signal'], 'vibration');
      expect(service.events[2].$2['camera_facing'], 'back');
      expect(service.states.last['scan_signal'], 'vibration');
    },
  );

  test(
    'disabling drops queued events and re-enabling uses a new identity',
    () async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      final oldIdentifier = store.identifier;
      final queued = analytics.track(AnalyticsEvent.scanAccepted);
      final withdrawn = analytics.setEnabled(false);
      await Future.wait([queued, withdrawn]);
      await analytics.track(AnalyticsEvent.scanAccepted);
      expect(service.events.map((e) => e.$1), [AnalyticsEvent.appOpened]);
      expect(service.stops, 1);
      expect(store.enabled, isFalse);
      expect(store.identifier, isNull);
      expect(analytics.state.containsKey('user_identifier'), isFalse);
      await analytics.setEnabled(true);
      expect(store.identifier, isNot(oldIdentifier));
    },
  );

  test('quickly enabling then disabling never initializes the SDK', () async {
    final store = MemoryAnalyticsStore()..enabled = false;
    final service = RecordingAnalyticsService();
    final analytics = createAnalytics(store, service);
    await analytics.initialize();
    final allow = analytics.setEnabled(true);
    final deny = analytics.setEnabled(false);
    await Future.wait([allow, deny]);
    expect(service.starts, 0);
    expect(store.enabled, isFalse);
  });

  test(
    'disabling during provider initialization cannot emit an app-open event',
    () async {
      final store = MemoryAnalyticsStore()..enabled = false;
      final service = RecordingAnalyticsService()
        ..initializationBarrier = Completer<void>();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      final allow = analytics.setEnabled(true);
      await Future<void>.delayed(Duration.zero);
      expect(service.starts, 1);
      final deny = analytics.setEnabled(false);
      service.initializationBarrier!.complete();
      await Future.wait([allow, deny]);
      expect(service.events, isEmpty);
      expect(analytics.enabled, isFalse);
    },
  );

  test(
    'missing configuration prevents the SDK from starting even when enabled',
    () async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service, configured: false);
      await analytics.initialize();
      expect(service.starts, 0);
      expect(service.systemStateLoads, 0);
      expect(analytics.isCollecting, isFalse);
    },
  );

  test('provider replacement preserves state and user choice', () async {
    final store = MemoryAnalyticsStore()..enabled = true;
    final first = RecordingAnalyticsService()
      ..systemState = {'first_provider_version': '1.0'};
    final second = RecordingAnalyticsService()
      ..systemState = {'second_provider_version': '2.0'};
    final analytics = createAnalytics(store, first);
    await analytics.initialize();
    await analytics.updateSettings(scanSignal: ScanSignal.sound);
    final replacement = analytics.replaceService(() => second);
    final event = analytics.track(AnalyticsEvent.historyOpened);
    await Future.wait([replacement, event]);
    expect(first.stops, 1);
    expect(second.identifier, first.identifier);
    expect(second.states.single['scan_signal'], 'sound');
    expect(second.systemStateLoads, 1);
    expect(analytics.state['second_provider_version'], '2.0');
    expect(analytics.state.containsKey('first_provider_version'), isFalse);
    expect(second.states.single.containsKey('first_provider_version'), isFalse);
    expect(second.events.last.$2['second_provider_version'], '2.0');
    expect(
      second.events.last.$2.containsKey('first_provider_version'),
      isFalse,
    );
    expect(second.events.last.$1, AnalyticsEvent.historyOpened);
    await analytics.setEnabled(false);
    final third = RecordingAnalyticsService();
    await analytics.replaceService(() => third);
    expect(third.starts, 0);
    expect(third.systemStateLoads, 0);
  });

  test(
    'SDK errors do not poison later events and storage errors fail closed',
    () async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      service.failCapture = true;
      await analytics.track(AnalyticsEvent.scanAccepted);
      service.failCapture = false;
      await analytics.track(AnalyticsEvent.historyOpened);
      expect(service.events.last.$1, AnalyticsEvent.historyOpened);
      await analytics.setEnabled(false);
      store.failWrites = true;
      expect(await analytics.setEnabled(true), isFalse);
      expect(analytics.enabled, isFalse);
      await sentry.waitForEvents(2);
      expect(sentry.events.map((event) => event.tags?['operation']), [
        'capture_analytics_event',
        'set_analytics_enabled',
      ]);
    },
  );

  test(
    'reports initialization and cleanup failures without hiding either',
    () async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService()
        ..failInitialize = true
        ..failStop = true;
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      expect(analytics.isCollecting, isFalse);
      await sentry.waitForEvents(2);
      expect(sentry.events.map((event) => event.tags?['operation']), [
        'stop_analytics',
        'initialize_analytics',
      ]);
      expect(
        sentry.events.last.exceptions?.single.value,
        contains('Unavailable initialization'),
      );
    },
  );

  test('reports state updates and continues delivering later events', () async {
    final store = MemoryAnalyticsStore()..enabled = true;
    final service = RecordingAnalyticsService()..failUpdateState = true;
    final analytics = createAnalytics(store, service);
    await analytics.initialize();
    await analytics.updateSettings(scanSignal: ScanSignal.sound);
    await analytics.track(AnalyticsEvent.historyOpened);
    await sentry.waitForEvents(1);
    expect(
      sentry.events.single.tags?['operation'],
      'update_analytics_settings',
    );
    expect(service.events.last.$1, AnalyticsEvent.historyOpened);
  });

  test(
    'reports shutdown and identifier removal failures independently',
    () async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      store.failIdentifierWrites = true;
      service.failStop = true;
      await analytics.setEnabled(false);
      expect(store.enabled, isFalse);
      expect(analytics.isCollecting, isFalse);
      await sentry.waitForEvents(2);
      expect(sentry.events.map((event) => event.tags?['operation']), [
        'stop_analytics',
        'set_analytics_enabled',
      ]);
    },
  );

  test(
    'drops content, URLs, search strings, raw errors, and invalid metric values',
    () {
      expect(
        safeEventProperties({
          'content': 'WIFI:S:private;P:password;;',
          'url': 'https://example.com/?secret=token',
          'search': 'private query',
          'error_message': 'https://secret.example',
          'content_category': 'wifi',
          'source': 'https://secret.example',
          'duration_ms': -1,
          'attempt_id': 'raw content',
        }),
        {'content_category': 'wifi'},
      );
    },
  );
}
