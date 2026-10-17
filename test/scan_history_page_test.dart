import 'dart:async';
import 'dart:io';

import 'package:continuous_qr_scanner/analytics/analytics_scope.dart';
import 'package:continuous_qr_scanner/analytics/analytics_service.dart';
import 'package:continuous_qr_scanner/scan_history_page.dart';
import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'analytics/fakes.dart';
import 'sentry_recorder.dart';

class _FakeHistory extends ScanHistoryRepository {
  _FakeHistory()
    : records = List.generate(
        35,
        (index) => ScanRecord(
          id: 35 - index,
          scannedAt: DateTime.utc(2026, 9, 29, 12, 0, 35 - index),
          content: 'scan ${34 - index}',
          isUrl: false,
          isComplete: true,
          wasLoaded: true,
          errors: const [],
        ),
      ),
      super(databaseFactory: databaseFactoryFfi);

  final List<ScanRecord> records;
  bool failErase = false;
  int eraseCalls = 0;
  Completer<void>? eraseBarrier;
  Completer<ScanHistoryPage>? pageBarrier;

  @override
  Future<void> eraseAll() async {
    eraseCalls++;
    await eraseBarrier?.future;
    if (failErase) throw StateError('Unavailable history storage');
    records.clear();
  }

  @override
  Future<ScanHistoryPage> page({
    String search = '',
    ScanRecord? after,
    int pageSize = 30,
  }) async {
    if (pageBarrier != null) return pageBarrier!.future;
    final matches = records
        .where(
          (record) =>
              record.content.toLowerCase().contains(search.toLowerCase()),
        )
        .toList();
    final start = after == null
        ? 0
        : matches.indexWhere((record) => record.id == after.id) + 1;
    final end = (start + pageSize).clamp(0, matches.length);
    return ScanHistoryPage(matches.sublist(start, end), end < matches.length);
  }
}

Future<void> _openEraseDialog(WidgetTester tester) async {
  await tester.tap(find.byTooltip('History actions'));
  await tester.pumpAndSettle();
  expect(find.text('Export'), findsOneWidget);
  await tester.tap(find.text('Erase history'));
  await tester.pumpAndSettle();
  expect(find.text('Erase entire history?'), findsOneWidget);
  expect(find.textContaining('make a backup first'), findsOneWidget);
  expect(find.text('Cancel'), findsOneWidget);
  expect(find.text('Make Backup'), findsOneWidget);
  expect(find.text('Erase'), findsOneWidget);
}

void main() {
  const shareChannel = MethodChannel('dev.fluttercommunity.plus/share');
  const pathChannel = MethodChannel('plugins.flutter.io/path_provider');
  late SentryRecorder sentry;

  setUp(() async {
    sentry = SentryRecorder();
    await sentry.start();
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(shareChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathChannel, null);
    await sentry.close();
  });

  testWidgets('loads older scans on scroll and filters by content', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ScanHistoryPageScreen(repository: _FakeHistory())),
    );
    await tester.pumpAndSettle();
    expect(find.text('scan 34'), findsOneWidget);
    expect(find.byTooltip('History actions'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('scan 0'),
      find.byType(ListView),
      const Offset(0, -500),
    );
    expect(find.text('scan 0'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'CAN 12');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('scan 12'), findsOneWidget);
    expect(find.text('scan 11'), findsNothing);
  });

  testWidgets('cancel records erase initiation without an erase outcome', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final history = _FakeHistory();
    final service = RecordingAnalyticsService();
    final analytics = createAnalytics(
      MemoryAnalyticsStore()..enabled = true,
      service,
    );
    await analytics.initialize();
    addTearDown(analytics.dispose);
    await tester.pumpWidget(
      AnalyticsScope(
        controller: analytics,
        child: MaterialApp(home: ScanHistoryPageScreen(repository: history)),
      ),
    );
    await tester.pumpAndSettle();
    await _openEraseDialog(tester);
    expect(service.events.last.$1, AnalyticsEvent.historyEraseInitiated);
    expect(history.eraseCalls, 0);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(history.records, hasLength(35));
    expect(history.eraseCalls, 0);
    expect(find.text('scan 34'), findsOneWidget);
    expect(
      service.events.where(
        (event) => event.$1 == AnalyticsEvent.historyEraseFinished,
      ),
      isEmpty,
    );
    expect(
      service.events.where(
        (event) => event.$1 == AnalyticsEvent.historyEraseInitiated,
      ),
      hasLength(1),
    );
    await _openEraseDialog(tester);
    expect(
      service.events.where(
        (event) => event.$1 == AnalyticsEvent.historyEraseInitiated,
      ),
      hasLength(2),
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('erase clears all history even with an active search', (
    tester,
  ) async {
    final history = _FakeHistory();
    final service = RecordingAnalyticsService();
    final analytics = createAnalytics(
      MemoryAnalyticsStore()..enabled = true,
      service,
    );
    await analytics.initialize();
    addTearDown(analytics.dispose);
    await tester.pumpWidget(
      AnalyticsScope(
        controller: analytics,
        child: MaterialApp(home: ScanHistoryPageScreen(repository: history)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'CAN 12');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('scan 12'), findsOneWidget);
    await _openEraseDialog(tester);
    await tester.tap(find.text('Erase'));
    await tester.pumpAndSettle();

    expect(history.records, isEmpty);
    expect(history.eraseCalls, 1);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('No scans yet'), findsOneWidget);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
    final event = service.events.singleWhere(
      (event) => event.$1 == AnalyticsEvent.historyEraseFinished,
    );
    expect(event.$2['outcome'], 'success');
    expect(
      service.events
          .where(
            (event) => {
              AnalyticsEvent.historyEraseInitiated,
              AnalyticsEvent.historyEraseFinished,
            }.contains(event.$1),
          )
          .map((event) => event.$1),
      [
        AnalyticsEvent.historyEraseInitiated,
        AnalyticsEvent.historyEraseFinished,
      ],
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'erase failure preserves history, reports error, and allows retry',
    (tester) async {
      final history = _FakeHistory()..failErase = true;
      final service = RecordingAnalyticsService();
      final analytics = createAnalytics(
        MemoryAnalyticsStore()..enabled = true,
        service,
      );
      await analytics.initialize();
      addTearDown(analytics.dispose);
      await tester.pumpWidget(
        AnalyticsScope(
          controller: analytics,
          child: MaterialApp(home: ScanHistoryPageScreen(repository: history)),
        ),
      );
      await tester.pumpAndSettle();
      await _openEraseDialog(tester);
      await tester.tap(find.text('Erase'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not erase scan history. Please try again.'),
        findsOneWidget,
      );
      expect(history.records, hasLength(35));
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.runAsync(() => sentry.waitForEvents(1));
      expect(sentry.events.single.tags?['operation'], 'erase_scan_history');
      expect(service.events.last.$1, AnalyticsEvent.historyEraseFinished);
      expect(service.events.last.$2['outcome'], 'error');

      history.failErase = false;
      await tester.tap(find.text('Erase'));
      await tester.pumpAndSettle();
      expect(find.text('No scans yet'), findsOneWidget);
      expect(history.eraseCalls, 2);
      expect(service.events.last.$2['outcome'], 'success');
      expect(
        service.events.where(
          (event) => event.$1 == AnalyticsEvent.historyEraseInitiated,
        ),
        hasLength(1),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'erase disables duplicate actions and blocks back until finished',
    (tester) async {
      final barrier = Completer<void>();
      final history = _FakeHistory()..eraseBarrier = barrier;
      await tester.pumpWidget(
        MaterialApp(home: ScanHistoryPageScreen(repository: history)),
      );
      await tester.pumpAndSettle();
      await _openEraseDialog(tester);
      await tester.tap(find.text('Erase'));
      await tester.pump();
      for (final label in ['Cancel', 'Make Backup', 'Erase']) {
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, label))
              .onPressed,
          isNull,
        );
      }
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(history.eraseCalls, 1);
      barrier.complete();
      await tester.pumpAndSettle();
      expect(find.text('No scans yet'), findsOneWidget);
    },
  );

  testWidgets('a pending history page cannot restore erased records', (
    tester,
  ) async {
    final barrier = Completer<ScanHistoryPage>();
    final history = _FakeHistory()..pageBarrier = barrier;
    final stalePage = ScanHistoryPage(List.of(history.records), false);
    await tester.pumpWidget(
      MaterialApp(home: ScanHistoryPageScreen(repository: history)),
    );
    await tester.pump();
    // The initial page remains pending while the menu and dialog animate.
    await tester.tap(find.byTooltip('History actions'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Erase history'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Erase'));
    await tester.pumpAndSettle();
    barrier.complete(stalePage);
    await tester.pumpAndSettle();
    expect(find.text('No scans yet'), findsOneWidget);
    expect(find.text('scan 34'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final result in [
    'saved',
    '',
    'dev.fluttercommunity.plus/share/unavailable',
  ]) {
    testWidgets(
      'backup keeps history and confirmation after share result "$result"',
      (tester) async {
        final directory = Directory.systemTemp.createTempSync(
          'history_backup_test_',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        late Completer<MethodCall> shared;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
              pathChannel,
              (call) async => directory.path,
            );
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, (call) async {
              shared.complete(call);
              return result;
            });
        final history = _FakeHistory();
        final service = RecordingAnalyticsService();
        final analytics = createAnalytics(
          MemoryAnalyticsStore()..enabled = true,
          service,
        );
        await analytics.initialize();
        addTearDown(analytics.dispose);
        await tester.pumpWidget(
          AnalyticsScope(
            controller: analytics,
            child: MaterialApp(
              home: ScanHistoryPageScreen(repository: history),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'CAN 12');
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
        await _openEraseDialog(tester);
        await tester.runAsync(() async {
          shared = Completer<MethodCall>();
          await tester.tap(find.text('Make Backup'));
          final call = await shared.future.timeout(const Duration(seconds: 3));
          expect(call.method, 'share');
          final arguments = call.arguments as Map;
          final file = File((arguments['paths'] as List).single as String);
          final csv = await file.readAsString();
          expect(csv, contains('scan 34'));
          expect(csv, contains('scan 0'));
          expect(csv.split('\r\n'), hasLength(37));
          expect(arguments['originWidth'], greaterThan(0));
          expect(arguments['originHeight'], greaterThan(0));
        });
        await tester.pumpAndSettle();

        expect(history.records, hasLength(35));
        expect(history.eraseCalls, 0);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Erase'))
              .onPressed,
          isNotNull,
        );
        expect(service.events.last.$1, AnalyticsEvent.historyExportFinished);
        expect(
          service.events.where(
            (event) => event.$1 == AnalyticsEvent.historyEraseInitiated,
          ),
          hasLength(1),
        );
        expect(
          service.events.last.$2['outcome'],
          result == 'saved'
              ? 'success'
              : result.isEmpty
              ? 'dismissed'
              : 'unavailable',
        );
        expect(
          service.events.where(
            (event) => event.$1 == AnalyticsEvent.historyEraseFinished,
          ),
          isEmpty,
        );
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(find.text('scan 12'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  for (final failure in ['storage', 'share']) {
    testWidgets(
      'backup $failure error is visible in the dialog and history is preserved',
      (tester) async {
        final directory = Directory.systemTemp.createTempSync(
          'history_backup_error_test_',
        );
        addTearDown(() => directory.deleteSync(recursive: true));
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(pathChannel, (call) async {
              if (failure == 'storage') {
                throw PlatformException(code: 'storage_unavailable');
              }
              return directory.path;
            });
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(shareChannel, (call) async {
              throw PlatformException(code: 'share_unavailable');
            });
        final history = _FakeHistory();
        final service = RecordingAnalyticsService();
        final analytics = createAnalytics(
          MemoryAnalyticsStore()..enabled = true,
          service,
        );
        await analytics.initialize();
        addTearDown(analytics.dispose);
        await tester.pumpWidget(
          AnalyticsScope(
            controller: analytics,
            child: MaterialApp(
              home: ScanHistoryPageScreen(repository: history),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await _openEraseDialog(tester);
        await tester.runAsync(() async {
          await tester.tap(find.text('Make Backup'));
          await sentry.waitForEvents(1);
        });
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Could not export scan history. Please try again before erasing.',
          ),
          findsOneWidget,
        );
        expect(history.records, hasLength(35));
        expect(history.eraseCalls, 0);
        expect(sentry.events.single.tags?['operation'], 'export_scan_history');
        expect(service.events.last.$1, AnalyticsEvent.historyExportFinished);
        expect(service.events.last.$2['outcome'], 'error');
        expect(
          tester
              .widget<TextButton>(
                find.widgetWithText(TextButton, 'Make Backup'),
              )
              .onPressed,
          isNotNull,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
