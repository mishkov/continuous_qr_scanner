import 'package:continuous_qr_scanner/privacy_onboarding.dart';
import 'package:continuous_qr_scanner/privacy_consent_page.dart';
import 'package:continuous_qr_scanner/privacy_onboarding_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'analytics/fakes.dart';
import 'sentry_recorder.dart';

class MemoryPrivacyStore implements PrivacyOnboardingStore {
  bool accepted = false;
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<bool> readAccepted() async {
    if (failReads) throw StateError('Unavailable storage');
    return accepted;
  }

  @override
  Future<void> writeAccepted() async {
    if (failWrites) throw StateError('Unavailable storage');
    accepted = true;
  }
}

const policyCheckbox = Key('privacy_policy_checkbox');
const analyticsCheckbox = Key('analytics_checkbox');

class RecordingNavigatorObserver extends NavigatorObserver {
  Route<dynamic>? scannerRoute;
  Route<dynamic>? replacedRoute;

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    scannerRoute = newRoute;
    replacedRoute = oldRoute;
  }
}

void main() {
  late MemoryPrivacyStore privacyStore;
  late MemoryAnalyticsStore analyticsStore;
  late RecordingAnalyticsService service;
  late int scannerBuilds;
  late SentryRecorder sentry;
  late RecordingNavigatorObserver observer;

  setUp(() async {
    sentry = SentryRecorder();
    await sentry.start();
    privacyStore = MemoryPrivacyStore();
    analyticsStore = MemoryAnalyticsStore();
    service = RecordingAnalyticsService();
    scannerBuilds = 0;
    observer = RecordingNavigatorObserver();
  });
  tearDown(() => sentry.close());

  Widget buildApp({double textScale = 1, bool disableAnimations = false}) =>
      MaterialApp(
        key: UniqueKey(),
        navigatorObservers: [observer],
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: disableAnimations,
          ),
          child: child!,
        ),
        home: PrivacyOnboarding(
          analytics: createAnalytics(analyticsStore, service),
          store: privacyStore,
          scannerBuilder: (_) {
            scannerBuilds++;
            return const Scaffold(body: Text('Scanner'));
          },
        ),
      );

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('first launch waits for required policy acceptance', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('Your privacy matters'), findsOneWidget);
    expect(find.text('Read our Privacy Policy'), findsOneWidget);
    expect(
      tester.widget<CheckboxListTile>(find.byKey(policyCheckbox)).value,
      isFalse,
    );
    expect(
      tester.widget<CheckboxListTile>(find.byKey(analyticsCheckbox)).value,
      isTrue,
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(scannerBuilds, 0);
    expect(service.starts, 0);
    expect(service.systemStateLoads, 0);
    expect(analyticsStore.identifier, isNull);

    await tapVisible(tester, find.byKey(policyCheckbox));
    // Selecting either checkbox alone does not start collection or the camera.
    expect(scannerBuilds, 0);
    expect(service.starts, 0);
    await tapVisible(tester, find.text('Continue'));
    expect(find.text('Scanner'), findsOneWidget);
    expect(privacyStore.accepted, isTrue);
    expect(analyticsStore.enabled, isTrue);
    expect(service.starts, 1);
    expect(service.events, hasLength(1));
  });

  testWidgets('analytics is optional and the saved opt-out survives relaunch', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(analyticsCheckbox));
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tapVisible(tester, find.byKey(policyCheckbox));
    await tapVisible(tester, find.text('Continue'));
    expect(find.text('Scanner'), findsOneWidget);
    expect(privacyStore.accepted, isTrue);
    expect(analyticsStore.enabled, isFalse);
    expect(service.starts, 0);
    expect(analyticsStore.identifier, isNull);

    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('Your privacy matters'), findsNothing);
    expect(find.text('Scanner'), findsOneWidget);
    expect(service.starts, 0);
  });

  testWidgets('Continue replaces consent with an animated scanner route', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyConsentPage), findsOneWidget);
    await tapVisible(tester, find.byKey(policyCheckbox));
    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final route = observer.scannerRoute! as PageRoute<void>;
    expect(route, isA<MaterialPageRoute<void>>());
    expect(route.settings.name, '/scanner');
    expect(observer.replacedRoute, isNotNull);
    expect(route.animation!.value, allOf(greaterThan(0), lessThan(1)));
    expect(find.text('Scanner'), findsOneWidget);
    expect(find.byType(PrivacyConsentPage), findsOneWidget);
    expect(privacyStore.accepted, isTrue);

    await tester.pumpAndSettle();
    expect(route.animation!.isCompleted, isTrue);
    expect(find.byType(PrivacyConsentPage), findsNothing);
    expect(
      Navigator.of(tester.element(find.text('Scanner'))).canPop(),
      isFalse,
    );
  });

  testWidgets('consent can be completed with reduced motion enabled', (
    tester,
  ) async {
    await tester.pumpWidget(buildApp(disableAnimations: true));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.byKey(policyCheckbox));
    await tapVisible(tester, find.text('Continue'));

    expect(find.text('Scanner'), findsOneWidget);
    expect(find.byType(PrivacyConsentPage), findsNothing);
  });

  testWidgets('returning users skip onboarding and resume saved analytics', (
    tester,
  ) async {
    privacyStore.accepted = true;
    analyticsStore.enabled = true;
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('Your privacy matters'), findsNothing);
    expect(find.text('Scanner'), findsOneWidget);
    expect(service.starts, 1);
    expect(observer.scannerRoute?.settings.name, '/scanner');
  });

  testWidgets('policy acceptance alone does not enable analytics', (
    tester,
  ) async {
    privacyStore.accepted = true;
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(find.text('Scanner'), findsOneWidget);
    expect(service.starts, 0);
    expect(service.systemStateLoads, 0);
    expect(service.events, isEmpty);
    expect(analyticsStore.identifier, isNull);
  });

  for (final failedStore in ['privacy', 'analytics']) {
    testWidgets(
      '$failedStore write failure keeps onboarding and collection off',
      (tester) async {
        privacyStore.failWrites = failedStore == 'privacy';
        analyticsStore.failWrites = failedStore == 'analytics';
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();
        await tapVisible(tester, find.byKey(policyCheckbox));
        await tapVisible(tester, find.text('Continue'));
        expect(
          find.text('Could not save your choices. Please try again.'),
          findsOneWidget,
        );
        expect(privacyStore.accepted, isFalse);
        expect(scannerBuilds, 0);
        expect(service.starts, 0);

        await tester.runAsync(() => sentry.waitForEvents(1));
        expect(sentry.events, hasLength(1));
        expect(
          sentry.events.single.tags?['operation'],
          failedStore == 'privacy'
              ? 'save_privacy_acceptance'
              : 'set_analytics_enabled',
        );
        expect(
          sentry.events.single.exceptions?.single.value,
          contains('Unavailable storage'),
        );

        privacyStore.failWrites = false;
        analyticsStore.failWrites = false;
        await tapVisible(tester, find.text('Continue'));
        expect(find.text('Scanner'), findsOneWidget);
        expect(service.starts, 1);
      },
    );
  }

  testWidgets('unreadable privacy preferences offer retry without collection', (
    tester,
  ) async {
    privacyStore.failReads = true;
    await tester.pumpWidget(buildApp());
    await tester.pumpAndSettle();
    expect(
      find.text('Could not load your privacy preferences.'),
      findsOneWidget,
    );
    expect(scannerBuilds, 0);
    expect(service.starts, 0);
    await tester.runAsync(() => sentry.waitForEvents(1));
    expect(sentry.events.single.tags?['operation'], 'load_privacy_preferences');
    privacyStore.failReads = false;
    await tapVisible(tester, find.text('Try again'));
    expect(find.text('Your privacy matters'), findsOneWidget);
  });

  for (final size in [const Size(320, 480), const Size(568, 320)]) {
    testWidgets('small screen $size supports large text and scrolling', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(buildApp(textScale: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tapVisible(tester, find.byKey(policyCheckbox));
      await tapVisible(tester, find.text('Continue'));
      expect(find.text('Scanner'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
