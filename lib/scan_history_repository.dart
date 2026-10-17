import 'dart:async';
import 'dart:convert';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart' as sqflite;

class ScanRecord {
  const ScanRecord({
    required this.id,
    required this.scannedAt,
    required this.content,
    required this.isUrl,
    required this.isComplete,
    required this.wasLoaded,
    required this.errors,
  });

  final int id;
  final DateTime scannedAt;
  final String content;
  final bool isUrl;
  final bool isComplete;
  final bool wasLoaded;
  final List<String> errors;
}

class ScanHistoryPage {
  const ScanHistoryPage(this.records, this.hasMore);

  final List<ScanRecord> records;
  final bool hasMore;
}

/// A local SQLite store so ordering, paging, and searching happen on device.
class ScanHistoryRepository {
  ScanHistoryRepository({
    sqflite.DatabaseFactory? databaseFactory,
    String? databasePath,
  }) : _factory = databaseFactory ?? sqflite.databaseFactory,
       _databasePath = databasePath;

  final sqflite.DatabaseFactory _factory;
  final String? _databasePath;
  final StreamController<ScanRecord> _updatedRecords =
      StreamController<ScanRecord>.broadcast();
  Future<sqflite.Database>? _databaseFuture;

  Stream<ScanRecord> get updatedRecords => _updatedRecords.stream;

  Future<sqflite.Database> get _database => _databaseFuture ??= _openDatabase();

  Future<sqflite.Database> _openDatabase() async {
    final String databasePath =
        _databasePath ??
        path.join(await _factory.getDatabasesPath(), 'scan_history.db');
    return _factory.openDatabase(
      databasePath,
      options: sqflite.OpenDatabaseOptions(
        version: 1,
        onCreate: (database, _) async {
          await database.execute('''
            CREATE TABLE scans (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              scanned_at INTEGER NOT NULL,
              content TEXT NOT NULL,
              is_url INTEGER NOT NULL,
              is_complete INTEGER NOT NULL,
              was_loaded INTEGER NOT NULL,
              errors_json TEXT NOT NULL
            )
          ''');
          await database.execute(
            'CREATE INDEX scans_newest ON scans(scanned_at DESC, id DESC)',
          );
        },
        onOpen: (database) async {
          // Pending previews left by a terminated app cannot finish later.
          await database.update('scans', {
            'is_complete': 1,
            'was_loaded': 0,
            'errors_json': jsonEncode(['Preview did not finish']),
          }, where: 'is_complete = 0');
        },
      ),
    );
  }

  Future<int> addScan({
    required String content,
    required bool isUrl,
    DateTime? scannedAt,
  }) async {
    final database = await _database;
    return database.insert('scans', {
      'scanned_at': (scannedAt ?? DateTime.now())
          .toUtc()
          .microsecondsSinceEpoch,
      'content': content,
      'is_url': isUrl ? 1 : 0,
      'is_complete': isUrl ? 0 : 1,
      'was_loaded': isUrl ? 0 : 1,
      'errors_json': '[]',
    });
  }

  Future<void> updateOutcome(
    int id, {
    required bool isComplete,
    required bool wasLoaded,
    required List<String> errors,
  }) async {
    final database = await _database;
    await database.update(
      'scans',
      {
        'is_complete': isComplete ? 1 : 0,
        'was_loaded': wasLoaded ? 1 : 0,
        'errors_json': jsonEncode(errors),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (_updatedRecords.hasListener) {
      final rows = await database.query(
        'scans',
        where: 'id = ?',
        whereArgs: [id],
      );
      if (rows.isNotEmpty) _updatedRecords.add(_recordFromRow(rows.single));
    }
  }

  Future<ScanHistoryPage> page({
    String search = '',
    ScanRecord? after,
    int pageSize = 30,
  }) async {
    if (pageSize < 1) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Must be positive');
    }

    final conditions = <String>[];
    final arguments = <Object>[];
    if (search.isNotEmpty) {
      // instr treats %, _, and other punctuation as literal text.
      conditions.add('instr(lower(content), lower(?)) > 0');
      arguments.add(search);
    }
    if (after != null) {
      conditions.add('(scanned_at < ? OR (scanned_at = ? AND id < ?))');
      final timestamp = after.scannedAt.toUtc().microsecondsSinceEpoch;
      arguments.addAll([timestamp, timestamp, after.id]);
    }

    final database = await _database;
    final rows = await database.query(
      'scans',
      where: conditions.isEmpty ? null : conditions.join(' AND '),
      whereArgs: arguments.isEmpty ? null : arguments,
      orderBy: 'scanned_at DESC, id DESC',
      limit: pageSize + 1,
    );
    return ScanHistoryPage(
      rows.take(pageSize).map(_recordFromRow).toList(),
      rows.length > pageSize,
    );
  }

  Future<void> eraseAll() async {
    final database = await _database;
    await database.delete('scans');
  }

  ScanRecord _recordFromRow(Map<String, Object?> row) {
    final errors = jsonDecode(row['errors_json']! as String) as List<dynamic>;
    return ScanRecord(
      id: row['id']! as int,
      scannedAt: DateTime.fromMicrosecondsSinceEpoch(
        row['scanned_at']! as int,
        isUtc: true,
      ).toLocal(),
      content: row['content']! as String,
      isUrl: row['is_url'] == 1,
      isComplete: row['is_complete'] == 1,
      wasLoaded: row['was_loaded'] == 1,
      errors: errors.cast<String>(),
    );
  }

  Future<void> close() async {
    final database = await _databaseFuture;
    await database?.close();
    await _updatedRecords.close();
    _databaseFuture = null;
  }
}
