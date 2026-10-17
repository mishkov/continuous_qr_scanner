import 'dart:io';

import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  late Directory directory;
  late ScanHistoryRepository history;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('scan_history_test_');
    history = ScanHistoryRepository(
      databaseFactory: databaseFactoryFfi,
      databasePath: '${directory.path}/history.db',
    );
  });

  tearDown(() async {
    await history.close();
    await directory.delete(recursive: true);
  });

  test(
    'stores text success and URL outcome across repository reopen',
    () async {
      final at = DateTime.utc(2026, 9, 29, 12);
      await history.addScan(content: 'hello', isUrl: false, scannedAt: at);
      final urlId = await history.addScan(
        content: 'https://example.com',
        isUrl: true,
        scannedAt: at.add(const Duration(seconds: 1)),
      );

      var records = (await history.page()).records;
      expect(records.map((record) => record.content), [
        'https://example.com',
        'hello',
      ]);
      expect(records.first.isComplete, false);
      expect(records.first.wasLoaded, false);
      expect(records.last.wasLoaded, true);

      final updatedRecord = history.updatedRecords.first;
      await history.updateOutcome(
        urlId,
        isComplete: true,
        wasLoaded: false,
        errors: ['HTTP 404', 'Resource failed'],
      );
      expect((await updatedRecord).errors, ['HTTP 404', 'Resource failed']);
      await history.close();
      history = ScanHistoryRepository(
        databaseFactory: databaseFactoryFfi,
        databasePath: '${directory.path}/history.db',
      );

      records = (await history.page()).records;
      expect(records.first.isComplete, true);
      expect(records.first.wasLoaded, false);
      expect(records.first.errors, ['HTTP 404', 'Resource failed']);
    },
  );

  test('pages newest first and searches a literal substring', () async {
    final at = DateTime.utc(2026, 9, 29, 12);
    for (final content in ['first', 'a_b', '100%', 'last']) {
      await history.addScan(content: content, isUrl: false, scannedAt: at);
    }

    final firstPage = await history.page(pageSize: 2);
    expect(firstPage.records.map((record) => record.content), ['last', '100%']);
    expect(firstPage.hasMore, true);
    final secondPage = await history.page(
      pageSize: 2,
      after: firstPage.records.last,
    );
    expect(secondPage.records.map((record) => record.content), [
      'a_b',
      'first',
    ]);
    expect(secondPage.hasMore, false);

    expect((await history.page(search: '%')).records.single.content, '100%');
    expect((await history.page(search: 'A_B')).records.single.content, 'a_b');
  });

  test('marks an unfinished URL preview as failed after reopening', () async {
    await history.addScan(content: 'https://example.com', isUrl: true);
    await history.close();
    history = ScanHistoryRepository(
      databaseFactory: databaseFactoryFfi,
      databasePath: '${directory.path}/history.db',
    );

    final record = (await history.page()).records.single;
    expect(record.isComplete, true);
    expect(record.wasLoaded, false);
    expect(record.errors, ['Preview did not finish']);
  });

  test('erases every page and keeps history empty after reopening', () async {
    for (var index = 0; index < 35; index++) {
      await history.addScan(content: 'scan $index', isUrl: false);
    }
    final pendingId = await history.addScan(
      content: 'https://example.com/pending',
      isUrl: true,
    );
    expect((await history.page()).hasMore, isTrue);

    await history.eraseAll();
    expect((await history.page()).records, isEmpty);
    expect((await history.page()).hasMore, isFalse);
    await history.close();
    history = ScanHistoryRepository(
      databaseFactory: databaseFactoryFfi,
      databasePath: '${directory.path}/history.db',
    );
    expect((await history.page()).records, isEmpty);

    // A late preview outcome must not recreate erased scans or alter new scans.
    final newId = await history.addScan(content: 'new scan', isUrl: false);
    expect(newId, greaterThan(pendingId));
    await history.updateOutcome(
      pendingId,
      isComplete: true,
      wasLoaded: false,
      errors: ['late error'],
    );
    final record = (await history.page()).records.single;
    expect(record.content, 'new scan');
    expect(record.wasLoaded, isTrue);
    expect(record.errors, isEmpty);

    await history.eraseAll();
    await history.eraseAll();
    expect((await history.page()).records, isEmpty);
  });
}
