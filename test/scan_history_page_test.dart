import 'package:continuous_qr_scanner/scan_history_page.dart';
import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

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

  @override
  Future<ScanHistoryPage> page({
    String search = '',
    ScanRecord? after,
    int pageSize = 30,
  }) async {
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

void main() {
  testWidgets('loads older scans on scroll and filters by content', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: ScanHistoryPageScreen(repository: _FakeHistory())),
    );
    await tester.pumpAndSettle();
    expect(find.text('scan 34'), findsOneWidget);
    expect(find.byTooltip('Export CSV'), findsOneWidget);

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
}
