import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/task_interpreter.dart';
import 'package:mila_flutter_module/task_models.dart';

class _FakeExecutor implements MilaStepExecutor {
  final List<String> calls = <String>[];
  final Map<String, List<MilaStepResult>> scripted = <String, List<MilaStepResult>>{};
  final Map<String, MilaTask> subtasks = <String, MilaTask>{};
  final Set<String> matchingBranches = <String>{};
  int cancellations = 0;

  @override
  Future<MilaStepResult> execute(
    MilaTask task,
    MilaStep step, {
    required int attempt,
  }) async {
    if (step.fields['_mila_internal'] != true) {
      calls.add(step.id.isEmpty ? step.type : step.id);
    }
    final results = scripted[step.id];
    if (results != null && results.isNotEmpty) return results.removeAt(0);
    return MilaStepResult.ok(step.label);
  }

  @override
  Future<bool> matchesBranch(MilaTask task, MilaActionBranch branch) async {
    return matchingBranches.contains(branch.condition);
  }

  @override
  Future<MilaTask?> loadTask(String taskId) async => subtasks[taskId];

  @override
  Future<void> cancelCurrentStep() async {
    cancellations++;
  }
}

MilaTask _task(
  List<MilaStep> steps, {
  List<MilaStep> onSuccess = const <MilaStep>[],
  List<MilaStep> onFailure = const <MilaStep>[],
  Map<String, dynamic> fields = const <String, dynamic>{},
}) {
  return MilaTask(
    id: 'root',
    name: 'Test task',
    steps: steps,
    onTaskSuccess: onSuccess,
    onTaskFailure: onFailure,
    fields: fields,
  );
}

void main() {
  test('runs ordered actions and retries a failed step before continuing', () async {
    final executor = _FakeExecutor()
      ..scripted['first'] = <MilaStepResult>[
        MilaStepResult.fail('Not found'),
        MilaStepResult.ok('Found'),
      ];
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'first',
          type: 'if_text',
          label: 'Find text',
          fields: <String, dynamic>{
            'on_fail': 'retry',
            'retry_count': 1,
            'retry_delay_ms': 0,
          },
        ),
        MilaStep(id: 'second', type: 'tap', label: 'Tap'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['first', 'first', 'second']);
    expect(result.status, MilaRunStatus.completed);
    expect(result.completedActions, 2);
    expect(result.failedActions, 1);
    expect(result.retryCount, 1);
  });

  test('executes loop markers as repeated ordered action sequences', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'loop',
          type: 'loop',
          fields: <String, dynamic>{'count': 3},
        ),
        MilaStep(id: 'repeat', type: 'tap', label: 'Repeat'),
        MilaStep(id: 'loop-end', type: 'loop_end'),
        MilaStep(id: 'after', type: 'back', label: 'After loop'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['repeat', 'repeat', 'repeat', 'after']);
    expect(result.status, MilaRunStatus.completed);
    expect(result.completedActions, 4);
  });

  test('one flat sequence executes tap, jump, then the selected tap in order', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'tap-before-jump', type: 'tap', label: 'First tap'),
        MilaStep(
          id: 'jump-forward',
          type: 'jump',
          label: 'Jump',
          fields: <String, dynamic>{'to_step': 'tap-after-jump'},
        ),
        MilaStep(id: 'skipped-tap', type: 'tap', label: 'Skipped tap'),
        MilaStep(id: 'tap-after-jump', type: 'tap', label: 'Next tap'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['tap-before-jump', 'tap-after-jump']);
    expect(result.status, MilaRunStatus.completed);
    expect(result.completedActions, 2);
  });

  test('a single Repeat row runs its nested ordered actions before continuing', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'repeat-group',
          type: 'loop',
          label: 'Repeat',
          fields: <String, dynamic>{'count': 3},
          sequences: <String, List<MilaStep>>{
            'microtask_steps': <MilaStep>[
              MilaStep(id: 'tap-in-repeat', type: 'tap', label: 'Tap'),
              MilaStep(id: 'wait-in-repeat', type: 'wait', label: 'Wait'),
            ],
          },
        ),
        MilaStep(id: 'after-repeat', type: 'back', label: 'After repeat'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(
      executor.calls,
      <String>[
        'tap-in-repeat',
        'wait-in-repeat',
        'tap-in-repeat',
        'wait-in-repeat',
        'tap-in-repeat',
        'wait-in-repeat',
        'after-repeat',
      ],
    );
    expect(result.status, MilaRunStatus.completed);
    expect(result.completedActions, 7);
  });

  test('break loop exits the nearest loop without running remaining body steps', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'loop', type: 'loop', fields: <String, dynamic>{'count': 5}),
        MilaStep(id: 'first', type: 'tap'),
        MilaStep(id: 'break', type: 'break_loop'),
        MilaStep(id: 'skipped', type: 'tap'),
        MilaStep(id: 'end', type: 'loop_end'),
        MilaStep(id: 'after', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['first', 'after']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('jump resolves a step id and skips the intervening steps', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'jump',
          type: 'jump',
          fields: <String, dynamic>{'to_step': 'destination'},
        ),
        MilaStep(id: 'skipped', type: 'tap'),
        MilaStep(id: 'destination', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['destination']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('loop_jump continues the next iteration from the loop start', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'loop', type: 'loop', fields: <String, dynamic>{
          'count': 3,
          'var_name': 'custom_index',
        }),
        MilaStep(id: 'visit', type: 'tap'),
        MilaStep(id: 'continue', type: 'loop_jump', fields: <String, dynamic>{
          'target': 'start',
        }),
        MilaStep(id: 'skipped', type: 'tap'),
        MilaStep(id: 'end', type: 'loop_end'),
        MilaStep(id: 'after', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['visit', 'visit', 'visit', 'after']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('loop_jump end exits the current loop', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'loop', type: 'loop', fields: <String, dynamic>{'count': 5}),
        MilaStep(id: 'first', type: 'tap'),
        MilaStep(id: 'exit', type: 'loop_jump', fields: <String, dynamic>{
          'target': 'end',
        }),
        MilaStep(id: 'skipped', type: 'tap'),
        MilaStep(id: 'end', type: 'loop_end'),
        MilaStep(id: 'after', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['first', 'after']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('jump_group jumps to the first later row with matching group name', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'jump', type: 'jump_group', fields: <String, dynamic>{
          'group_name': 'Second group',
        }),
        MilaStep(id: 'skipped', type: 'tap'),
        MilaStep(id: 'destination', type: 'back', fields: <String, dynamic>{
          'group_name': 'Second group',
        }),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['destination']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('ordered Tap then Jump then Tap skips only the selected middle step', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'tap-first', type: 'tap', label: 'Tap first'),
        MilaStep(
          id: 'jump-over',
          type: 'jump',
          fields: <String, dynamic>{'to_step': 'tap-last'},
        ),
        MilaStep(id: 'tap-skipped', type: 'tap', label: 'Must be skipped'),
        MilaStep(id: 'tap-last', type: 'tap', label: 'Tap last'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['tap-first', 'tap-last']);
    expect(result.status, MilaRunStatus.completed);
    expect(result.completedActions, 2);
  });

  test('microtask runs its nested sequence and then the success follow-up', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'group',
          type: 'microtask',
          sequences: <String, List<MilaStep>>{
            'microtask_steps': <MilaStep>[
              MilaStep(id: 'inside-1', type: 'tap'),
              MilaStep(id: 'inside-2', type: 'wait'),
            ],
            'on_success_actions': <MilaStep>[
              MilaStep(id: 'after-group', type: 'back'),
            ],
          },
        ),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['inside-1', 'inside-2', 'after-group']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('subtask uses the same interpreter and resumes the parent sequence', () async {
    final executor = _FakeExecutor();
    executor.subtasks['child'] = _task(
      <MilaStep>[MilaStep(id: 'child-action', type: 'tap')],
    ).copyWith(id: 'child', name: 'Child task');
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'subtask',
          type: 'run_subtask',
          fields: <String, dynamic>{'task_id': 'child'},
        ),
        MilaStep(id: 'parent-action', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['child-action', 'parent-action']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('subtask runs its own repeat and task-success actions before the parent continues', () async {
    final executor = _FakeExecutor();
    executor.subtasks['child'] = _task(
      <MilaStep>[MilaStep(id: 'child-action', type: 'tap')],
      onSuccess: <MilaStep>[
        MilaStep(id: 'child-task-success', type: 'back'),
      ],
      fields: <String, dynamic>{'repeat': 2},
    ).copyWith(id: 'child', name: 'Child task');

    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'subtask',
          type: 'run_subtask',
          fields: <String, dynamic>{'task_id': 'child'},
        ),
        MilaStep(id: 'parent-action', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(
      executor.calls,
      <String>[
        'child-action',
        'child-action',
        'child-task-success',
        'parent-action',
      ],
    );
    expect(result.status, MilaRunStatus.completed);
  });

  test('subtask task-failure actions run before the parent handles the failure', () async {
    final executor = _FakeExecutor()
      ..scripted['child-check'] = <MilaStepResult>[
        MilaStepResult.fail('Child target missing'),
      ];
    executor.subtasks['child'] = _task(
      <MilaStep>[
        MilaStep(
          id: 'child-check',
          type: 'if_text',
          fields: <String, dynamic>{'on_fail': 'stop'},
        ),
      ],
      onFailure: <MilaStep>[
        MilaStep(id: 'child-task-failure', type: 'back'),
      ],
    ).copyWith(id: 'child', name: 'Child task');

    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'subtask',
          type: 'run_subtask',
          fields: <String, dynamic>{
            'task_id': 'child',
            'on_fail': 'continue',
          },
          sequences: <String, List<MilaStep>>{
            'on_failure_actions': <MilaStep>[
              MilaStep(id: 'parent-step-failure', type: 'set_variable'),
            ],
          },
        ),
        MilaStep(id: 'parent-action', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(
      executor.calls,
      <String>[
        'child-check',
        'child-task-failure',
        'parent-step-failure',
        'parent-action',
      ],
    );
    expect(result.status, MilaRunStatus.completed);
  });

  test('conditional branch group uses the first matching branch', () async {
    final executor = _FakeExecutor()..matchingBranches.add('ready');
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'choose',
          type: 'conditional_branch_group',
          branches: <MilaActionBranch>[
            MilaActionBranch(
              condition: 'not-ready',
              actions: <MilaStep>[MilaStep(id: 'wrong', type: 'tap')],
            ),
            MilaActionBranch(
              condition: 'ready',
              actions: <MilaStep>[MilaStep(id: 'selected', type: 'tap')],
            ),
          ],
        ),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['selected']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('failed step can run its failure sequence and jump to a chosen destination', () async {
    final executor = _FakeExecutor()
      ..scripted['check'] = <MilaStepResult>[MilaStepResult.fail('Not ready')];
    final task = _task(
      <MilaStep>[
        MilaStep(
          id: 'check',
          type: 'if_text',
          fields: <String, dynamic>{
            'on_fail': 'jump',
            'fail_to_step': 'fallback',
          },
          sequences: <String, List<MilaStep>>{
            'on_failure_actions': <MilaStep>[
              MilaStep(id: 'failure-note', type: 'set_variable'),
            ],
          },
        ),
        MilaStep(id: 'skipped', type: 'tap'),
        MilaStep(id: 'fallback', type: 'back'),
      ],
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(executor.calls, <String>['check', 'failure-note', 'fallback']);
    expect(result.status, MilaRunStatus.completed);
  });

  test('task execution limit stops runaway action sequences', () async {
    final executor = _FakeExecutor();
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'one', type: 'tap'),
        MilaStep(id: 'two', type: 'tap'),
        MilaStep(id: 'three', type: 'tap'),
      ],
      fields: <String, dynamic>{'max_action_executions': 2},
    );

    final result = await MilaTaskInterpreter(executor: executor).run(task);

    expect(result.status, MilaRunStatus.stopped);
    expect(executor.calls, <String>['one', 'two']);
    expect(result.completedActions, 2);
  });

  test('pause waits at the next safe step boundary and resume continues', () async {
    final executor = _FakeExecutor();
    final firstAction = Completer<MilaStepResult>();
    final calls = <String>[];
    final controlled = _CompleterExecutor(executor, firstAction, calls);
    final interpreter = MilaTaskInterpreter(executor: controlled);
    final task = _task(
      <MilaStep>[
        MilaStep(id: 'first', type: 'tap'),
        MilaStep(id: 'second', type: 'back'),
      ],
    );

    final running = interpreter.run(task);
    await Future<void>.delayed(Duration.zero);
    await interpreter.pause();
    firstAction.complete(MilaStepResult.ok());
    await Future<void>.delayed(Duration.zero);
    expect(interpreter.snapshot?.status, MilaRunStatus.paused);

    await interpreter.resume();
    final result = await running;

    expect(calls, <String>['first', 'second']);
    expect(result.status, MilaRunStatus.completed);
  });
}

class _CompleterExecutor implements MilaStepExecutor {
  _CompleterExecutor(this.delegate, this.firstAction, this.calls);

  final _FakeExecutor delegate;
  final Completer<MilaStepResult> firstAction;
  final List<String> calls;

  @override
  Future<MilaStepResult> execute(
    MilaTask task,
    MilaStep step, {
    required int attempt,
  }) async {
    calls.add(step.id);
    if (step.id == 'first') return firstAction.future;
    return MilaStepResult.ok();
  }

  @override
  Future<bool> matchesBranch(MilaTask task, MilaActionBranch branch) =>
      delegate.matchesBranch(task, branch);

  @override
  Future<MilaTask?> loadTask(String taskId) => delegate.loadTask(taskId);

  @override
  Future<void> cancelCurrentStep() => delegate.cancelCurrentStep();
}
