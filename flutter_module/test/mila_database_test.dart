import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/mila_database.dart';
import 'package:mila_flutter_module/task_models.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late MilaDatabase database;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    database = MilaDatabase(
      factory: databaseFactoryFfiNoIsolate,
      databasePath: inMemoryDatabasePath,
    );
    await database.database;
  });

  tearDown(() async {
    await database.close();
  });

  test('task and nested action models preserve unknown imported fields', () {
    final original = <String, dynamic>{
      'id': 'task-1',
      'name': 'Example',
      'enabled': true,
      'repeat_until_stopped': false,
      'custom_import_flag': <String, dynamic>{'source': 'fixture'},
      'steps': <dynamic>[
        <String, dynamic>{
          'id': 'step-1',
          'type': 'tap',
          'label': 'Tap',
          'enabled': true,
          'target': 'Continue',
          'on_success_actions': <dynamic>[
            <String, dynamic>{
              'type': 'wait',
              'duration_ms': 250,
              'vendor_extension': 'retained',
            },
          ],
          'branches': <dynamic>[
            <String, dynamic>{
              'condition': 'matched',
              'label': 'Matched',
              'actions': <dynamic>[
                <String, dynamic>{'type': 'back'},
              ],
              'branch_extension': 12,
            },
          ],
        },
      ],
    };

    final encoded = MilaTask.fromJson(original).toJson();
    expect(encoded['id'], 'task-1');
    expect(encoded['custom_import_flag'], <String, dynamic>{'source': 'fixture'});
    final step = (encoded['steps'] as List).single as Map;
    final success = (step['on_success_actions'] as List).single as Map;
    expect(success['vendor_extension'], 'retained');
    final branch = (step['branches'] as List).single as Map;
    expect(branch['branch_extension'], 12);
    expect((branch['actions'] as List).single['type'], 'back');
  });

  test('initial legacy snapshot imports exactly once', () async {
    final first = <String, dynamic>{
      'tasks': <dynamic>[
        <String, dynamic>{
          'id': 'old-1',
          'name': 'Legacy task',
          'steps': <dynamic>[<String, dynamic>{'type': 'wait'}],
        },
      ],
      'textGroups': <dynamic>[
        <String, dynamic>{
          'id': 'list-1',
          'name': 'Names',
          'items': <String>['Ada', 'Grace'],
        },
      ],
      'history': <dynamic>[
        <String, dynamic>{
          'time': 100,
          'message': 'Completed',
          'task_id': 'old-1',
          'status': 'success',
        },
      ],
    };

    await database.importInitialSnapshot(first);
    await database.importInitialSnapshot(<String, dynamic>{
      'tasks': <dynamic>[
        <String, dynamic>{'id': 'new-2', 'name': 'Must not replace first import'},
      ],
    });

    expect((await database.tasks()).map((task) => task['id']), <String>['old-1']);
    expect((await database.textGroups()).single['items'], <String>['Ada', 'Grace']);
  });

  test('task CRUD is persisted in SQLite', () async {
    await database.saveTask(<String, dynamic>{
      'id': 'task-a',
      'name': 'First',
      'steps': <dynamic>[<String, dynamic>{'type': 'tap', 'x': 12, 'y': 18}],
    });
    await database.setTaskEnabled('task-a', false);

    final duplicate = await database.duplicateTask('task-a');
    expect(duplicate['id'], isNot('task-a'));
    expect(duplicate['name'], 'First (copy)');
    expect(duplicate['enabled'], false);

    await database.deleteTask('task-a');
    final remaining = await database.tasks();
    expect(remaining.length, 1);
    expect(remaining.single['id'], duplicate['id']);
  });

  test('Jump 1 selects only odd-numbered messages in a 500-item list', () {
    var cursor = 0;
    final selected = <int>[];
    for (var attempt = 0; attempt < 251; attempt++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 500, 'jump1');
      if (index >= 500) break;
      selected.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 500, 'jump1');
    }
    expect(selected.take(4), <int>[1, 3, 5, 7]);
    expect(selected.last, 499);
    expect(selected.length, 250);
    // Message 500 was not consumed, so sequential mode can still use it.
    expect(cursor, 499);
  });

  test('Jump 2 selects only even-numbered messages in a 500-item list', () {
    var cursor = 0;
    final selected = <int>[];
    for (var attempt = 0; attempt < 251; attempt++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 500, 'jump2');
      if (index >= 500) break;
      selected.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 500, 'jump2');
    }
    expect(selected.take(4), <int>[2, 4, 6, 8]);
    expect(selected.last, 500);
    expect(selected.length, 250);
    expect(cursor, 500);
  });

  test('Jump 1 and Jump 2 keep strict parity for a 501-item list', () {
    var cursor = 0;
    final oddMessages = <int>[];
    for (var attempt = 0; attempt < 252; attempt++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 501, 'jump1');
      if (index >= 501) break;
      oddMessages.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 501, 'jump1');
    }
    expect(oddMessages.first, 1);
    expect(oddMessages.last, 501);
    expect(oddMessages.every((message) => message.isOdd), isTrue);
    expect(oddMessages.length, 251);

    cursor = 0;
    final evenMessages = <int>[];
    for (var attempt = 0; attempt < 252; attempt++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 501, 'jump2');
      if (index >= 501) break;
      evenMessages.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 501, 'jump2');
    }
    expect(evenMessages.first, 2);
    expect(evenMessages.last, 500);
    expect(evenMessages.every((message) => message.isEven), isTrue);
    expect(evenMessages.length, 250);
    expect(evenMessages, isNot(contains(501)));
  });

  test('Jump 1 selects positions 1, 3, 5 and 7', () {
    var cursor = 0;
    final selected = <int>[];
    for (var i = 0; i < 4; i++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 10, 'jump1');
      selected.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 10, 'jump1');
    }
    expect(selected, <int>[1, 3, 5, 7]);
    expect(cursor, 7);
  });

  test('Jump 2 selects positions 2, 4, 6 and 8', () {
    var cursor = 0;
    final selected = <int>[];
    for (var i = 0; i < 4; i++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 10, 'jump2');
      selected.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 10, 'jump2');
    }
    expect(selected, <int>[2, 4, 6, 8]);
    expect(cursor, 8);
  });

  test('all Paste actions share one cursor across sequential and jump modes', () async {
    const taskId = 'task-shared';
    const listId = 'list-shared';

    final first = MilaDatabase.textGroupSelectionIndex(
      await database.textGroupCursor(taskId, listId),
      10,
      'jump1',
    );
    expect(first + 1, 1);
    await database.setTextGroupCursor(
      taskId,
      listId,
      MilaDatabase.textGroupNextIndex(first, 10, 'jump1'),
    );

    // Jump 2 continues at the next even position using the same cursor.
    final second = MilaDatabase.textGroupSelectionIndex(
      await database.textGroupCursor(taskId, listId),
      10,
      'jump2',
    );
    expect(second + 1, 2);
    await database.setTextGroupCursor(
      taskId,
      listId,
      MilaDatabase.textGroupNextIndex(second, 10, 'jump2'),
    );

    // In-order mode continues at the next unconsumed position.
    final third = MilaDatabase.textGroupSelectionIndex(
      await database.textGroupCursor(taskId, listId),
      10,
      'sequential',
    );
    expect(third + 1, 3);
    expect(await database.textGroupCursor(taskId, listId), 2);

    await database.resetTextGroupCursor(taskId, listId);
    expect(await database.textGroupCursor(taskId, listId), 0);
  });

  test('switching Jump modes aligns to the next odd or even position', () {
    final afterMessageOne = MilaDatabase.textGroupNextIndex(0, 10, 'jump1');
    expect(
      MilaDatabase.textGroupSelectionIndex(afterMessageOne, 10, 'jump2') + 1,
      2,
    );
    final afterMessageTwo = MilaDatabase.textGroupNextIndex(1, 10, 'jump2');
    expect(
      MilaDatabase.textGroupSelectionIndex(afterMessageTwo, 10, 'jump1') + 1,
      3,
    );
  });

  test('Random Paste advances the same persistent task/list cursor once', () async {
    final list = await database.saveTextGroup('Random list', <String>[
      'one', 'two', 'three', 'four',
    ]);
    final listId = list['id'] as String;
    expect(await database.textGroupCursor('task-random', listId), 0);

    final next = MilaDatabase.textGroupNextRandomCursor(
      await database.textGroupCursor('task-random', listId),
      4,
    );
    await database.setTextGroupCursor('task-random', listId, next);
    expect(await database.textGroupCursor('task-random', listId), 1);

    final jump1Next = MilaDatabase.textGroupNextIndex(
      MilaDatabase.textGroupSelectionIndex(1, 4, 'jump1'),
      4,
      'jump1',
    );
    expect(jump1Next, 3);
  });

  test('normal saved-list mode consumes sequential items and clamps at the end', () {
    var cursor = 0;
    final selected = <int>[];
    for (var i = 0; i < 5; i++) {
      final index = MilaDatabase.textGroupSelectionIndex(cursor, 3, 'sequential');
      if (index >= 3) break;
      selected.add(index + 1);
      cursor = MilaDatabase.textGroupNextIndex(index, 3, 'sequential');
    }
    expect(selected, <int>[1, 2, 3]);
    expect(MilaDatabase.textGroupSelectionIndex(cursor, 3, 'sequential'), 3);
  });

  test('paste accepts 500 texts and does not reject a longer saved list', () async {
    final items = List<String>.generate(500, (index) => 'message-' + (index + 1).toString());
    final saved = await database.saveTextGroup('500 texts', items);
    expect((saved['items'] as List).length, 500);

    final longer = await database.saveTextGroup('More texts', <String>[
      ...items,
      'message-501',
      'message-502',
    ]);
    expect((longer['items'] as List).length, 502);

    expect(await database.textGroupCursor('task-1', saved['id'] as String), 0);
    await database.setTextGroupCursor('task-1', saved['id'] as String, 42);
    expect(await database.textGroupCursor('task-1', saved['id'] as String), 42);

    await database.resetTextGroupCursor('task-1', saved['id'] as String);
    expect(await database.textGroupCursor('task-1', saved['id'] as String), 0);
  });

  test('task deletion clears only that task list cursor', () async {
    final saved = await database.saveTextGroup('Names', <String>['Ada']);
    await database.setTextGroupCursor('task-a', saved['id'] as String, 1);
    await database.setTextGroupCursor('task-b', saved['id'] as String, 1);

    await database.deleteTask('task-a');

    expect(await database.textGroupCursor('task-a', saved['id'] as String), 0);
    expect(await database.textGroupCursor('task-b', saved['id'] as String), 1);
  });
}
