import 'package:flutter_test/flutter_test.dart';

import 'package:mila_agent/models.dart';
import 'package:mila_agent/store.dart';

class _MemoryPreferences implements MilaPreferences {
  final Map<String, Object?> _values = {};

  @override
  Future<String?> getString(String key) async => _values[key] as String?;

  @override
  Future<bool?> getBool(String key) async => _values[key] as bool?;

  @override
  Future<int?> getInt(String key) async => _values[key] as int?;

  @override
  Future<void> setString(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> setBool(String key, bool value) async {
    _values[key] = value;
  }

  @override
  Future<void> setInt(String key, int value) async {
    _values[key] = value;
  }
}

void main() {
  test('persists tasks across store instances', () async {
    final preferences = _MemoryPreferences();
    final first = MilaStore(preferences: preferences);
    await first.initialize();
    await first.saveTask(AutomationTask(name: 'Saved task'));

    final second = MilaStore(preferences: preferences);
    await second.initialize();

    expect(second.tasks, hasLength(1));
    expect(second.tasks.single.name, 'Saved task');
  });

  test('persists folders and moves tasks between folders', () async {
    final store = MilaStore(preferences: _MemoryPreferences());
    await store.initialize();
    expect(await store.createFolder('Games'), isTrue);
    expect(await store.createFolder('Games'), isFalse);
    final task = AutomationTask(name: 'Game task');
    await store.saveTask(task);
    await store.moveTaskToFolder(task.id, 'Games');
    expect(store.tasks.single.folderId, 'Games');
    await store.deleteFolder('Games');
    expect(store.tasks.single.folderId, isNull);
    expect(store.folders, isEmpty);
  });

  test('exports and imports task data', () async {
    final source = MilaStore(preferences: _MemoryPreferences());
    await source.initialize();
    await source.saveTask(AutomationTask(
      id: 'task-export',
      name: 'Exported',
      steps: [AutomationStep(kind: StepKind.delay)],
    ));

    final destination = MilaStore(preferences: _MemoryPreferences());
    await destination.initialize();
    await destination.importTasks(source.exportTasks());

    expect(destination.tasks.single.name, 'Exported');
    expect(destination.tasks.single.steps.single.kind, StepKind.delay);
  });

  test('limits stored run history and can clear it', () async {
    final store = MilaStore(preferences: _MemoryPreferences());
    await store.initialize();
    final now = DateTime.now();
    await store.addRun(RunRecord(
      id: 'run-1',
      taskId: 'task-1',
      taskName: 'One',
      startedAt: now,
      finishedAt: now,
      status: 'completed',
      stepResults: const {},
    ));
    expect(store.history, hasLength(1));
    await store.clearHistory();
    expect(store.history, isEmpty);
  });
}
