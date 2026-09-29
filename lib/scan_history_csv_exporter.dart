import 'dart:convert';
import 'dart:io';

import 'package:continuous_qr_scanner/scan_history_repository.dart';
import 'package:path/path.dart' as path;

class ScanHistoryCsvExporter {
  const ScanHistoryCsvExporter(this.repository, {this.pageSize = 100});

  final ScanHistoryRepository repository;
  final int pageSize;

  Future<File> exportToDirectory(Directory directory) async {
    final file = File(path.join(directory.path, 'scan_history.csv'));
    final sink = file.openWrite(encoding: utf8);

    try {
      // The BOM helps spreadsheet apps recognize UTF-8 QR content.
      sink.write('\uFEFF');
      sink.write('scanned_at,content,is_url,is_complete,was_loaded,errors\r\n');

      ScanRecord? after;
      while (true) {
        final page = await repository.page(after: after, pageSize: pageSize);
        for (final record in page.records) {
          sink.write(
            _row([
              record.scannedAt.toUtc().toIso8601String(),
              record.content,
              record.isUrl.toString(),
              record.isComplete.toString(),
              record.wasLoaded.toString(),
              record.errors.join(', '),
            ]),
          );
          sink.write('\r\n');
        }
        await sink.flush();
        if (!page.hasMore) break;
        after = page.records.last;
      }

      await sink.close();
      return file;
    } catch (_) {
      try {
        await sink.close();
      } catch (_) {}
      try {
        await file.delete();
      } catch (_) {}
      rethrow;
    }
  }

  String _row(List<String> values) => values.map(_field).join(',');

  String _field(String value) {
    if (!value.contains(RegExp('[,"\r\n]'))) return value;
    return '"${value.replaceAll('"', '""')}"';
  }
}
