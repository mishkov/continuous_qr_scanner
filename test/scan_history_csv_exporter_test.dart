import 'dart:io';

import 'package:continuous_qr_scanner/scan_history_csv_exporter.dart';
import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(sqfliteFfiInit);

  test('exports every page in newest-first order with valid CSV quoting', () async {
    final directory = await Directory.systemTemp.createTemp('history_csv_');
    final history = ScanHistoryRepository(
      databaseFactory: databaseFactoryFfi,
      databasePath: '${directory.path}/history.db',
    );
    try {
      final at = DateTime.utc(2026, 9, 29, 12);
      await history.addScan(content: 'plain', isUrl: false, scannedAt: at);
      final urlId = await history.addScan(
        content: 'https://example.com/?q=a,b',
        isUrl: true,
        scannedAt: at.add(const Duration(seconds: 1)),
      );
      await history.updateOutcome(
        urlId,
        isComplete: true,
        wasLoaded: false,
        errors: ['HTTP 404', 'Bad "quote", trouble'],
      );
      await history.addScan(
        content: 'Line 1,\n"Part 2" 😀',
        isUrl: false,
        scannedAt: at.add(const Duration(seconds: 2)),
      );

      final file = await ScanHistoryCsvExporter(
        history,
        pageSize: 2,
      ).exportToDirectory(directory);
      expect(file.path, endsWith('scan_history.csv'));
      expect((await file.readAsBytes()).take(3), [0xEF, 0xBB, 0xBF]);
      expect(
        await file.readAsString(),
        'scanned_at,content,is_url,is_complete,was_loaded,errors\r\n'
        '2026-09-29T12:00:02.000Z,"Line 1,\n""Part 2"" 😀",false,true,true,\r\n'
        '2026-09-29T12:00:01.000Z,"https://example.com/?q=a,b",true,true,false,'
        '"HTTP 404, Bad ""quote"", trouble"\r\n'
        '2026-09-29T12:00:00.000Z,plain,false,true,true,\r\n',
      );
    } finally {
      await history.close();
      await directory.delete(recursive: true);
    }
  });
}
