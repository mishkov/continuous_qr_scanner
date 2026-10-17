import 'package:continuous_qr_scanner/analytics/analytics_privacy_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fakes.dart';
import '../sentry_recorder.dart';

void main() {
  late SentryRecorder sentry;
  setUp(() async {
    sentry = SentryRecorder();
    await sentry.start();
  });
  tearDown(() => sentry.close());

  testWidgets('enabled analytics can be disabled from privacy settings', (
    tester,
  ) async {
    final store = MemoryAnalyticsStore()..enabled = true;
    final service = RecordingAnalyticsService();
    final analytics = createAnalytics(store, service);
    await analytics.initialize();
    await tester.pumpWidget(
      MaterialApp(home: AnalyticsPrivacyPage(analytics: analytics)),
    );
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.textContaining('When enabled'), findsOneWidget);
    expect(service.starts, 1);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(store.enabled, isFalse);
    expect(service.stops, 1);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Privacy policy'), findsOneWidget);
  });

  testWidgets(
    'privacy setting revokes collection and a failed write remains off',
    (tester) async {
      final store = MemoryAnalyticsStore()..enabled = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(store, service);
      await analytics.initialize();
      await tester.pumpWidget(
        MaterialApp(home: AnalyticsPrivacyPage(analytics: analytics)),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(store.enabled, isFalse);
      expect(service.stops, 1);
      store.failWrites = true;
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(analytics.enabled, isFalse);
      await tester.runAsync(() => sentry.waitForEvents(1));
      expect(sentry.events.single.tags?['operation'], 'set_analytics_enabled');
      expect(
        find.text(
          'Could not save your analytics preference. Please try again.',
        ),
        findsOneWidget,
      );
    },
  );

  for (final throwsException in [false, true]) {
    testWidgets(
      'privacy URL launch failure (throws: $throwsException) is reported',
      (tester) async {
        const channel = MethodChannel('plugins.flutter.io/url_launcher');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (throwsException) {
                throw PlatformException(
                  code: 'launch_failed',
                  message: 'No browser available',
                );
              }
              return false;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null);
        });
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => openPrivacyPolicy(context),
                  child: const Text('Open policy'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open policy'));
        await tester.pumpAndSettle();
        expect(find.text('Could not open the privacy policy'), findsOneWidget);
        await tester.runAsync(() => sentry.waitForEvents(1));
        expect(sentry.events.single.tags?['operation'], 'open_privacy_policy');
        expect(
          sentry.events.single.exceptions?.single.type,
          throwsException ? 'PlatformException' : 'StateError',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
