import 'dart:convert';
import 'dart:math';

import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';

import 'task_models.dart';

/// Flutter-owned local SQLite persistence for Mila tasks and saved text lists.
///
/// The native TaskStore is kept as a temporary compatibility mirror for
/// Android alarms, legacy imports and the existing AccessibilityService. The
/// Flutter repository is the authoritative source for editor task reads/writes.
class MilaDatabase {
  MilaDatabase({
    DatabaseFactory? factory,
    String? databasePath,
  })  : _factory = factory,
        _databasePath = databasePath;

  static const int schemaVersion = 3;

  final DatabaseFactory? _factory;
  final String? _databasePath;
  Database? _database;
  Future<Database>? _opening;

  Future<Database> get database async {
    final open = _database;
    if (open != null && open.isOpen) return open;
    final pending = _opening;
    if (pending != null) return pending;
    final future = _open();
    _opening = future;
    try {
      return await future;
    } finally {
      _opening = null;
    }
  }

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final resolvedPath = _databasePath ??
        path.join(await getDatabasesPath(), 'mila_agent.db');
    final db = await factory.openDatabase(
      resolvedPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onCreate: (database, version) async {
          await _createSchema(database);
        },
        onUpgrade: (database, oldVersion, newVersion) async {
          if (oldVersion < 2) {
            await database.execute('''
              CREATE TABLE text_group_cursors_v2 (
                task_id TEXT NOT NULL,
                list_id TEXT NOT NULL,
                mode TEXT NOT NULL DEFAULT 'sequential',
                next_index INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL,
                PRIMARY KEY (task_id, list_id, mode)
              )
            ''');
            await database.execute('''
              INSERT INTO text_group_cursors_v2
                (task_id, list_id, mode, next_index, updated_at)
              SELECT task_id, list_id, 'sequential', next_index, updated_at
              FROM text_group_cursors
            ''');
            await database.execute('DROP TABLE text_group_cursors');
            await database.execute(
              'ALTER TABLE text_group_cursors_v2 RENAME TO text_group_cursors',
            );
          }
          if (oldVersion < 3) {
            await database.execute('''
              CREATE TABLE text_group_cursors_v3 (
                task_id TEXT NOT NULL,
                list_id TEXT NOT NULL,
                next_index INTEGER NOT NULL DEFAULT 0,
                updated_at INTEGER NOT NULL,
                PRIMARY KEY (task_id, list_id)
              )
            ''');
            await database.execute('''
              INSERT INTO text_group_cursors_v3
                (task_id, list_id, next_index, updated_at)
              SELECT task_id, list_id, MAX(next_index), MAX(updated_at)
              FROM text_group_cursors
              GROUP BY task_id, list_id
            ''');
            await database.execute('DROP TABLE text_group_cursors');
            await database.execute(
              'ALTER TABLE text_group_cursors_v3 RENAME TO text_group_cursors',
            );
          }
        },
        onConfigure: (database) async {
          await database.execute('PRAGMA foreign_keys = ON');
        },
      ),
    );
    _database = db;
    return db;
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE tasks (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL,
        enabled INTEGER NOT NULL DEFAULT 1,
        favorite INTEGER NOT NULL DEFAULT 0,
        sort_order INTEGER NOT NULL DEFAULT 0,
        payload TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE text_groups (
        id TEXT PRIMARY KEY NOT NULL,
        name TEXT NOT NULL UNIQUE,
        items_json TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE text_group_cursors (
        task_id TEXT NOT NULL,
        list_id TEXT NOT NULL,
        next_index INTEGER NOT NULL DEFAULT 0,
        updated_at INTEGER NOT NULL,
        PRIMARY KEY (task_id, list_id)
      )
    ''');
    await db.execute('''
      CREATE TABLE run_history (
        id TEXT PRIMARY KEY NOT NULL,
        task_id TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        status TEXT NOT NULL DEFAULT 'info',
        payload TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE snapshots (
        bucket TEXT PRIMARY KEY NOT NULL,
        payload TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE metadata (
        key TEXT PRIMARY KEY NOT NULL,
        value TEXT NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX tasks_order_idx ON tasks(sort_order, updated_at)',
    );
    await db.execute(
      'CREATE INDEX history_time_idx ON run_history(created_at DESC)',
    );
  }

  String _newId(String prefix) =>
      prefix + DateTime.now().microsecondsSinceEpoch.toString() +
      Random.secure().nextInt(1 << 20).toRadixString(16);

  Future<void> importInitialSnapshot(Map<String, dynamic> snapshot) async {
    final db = await database;
    await db.transaction((txn) async {
      final imported = await txn.query(
        'metadata',
        columns: <String>['value'],
        where: 'key = ?',
        whereArgs: <Object>['legacy_snapshot_imported_v1'],
        limit: 1,
      );
      if (imported.isNotEmpty) return;

      final legacyTasks = _mapList(snapshot['tasks']);
      for (var index = 0; index < legacyTasks.length; index++) {
        final raw = legacyTasks[index];
        final task = _normalizeTask(raw, index);
        await _upsertTask(txn, task);
      }

      final legacyGroups = _mapList(snapshot['textGroups']);
      for (final group in legacyGroups) {
        final name = (group['name'] ?? '').toString().trim();
        final rawItems = group['items'];
        if (name.isEmpty || rawItems is! List) continue;
        final items = rawItems.map((item) => item.toString()).toList();
        final id = (group['id'] ?? '').toString().trim().isEmpty
            ? _newId('list-')
            : group['id'].toString();
        await txn.insert(
          'text_groups',
          <String, Object?>{
            'id': id,
            'name': name,
            'items_json': jsonEncode(items),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      final legacyHistory = _mapList(snapshot['history']);
      for (var index = 0; index < legacyHistory.length; index++) {
        final entry = legacyHistory[index];
        final time = _number(entry['time'], DateTime.now().millisecondsSinceEpoch);
        final id = 'legacy-' + time.toString() + '-' + index.toString();
        await txn.insert(
          'run_history',
          <String, Object?>{
            'id': id,
            'task_id': (entry['task_id'] ?? '').toString(),
            'created_at': time,
            'status': (entry['status'] ?? 'info').toString(),
            'payload': jsonEncode(entry),
          },
          conflictAlgorithm: ConflictAlgorithm.ignore,
        );
      }

      for (final bucket in <String>[
        'variables',
        'folders',
        'recognitionAssets',
        'assetGroups',
        'actionGroupTemplates',
        'applicationSettings',
        'appearanceSettings',
      ]) {
        if (!snapshot.containsKey(bucket)) continue;
        await txn.insert(
          'snapshots',
          <String, Object?>{
            'bucket': bucket,
            'payload': jsonEncode(snapshot[bucket]),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }

      await txn.insert(
        'metadata',
        <String, Object?>{
          'key': 'legacy_snapshot_imported_v1',
          'value': 'true',
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> mergeImportedTasks(Iterable<Map<String, dynamic>> tasks) async {
    final db = await database;
    await db.transaction((txn) async {
      var index = 0;
      for (final raw in tasks) {
        await _upsertTask(txn, _normalizeTask(raw, index++));
      }
    });
  }

  Map<String, dynamic> _normalizeTask(Map<String, dynamic> source, int index) {
    final data = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(source)) as Map,
    );
    final id = (data['id'] ?? '').toString().trim();
    if (id.isEmpty) data['id'] = _newId('task-' + index.toString() + '-');
    if ((data['name'] ?? '').toString().trim().isEmpty) {
      data['name'] = 'Automation ' + (index + 1).toString();
    }
    if (!data.containsKey('enabled')) data['enabled'] = true;
    if (!data.containsKey('order')) {
      data['order'] = DateTime.now().millisecondsSinceEpoch + index;
    }
    // Validate and normalize all nested action sequences without discarding
    // unknown fields from legacy/imported action payloads.
    return MilaTask.fromJson(data).toJson();
  }

  Future<void> _upsertTask(DatabaseExecutor txn, Map<String, dynamic> task) async {
    final id = (task['id'] ?? '').toString().trim();
    if (id.isEmpty) throw ArgumentError('A task must have an id.');
    final now = DateTime.now().millisecondsSinceEpoch;
    await txn.insert(
      'tasks',
      <String, Object?>{
        'id': id,
        'name': (task['name'] ?? 'Automation').toString(),
        'enabled': task['enabled'] == false ? 0 : 1,
        'favorite': task['favorite'] == true ? 1 : 0,
        'sort_order': _number(task['order'], now),
        'payload': jsonEncode(task),
        'updated_at': now,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  int _number(dynamic value, int fallback) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? fallback;
  }

  List<Map<String, dynamic>> _mapList(dynamic value) {
    if (value is! List) return <Map<String, dynamic>>[];
    return value.whereType<Map>().map(
      (item) => Map<String, dynamic>.from(item),
    ).toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> tasks() async {
    final db = await database;
    final rows = await db.query(
      'tasks',
      columns: <String>['payload'],
      orderBy: 'sort_order ASC, updated_at ASC',
    );
    return rows.map((row) {
      final decoded = jsonDecode(row['payload']! as String);
      return Map<String, dynamic>.from(decoded as Map);
    }).toList(growable: false);
  }

  Future<Map<String, dynamic>?> task(String id) async {
    final db = await database;
    final rows = await db.query(
      'tasks',
      columns: <String>['payload'],
      where: 'id = ?',
      whereArgs: <Object>[id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(
      jsonDecode(rows.single['payload']! as String) as Map,
    );
  }

  Future<void> saveTask(Map<String, dynamic> source) async {
    final normalized = _normalizeTask(source, 0);
    final db = await database;
    await db.transaction((txn) => _upsertTask(txn, normalized));
  }

  Future<void> setTaskEnabled(String id, bool enabled) async {
    final current = await task(id);
    if (current == null) throw StateError('Automation not found: ' + id);
    current['enabled'] = enabled;
    await saveTask(current);
  }

  Future<void> deleteTask(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('tasks', where: 'id = ?', whereArgs: <Object>[id]);
      await txn.delete(
        'text_group_cursors',
        where: 'task_id = ?',
        whereArgs: <Object>[id],
      );
    });
  }

  Future<Map<String, dynamic>> duplicateTask(String id) async {
    final current = await task(id);
    if (current == null) throw StateError('Automation not found: ' + id);
    final duplicate = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(current)) as Map,
    );
    duplicate['id'] = _newId('task-');
    duplicate['name'] = (current['name'] ?? 'Automation').toString() + ' (copy)';
    duplicate['order'] = DateTime.now().millisecondsSinceEpoch;
    await saveTask(duplicate);
    return duplicate;
  }

  Future<List<Map<String, dynamic>>> textGroups() async {
    final db = await database;
    final rows = await db.query(
      'text_groups',
      orderBy: 'name COLLATE NOCASE ASC',
    );
    return rows.map((row) {
      final items = jsonDecode(row['items_json']! as String) as List;
      return <String, dynamic>{
        'id': row['id'],
        'name': row['name'],
        'items': items.map((item) => item.toString()).toList(growable: false),
      };
    }).toList(growable: false);
  }

  Future<Map<String, dynamic>> saveTextGroup(
    String name,
    List<String> items,
  ) async {
    final normalizedName = name.trim();
    if (normalizedName.isEmpty) throw ArgumentError('List name is required.');
    if (items.any((item) => item.contains('\u0000'))) {
      throw ArgumentError('List items cannot contain a null character.');
    }
    final db = await database;
    final existing = await db.query(
      'text_groups',
      columns: <String>['id'],
      where: 'name = ?',
      whereArgs: <Object>[normalizedName],
      limit: 1,
    );
    final id = existing.isEmpty ? _newId('list-') : existing.single['id']! as String;
    final saved = <String, dynamic>{
      'id': id,
      'name': normalizedName,
      'items': List<String>.unmodifiable(items),
    };
    await db.insert(
      'text_groups',
      <String, Object?>{
        'id': id,
        'name': normalizedName,
        'items_json': jsonEncode(items),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    return saved;
  }

  Future<void> mergeImportedTextGroups(
    Iterable<Map<String, dynamic>> groups,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      for (final group in groups) {
        final name = (group['name'] ?? '').toString().trim();
        final rawItems = group['items'];
        if (name.isEmpty || rawItems is! List) continue;
        final existing = await txn.query(
          'text_groups',
          columns: <String>['id'],
          where: 'name = ?',
          whereArgs: <Object>[name],
          limit: 1,
        );
        final incomingId = (group['id'] ?? '').toString().trim();
        final id = existing.isNotEmpty
            ? existing.single['id']! as String
            : (incomingId.isEmpty ? _newId('list-') : incomingId);
        final items = rawItems.map((item) => item.toString()).toList();
        await txn.insert(
          'text_groups',
          <String, Object?>{
            'id': id,
            'name': name,
            'items_json': jsonEncode(items),
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> deleteTextGroup(String id) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('text_groups', where: 'id = ?', whereArgs: <Object>[id]);
      await txn.delete(
        'text_group_cursors',
        where: 'list_id = ?',
        whereArgs: <Object>[id],
      );
    });
  }

  /// Random still consumes one shared Paste position; only the selected
  /// message is random. All paste steps for this task/list read this cursor.
  static int textGroupNextRandomCursor(int storedCursor, int itemCount) {
    final count = itemCount < 0 ? 0 : itemCount;
    final cursor = storedCursor < 0 ? 0 : storedCursor;
    return (cursor + 1).clamp(0, count).toInt();
  }

  /// Returns the next zero-based text position for sequential, Jump 1 or
  /// Jump 2 mode. The persisted cursor remains shared by every Paste step
  /// in the same task and saved list.
  static int textGroupSelectionIndex(
    int storedCursor,
    int itemCount,
    String jumpMode,
  ) {
    final count = itemCount < 0 ? 0 : itemCount;
    if (count == 0) return 0;
    final cursor = storedCursor.clamp(0, count).toInt();
    if (cursor >= count) return count;

    // The cursor advances once for each successful Paste, regardless of mode.
    // Jump modes align the next position to the requested parity. The final
    // item (500 in the requested list) remains reachable in both modes.
    if (jumpMode == 'jump1') {
      if (cursor == count - 1) return cursor;
      return cursor.isEven ? cursor : (cursor + 1).clamp(0, count).toInt();
    }
    if (jumpMode == 'jump2') {
      return cursor.isOdd || cursor == count - 1
          ? cursor
          : (cursor + 1).clamp(0, count).toInt();
    }
    return cursor;
  }

  static int textGroupNextIndex(
    int selectedIndex,
    int itemCount,
    String jumpMode,
  ) {
    final count = itemCount < 0 ? 0 : itemCount;
    if (count == 0) return 0;
    final selected = selectedIndex.clamp(0, count - 1).toInt();
    // Persist one consumed position. The next Jump selection aligns its
    // parity from this shared cursor instead of creating a second cursor.
    return (selected + 1).clamp(0, count).toInt();
  }

  /// One saved-list cursor is shared by every Paste step and paste mode
  /// in the same task. Jump 1 and Jump 2 change the stride, not the progress.
  Future<int> textGroupCursor(String taskId, String listId) async {
    final db = await database;
    final rows = await db.query(
      'text_group_cursors',
      columns: <String>['next_index'],
      where: 'task_id = ? AND list_id = ?',
      whereArgs: <Object>[taskId, listId],
      limit: 1,
    );
    return rows.isEmpty ? 0 : _number(rows.single['next_index'], 0);
  }

  Future<void> setTextGroupCursor(
    String taskId,
    String listId,
    int nextIndex,
  ) async {
    if (nextIndex < 0) throw ArgumentError.value(nextIndex, 'nextIndex');
    final db = await database;
    await db.insert(
      'text_group_cursors',
      <String, Object?>{
        'task_id': taskId,
        'list_id': listId,
        'next_index': nextIndex,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> resetTextGroupCursor(
    String taskId,
    String listId, {
    String? mode,
  }) async {
    final db = await database;
    await db.delete(
      'text_group_cursors',
      where: mode == null
          ? 'task_id = ? AND list_id = ?'
          : 'task_id = ? AND list_id = ? AND mode = ?',
      whereArgs: mode == null
          ? <Object>[taskId, listId]
          : <Object>[taskId, listId, mode],
    );
  }

  Future<dynamic> snapshot(String bucket, [dynamic fallback]) async {
    final db = await database;
    final rows = await db.query(
      'snapshots',
      columns: <String>['payload'],
      where: 'bucket = ?',
      whereArgs: <Object>[bucket],
      limit: 1,
    );
    if (rows.isEmpty) return fallback;
    return jsonDecode(rows.single['payload']! as String);
  }

  Future<void> saveSnapshot(String bucket, dynamic value) async {
    final db = await database;
    await db.insert(
      'snapshots',
      <String, Object?>{
        'bucket': bucket,
        'payload': jsonEncode(value),
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<String?> metadata(String key) async {
    final db = await database;
    final rows = await db.query(
      'metadata',
      columns: <String>['value'],
      where: 'key = ?',
      whereArgs: <Object>[key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.single['value'] as String;
  }

  Future<void> setMetadata(String key, String value) async {
    final db = await database;
    await db.insert(
      'metadata',
      <String, Object?>{'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearHistory() async {
    final db = await database;
    await db.delete('run_history');
  }

  Future<void> appendRunHistory(Map<String, dynamic> entry) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final createdAt = _number(entry['time'], now);
    final id = (entry['id'] ?? '').toString().trim().isEmpty
        ? 'run-' + createdAt.toString() + '-' + _newId('event-')
        : entry['id'].toString();
    final payload = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(entry)) as Map,
    );
    payload['id'] = id;
    payload['time'] = createdAt;
    await db.insert(
      'run_history',
      <String, Object?>{
        'id': id,
        'task_id': (entry['task_id'] ?? '').toString(),
        'created_at': createdAt,
        'status': (entry['status'] ?? 'info').toString(),
        'payload': jsonEncode(payload),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<Map<String, dynamic>>> history({int limit = 500}) async {
    final db = await database;
    final rows = await db.query(
      'run_history',
      columns: <String>['payload'],
      orderBy: 'created_at DESC',
      limit: limit.clamp(1, 5000),
    );
    return rows.map((row) => Map<String, dynamic>.from(
      jsonDecode(row['payload']! as String) as Map,
    )).toList(growable: false);
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) await db.close();
  }

  Future<void> clearForTest() async {
    final db = await database;
    await db.delete('tasks');
    await db.delete('text_groups');
    await db.delete('text_group_cursors');
    await db.delete('run_history');
    await db.delete('snapshots');
    await db.delete('metadata');
  }
}
