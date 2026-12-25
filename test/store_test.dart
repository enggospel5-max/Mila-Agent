import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mila_agent/models.dart';
import 'package:mila_agent/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('persists tasks across store instances', () async {
    final first = MilaStore();
    await first.initialize();
    await first.saveTask(AutomationTask(name: 'Saved task'));

    final second = MilaStore();
    await second.initialize();

    expect(second.tasks, hasLength(1));
    expect(second.tasks.single.name, 'Saved task');
  });

  test('persists folders and moves tasks between folders', () async {
    final store = MilaStore();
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
    final source = MilaStore();
    await source.initialize();
    await source.saveTask(AutomationTask(
      id: 'task-export',
      name: 'Exported',
      steps: [AutomationStep(kind: StepKind.delay)],
    ));

    final destination = MilaStore();
    await destination.initialize();
    await destination.importTasks(source.exportTasks());

    expect(destination.tasks.single.name, 'Exported');
    expect(destination.tasks.single.steps.single.kind, StepKind.delay);
  });

  test('limits stored run history and can clear it', () async {
    final store = MilaStore();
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
