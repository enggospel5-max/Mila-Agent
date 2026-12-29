import 'dart:async';

import 'task_models.dart';

enum MilaRunStatus { running, paused, completed, failed, stopped }

class MilaStepResult {
  const MilaStepResult({
    required this.success,
    this.message = '',
    this.data,
  });

  factory MilaStepResult.ok([String message = '', Object? data]) =>
      MilaStepResult(success: true, message: message, data: data);

  factory MilaStepResult.fail([String message = '', Object? data]) =>
      MilaStepResult(success: false, message: message, data: data);

  final bool success;
  final String message;
  final Object? data;
}

/// Native Android code supplies individual platform capabilities through this
/// boundary. It does not schedule, order, retry or branch task steps.
abstract interface class MilaStepExecutor {
  Future<MilaStepResult> execute(
    MilaTask task,
    MilaStep step, {
    required int attempt,
  });

  Future<bool> matchesBranch(MilaTask task, MilaActionBranch branch);

  Future<MilaTask?> loadTask(String taskId);

  Future<void> cancelCurrentStep();
}

class MilaRunSnapshot {
  const MilaRunSnapshot({
    required this.taskId,
    required this.taskName,
    required this.status,
    required this.startedAt,
    required this.completedActions,
    required this.failedActions,
    required this.retryCount,
    required this.currentStepId,
    required this.message,
    this.finishedAt,
  });

  final String taskId;
  final String taskName;
  final MilaRunStatus status;
  final DateTime startedAt;
  final DateTime? finishedAt;
  final int completedActions;
  final int failedActions;
  final int retryCount;
  final String currentStepId;
  final String message;

  Duration get elapsed =>
      (finishedAt ?? DateTime.now()).difference(startedAt);
}

typedef MilaRunObserver = void Function(MilaRunSnapshot snapshot);

/// Dart-owned ordered task interpreter.
///
/// It controls sequence order, action groups, nested tasks, loop markers,
/// success/failure actions, retry policy, jumps, pausing, cancellation and run
/// safety limits. The injected executor performs one selected action only.
class MilaTaskInterpreter {
  MilaTaskInterpreter({
    required MilaStepExecutor executor,
    MilaRunObserver? onUpdate,
    Future<void> Function(Duration duration)? delay,
  })  : _executor = executor,
        _onUpdate = onUpdate,
        _delay = delay ?? _defaultDelay;

  static const int maxNestedDepth = 12;
  static const int maxActionExecutions = 50000;
  static const int maxTaskRepeats = 999;
  static const int maxRetries = 20;

  final MilaStepExecutor _executor;
  final MilaRunObserver? _onUpdate;
  final Future<void> Function(Duration duration) _delay;

  MilaRunSnapshot? _snapshot;
  Completer<void>? _resumeGate;
  bool _pauseRequested = false;
  bool _stopRequested = false;
  bool _running = false;
  Stopwatch? _stopwatch;
  int _maxRuntimeMs = 0;
  int _maxActionAttempts = 0;
  int _activeLoopDepth = 0;

  MilaRunSnapshot? get snapshot => _snapshot;
  bool get isRunning => _running;

  static Future<void> _defaultDelay(Duration duration) =>
      Future<void>.delayed(duration);

  Future<MilaRunSnapshot> run(MilaTask task) async {
    if (_running) {
      throw StateError('Mila is already running an automation.');
    }

    _running = true;
    _pauseRequested = false;
    _stopRequested = false;
    _resumeGate = null;
    _stopwatch = Stopwatch()..start();
    _maxRuntimeMs = _bounded(
      task.fields['max_runtime_seconds'],
      min: 0,
      max: 86400,
    ) * 1000;
    _maxActionAttempts = _bounded(
      task.fields['max_action_executions'],
      min: 0,
      max: maxActionExecutions,
    );

    final startedAt = DateTime.now();
    _publish(
      MilaRunSnapshot(
        taskId: task.id,
        taskName: task.name,
        status: MilaRunStatus.running,
        startedAt: startedAt,
        completedActions: 0,
        failedActions: 0,
        retryCount: 0,
        currentStepId: '',
        message: 'Started',
      ),
    );

    try {
      _activeLoopDepth = 0;
      final repeatUntilStopped = task.fields['repeat_until_stopped'] == true;
      final repeats = _bounded(
        task.fields['repeat'],
        min: 1,
        max: maxTaskRepeats,
        fallback: 1,
      );
      var pass = 0;

      do {
        final outcome = await _runSequence(
          task,
          task.steps,
          depth: 0,
          subtaskStack: <String>{task.id},
        );
        if (outcome.fatal) {
          await _runSequence(
            task,
            task.onTaskFailure,
            depth: 0,
            subtaskStack: <String>{task.id},
          );
          _finish(
            task,
            MilaRunStatus.failed,
            outcome.message.isEmpty ? 'Automation failed' : outcome.message,
            startedAt,
          );
          return _snapshot!;
        }
        if (_stopRequested) break;

        pass++;
        if (!repeatUntilStopped && pass >= repeats) break;
        await _checkpoint();
        await _delay(const Duration(milliseconds: 150));
      } while (repeatUntilStopped || pass < repeats);

      if (_stopRequested) {
        _finish(task, MilaRunStatus.stopped, 'Stopped', startedAt);
      } else {
        final taskSuccess = await _runSequence(
          task,
          task.onTaskSuccess,
          depth: 0,
          subtaskStack: <String>{task.id},
        );
        if (taskSuccess.fatal) {
          await _runSequence(
            task,
            task.onTaskFailure,
            depth: 0,
            subtaskStack: <String>{task.id},
          );
          _finish(task, MilaRunStatus.failed, taskSuccess.message, startedAt);
        } else {
          _finish(task, MilaRunStatus.completed, 'Completed', startedAt);
        }
      }
    } on _StopRun {
      _finish(task, MilaRunStatus.stopped, 'Stopped', startedAt);
    } on _RuntimeLimit {
      await _executor.cancelCurrentStep();
      _finish(task, MilaRunStatus.stopped, 'Time limit reached', startedAt);
    } catch (error) {
      await _executor.cancelCurrentStep();
      await _runSequence(
        task,
        task.onTaskFailure,
        depth: 0,
        subtaskStack: <String>{task.id},
      );
      _finish(task, MilaRunStatus.failed, _safeMessage(error), startedAt);
    } finally {
      _running = false;
      _stopwatch?.stop();
      _resumeGate = null;
      _pauseRequested = false;
    }

    return _snapshot!;
  }

  Future<void> pause() async {
    if (!_running || _pauseRequested) return;
    _pauseRequested = true;
    _publishFromCurrent(status: MilaRunStatus.paused, message: 'Paused');
  }

  Future<void> resume() async {
    if (!_running || !_pauseRequested) return;
    _pauseRequested = false;
    final gate = _resumeGate;
    _resumeGate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
    _publishFromCurrent(status: MilaRunStatus.running, message: 'Resumed');
  }

  Future<void> stop() async {
    if (!_running || _stopRequested) return;
    _stopRequested = true;
    final gate = _resumeGate;
    _resumeGate = null;
    if (gate != null && !gate.isCompleted) gate.complete();
    await _executor.cancelCurrentStep();
  }

  Future<_SequenceOutcome> _runSequence(
    MilaTask task,
    List<MilaStep> steps, {
    required int depth,
    required Set<String> subtaskStack,
    int loopDepth = 0,
  }) async {
    if (depth > maxNestedDepth) {
      return const _SequenceOutcome.fatal('Action group nesting is too deep.');
    }

    var index = 0;
    while (index < steps.length) {
      await _checkpoint();
      final step = steps[index];

      if (!step.enabled) {
        index++;
        continue;
      }

      final type = step.type;
      if (type == 'loop') {
        // New workflows store repeat actions inside the Loop row, so the
        // editor remains a single ordered list. The marker form is still read
        // for older imported automations.
        final nestedBody = step.sequence('microtask_steps');
        final end = nestedBody.isEmpty ? _findLoopEnd(steps, index) : -1;
        if (nestedBody.isEmpty && end < 0) {
          return _handleStepFailure(
            task,
            step,
            'Add actions to repeat',
            depth,
            subtaskStack,
          );
        }
        final bodySteps = nestedBody.isNotEmpty
            ? nestedBody
            : steps.sublist(index + 1, end);
        final total = _bounded(
          step.fields['count'],
          min: 1,
          max: maxTaskRepeats,
          fallback: 1,
        );
        final infinite = step.fields['infinite'] == true ||
            step.fields['repeat_until_stopped'] == true;
        final iterations = infinite ? maxActionExecutions : total;
        final loopVariable = _text(step.fields['var_name']).trim().isEmpty
            ? 'loop_index'
            : _text(step.fields['var_name']).trim();
        final initialized = await _writeLoopVariables(task, loopVariable, 1, total);
        if (!initialized.success) {
          return _SequenceOutcome.fatal(
            initialized.message.isEmpty ? 'Could not start the loop' : initialized.message,
          );
        }
        var jumped = false;
        for (var iteration = 0; iteration < iterations; iteration++) {
          await _checkpoint();
          final updated = await _writeLoopVariables(
            task,
            loopVariable,
            iteration + 1,
            total,
          );
          if (!updated.success) {
            return _SequenceOutcome.fatal(
              updated.message.isEmpty ? 'Could not update the loop counter' : updated.message,
            );
          }
          _activeLoopDepth++;
          late _SequenceOutcome body;
          try {
            body = await _runSequence(
              task,
              bodySteps,
              depth: depth + 1,
              subtaskStack: subtaskStack,
              loopDepth: loopDepth + 1,
            );
          } finally {
            _activeLoopDepth--;
          }
          if (body.fatal) return body;
          if (body.breakLoop) break;
          if (body.jumpTarget != null) {
            final targetIndex = _resolveStepIndex(steps, body.jumpTarget!);
            if (targetIndex == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + body.jumpTarget!,
              );
            }
            index = targetIndex;
            jumped = true;
            break;
          }
          if (_stopRequested) throw const _StopRun();
          if (iteration == iterations - 1 && infinite) {
            throw const _RuntimeLimit();
          }
        }
        if (!jumped) index += nestedBody.isNotEmpty ? 1 : end - index + 1;
        continue;
      }

      if (type == 'loop_end') {
        index++;
        continue;
      }
      if (type == 'break_loop') {
        if (loopDepth == 0) {
          return _handleStepFailure(
            task, step, 'There is no active loop to break', depth, subtaskStack,
          );
        }
        return const _SequenceOutcome.breaking();
      }
      if (type == 'continue_loop') {
        if (loopDepth == 0) {
          return _handleStepFailure(
            task, step, 'There is no active loop to continue', depth, subtaskStack,
          );
        }
        return const _SequenceOutcome.continuing();
      }
      if (type == 'loop_jump') {
        if (loopDepth == 0) {
          return _handleStepFailure(
            task, step, 'There is no active loop to jump within', depth, subtaskStack,
          );
        }
        return _text(step.fields['target']).trim().toLowerCase() == 'end'
            ? const _SequenceOutcome.breaking()
            : const _SequenceOutcome.continuing();
      }

      if (type == 'jump_group') {
        final wanted = _text(
          step.fields['target'] ?? step.fields['group_name'],
        ).trim();
        var destination = -1;
        if (wanted.isNotEmpty) {
          for (var candidate = index + 1; candidate < steps.length; candidate++) {
            if (_text(steps[candidate].fields['group_name']).trim() == wanted) {
              destination = candidate;
              break;
            }
          }
        }
        if (destination < 0) {
          final failed = await _handleStepFailure(
            task,
            step,
            wanted.isEmpty ? 'Choose an action group' : 'Action group not found',
            depth,
            subtaskStack,
          );
          if (failed.fatal) return failed;
          if (failed.jumpTarget != null) {
            final fallback = _resolveStepIndex(steps, failed.jumpTarget!);
            if (fallback == null) {
              return _SequenceOutcome.fatal('Jump destination was not found');
            }
            index = fallback;
          } else {
            index++;
          }
          continue;
        }
        index = destination;
        continue;
      }

      if (type == 'jump') {
        final target = _jumpTarget(step);
        if (target == null || target.isEmpty) {
          final outcome = await _handleStepFailure(
            task,
            step,
            'Choose a destination step',
            depth,
            subtaskStack,
          );
          if (outcome.fatal) return outcome;
          index++;
          continue;
        }
        final targetIndex = _resolveStepIndex(steps, target);
        if (targetIndex == null) {
          return _handleStepFailure(
            task,
            step,
            'Jump destination was not found: ' + target,
            depth,
            subtaskStack,
          );
        }
        index = targetIndex;
        continue;
      }

      if (type == 'microtask') {
        final nested = await _runNested(
          task,
          step.sequence('microtask_steps'),
          depth,
          subtaskStack,
        );
        if (nested.fatal || nested.breakLoop || nested.continueLoop) {
          return nested;
        }
        if (nested.jumpTarget != null) {
          final targetIndex = _resolveStepIndex(steps, nested.jumpTarget!);
          if (targetIndex == null) {
            return _SequenceOutcome.fatal(
              'Jump destination was not found: ' + nested.jumpTarget!,
            );
          }
          index = targetIndex;
        } else {
          final success = await _runNested(
            task,
            step.sequence('on_success_actions'),
            depth,
            subtaskStack,
          );
          if (success.fatal || success.breakLoop || success.continueLoop) return success;
          if (success.jumpTarget != null) {
            final targetIndex = _resolveStepIndex(steps, success.jumpTarget!);
            if (targetIndex == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + success.jumpTarget!,
              );
            }
            index = targetIndex;
          } else {
            index++;
          }
        }
        continue;
      }

      if (type == 'run_subtask') {
        final target = _text(
          step.fields['task_id'] ?? step.fields['target'],
        );
        if (target.isEmpty || subtaskStack.contains(target)) {
          final failed = await _handleStepFailure(
            task,
            step,
            target.isEmpty
                ? 'Choose a saved automation'
                : 'A subtask cannot call itself',
            depth,
            subtaskStack,
          );
          if (failed.fatal) return failed;
          if (failed.jumpTarget != null) {
            final destination = _resolveStepIndex(steps, failed.jumpTarget!);
            if (destination == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + failed.jumpTarget!,
              );
            }
            index = destination;
          } else {
            index++;
          }
          continue;
        }

        final subtask = await _executor.loadTask(target);
        if (subtask == null || !subtask.enabled || subtask.steps.isEmpty) {
          final reason = subtask == null
              ? 'Saved automation not found'
              : (!subtask.enabled
                  ? 'This saved automation is disabled'
                  : 'This saved automation has no actions');
          final failed = await _handleStepFailure(
            task,
            step,
            reason,
            depth,
            subtaskStack,
          );
          if (failed.fatal) return failed;
          if (failed.jumpTarget != null) {
            final destination = _resolveStepIndex(steps, failed.jumpTarget!);
            if (destination == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + failed.jumpTarget!,
              );
            }
            index = destination;
          } else {
            index++;
          }
          continue;
        }

        final nextStack = <String>{...subtaskStack, target};
        final nested = await _runCompleteSubtask(
          subtask,
          depth: depth + 1,
          subtaskStack: nextStack,
          loopDepth: _activeLoopDepth,
        );
        if (nested.breakLoop || nested.continueLoop) {
          return nested;
        }
        if (nested.fatal) {
          final failed = await _handleStepFailure(
            task,
            step,
            nested.message,
            depth,
            subtaskStack,
          );
          if (failed.fatal) return failed;
          if (failed.jumpTarget != null) {
            final destination = _resolveStepIndex(steps, failed.jumpTarget!);
            if (destination == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + failed.jumpTarget!,
              );
            }
            index = destination;
          } else {
            index++;
          }
        } else {
          final success = await _runNested(
            task,
            step.sequence('on_success_actions'),
            depth,
            subtaskStack,
          );
          if (success.fatal || success.breakLoop || success.continueLoop) return success;
          if (success.jumpTarget != null) {
            final targetIndex = _resolveStepIndex(steps, success.jumpTarget!);
            if (targetIndex == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + success.jumpTarget!,
              );
            }
            index = targetIndex;
          } else {
            index++;
          }
        }
        continue;
      }

      if (type == 'conditional_branch_group') {
        MilaActionBranch? selected;
        for (final branch in step.branches) {
          await _checkpoint();
          if (await _executor.matchesBranch(task, branch)) {
            selected = branch;
            break;
          }
        }
        if (selected == null) {
          final failed = await _handleStepFailure(
            task,
            step,
            'No condition matched',
            depth,
            subtaskStack,
          );
          if (failed.fatal) return failed;
          if (failed.jumpTarget != null) {
            final destination = _resolveStepIndex(steps, failed.jumpTarget!);
            if (destination == null) {
              return _SequenceOutcome.fatal(
                'Jump destination was not found: ' + failed.jumpTarget!,
              );
            }
            index = destination;
          } else {
            index++;
          }
          continue;
        }

        final outcome = await _runNested(
          task,
          selected.actions,
          depth,
          subtaskStack,
        );
        if (outcome.fatal || outcome.breakLoop || outcome.continueLoop) {
          return outcome;
        }
        if (outcome.jumpTarget != null) {
          final destination = _resolveStepIndex(steps, outcome.jumpTarget!);
          if (destination == null) {
            return _SequenceOutcome.fatal(
              'Jump destination was not found: ' + outcome.jumpTarget!,
            );
          }
          index = destination;
        } else {
          index++;
        }
        continue;
      }

      if (type == 'stop') {
        _stopRequested = true;
        throw const _StopRun();
      }
      if (type == 'pause') {
        _pauseRequested = true;
        await _checkpoint();
        index++;
        continue;
      }

      final actionOutcome = await _executeWithRetry(
        task,
        step,
        depth,
        subtaskStack,
      );
      if (actionOutcome.fatal || actionOutcome.breakLoop ||
          actionOutcome.continueLoop) {
        return actionOutcome;
      }
      if (actionOutcome.jumpTarget != null) {
        final destination = _resolveStepIndex(steps, actionOutcome.jumpTarget!);
        if (destination == null) {
          return _SequenceOutcome.fatal(
            'Jump destination was not found: ' + actionOutcome.jumpTarget!,
          );
        }
        index = destination;
      } else {
        index++;
      }
    }

    return const _SequenceOutcome.success();
  }

  Future<_SequenceOutcome> _runCompleteSubtask(
    MilaTask subtask, {
    required int depth,
    required Set<String> subtaskStack,
    required int loopDepth,
  }) async {
    if (subtask.steps.isEmpty) {
      return const _SequenceOutcome.fatal('This saved automation has no actions');
    }

    final infinite = subtask.fields['repeat_until_stopped'] == true;
    final repeatCount = _bounded(
      subtask.fields['repeat'],
      min: 1,
      max: maxTaskRepeats,
      fallback: 1,
    );
    final totalPasses = infinite ? maxActionExecutions : repeatCount;
    var pass = 0;

    do {
      await _checkpoint();
      final outcome = await _runSequence(
        subtask,
        subtask.steps,
        depth: depth,
        subtaskStack: subtaskStack,
        loopDepth: loopDepth,
      );

      if (outcome.fatal) {
        final failure = await _runSequence(
          subtask,
          subtask.onTaskFailure,
          depth: depth + 1,
          subtaskStack: subtaskStack,
          loopDepth: loopDepth,
        );
        if (failure.fatal) return failure;
        return outcome;
      }
      if (outcome.breakLoop || outcome.continueLoop ||
          outcome.jumpTarget != null) {
        return outcome;
      }

      pass++;
      if (!infinite && pass >= totalPasses) break;
      await _checkpoint();
      await _delay(const Duration(milliseconds: 150));
    } while (infinite || pass < totalPasses);

    final success = await _runSequence(
      subtask,
      subtask.onTaskSuccess,
      depth: depth + 1,
      subtaskStack: subtaskStack,
      loopDepth: loopDepth,
    );
    if (success.fatal || success.breakLoop || success.continueLoop ||
        success.jumpTarget != null) {
      return success;
    }
    return const _SequenceOutcome.success();
  }

  Future<_SequenceOutcome> _executeWithRetry(
    MilaTask task,
    MilaStep step,
    int depth,
    Set<String> subtaskStack,
  ) async {
    final rawRetryPolicy = _text(step.fields['on_fail']).trim();
    final retryPolicy = rawRetryPolicy.isEmpty ? 'continue' : rawRetryPolicy;
    final retryLimit = retryPolicy == 'retry'
        ? _bounded(step.fields['retry_count'], min: 0, max: maxRetries, fallback: 1)
        : 0;
    var attempt = 0;

    while (true) {
      await _checkpoint();
      _incrementAttempt(step);
      final timeout = _bounded(
        step.fields['timeout_ms'],
        min: 0,
        max: 600000,
      );
      late MilaStepResult result;
      try {
        final pending = _executor.execute(task, step, attempt: attempt);
        result = timeout > 0
            ? await pending.timeout(Duration(milliseconds: timeout))
            : await pending;
      } on TimeoutException {
        await _executor.cancelCurrentStep();
        result = MilaStepResult.fail('The step timed out');
      } catch (error) {
        result = MilaStepResult.fail(_safeMessage(error));
      }

      if (result.success) {
        _update(
          completedActions: (_snapshot?.completedActions ?? 0) + 1,
          currentStepId: step.id,
          message: result.message,
        );
        final nested = await _runNested(
          task,
          step.sequence('on_success_actions'),
          depth,
          subtaskStack,
        );
        if (nested.fatal || nested.breakLoop || nested.continueLoop ||
            nested.jumpTarget != null) {
          return nested;
        }
        final successTarget = _text(step.fields['success_to_step']).trim();
        if (successTarget.isNotEmpty) {
          return _SequenceOutcome.jump(successTarget);
        }
        return const _SequenceOutcome.success();
      }

      _update(
        failedActions: (_snapshot?.failedActions ?? 0) + 1,
        currentStepId: step.id,
        message: result.message,
      );

      if (attempt < retryLimit) {
        attempt++;
        _update(retryCount: (_snapshot?.retryCount ?? 0) + 1);
        final retryActions = await _runNested(
          task,
          step.sequence('retry_actions'),
          depth,
          subtaskStack,
        );
        if (retryActions.fatal || retryActions.breakLoop ||
            retryActions.continueLoop || retryActions.jumpTarget != null) {
          return retryActions;
        }
        final retryDelay = _bounded(
          step.fields['retry_delay_ms'],
          min: 0,
          max: 30000,
          fallback: 700,
        );
        if (retryDelay > 0) {
          await _delay(Duration(milliseconds: retryDelay));
        }
        continue;
      }

      final failureActions = step.sequence('on_failure_actions').isNotEmpty
          ? step.sequence('on_failure_actions')
          : step.sequence('else_actions');
      final nestedFailure = await _runNested(
        task,
        failureActions,
        depth,
        subtaskStack,
      );
      if (nestedFailure.fatal || nestedFailure.breakLoop ||
          nestedFailure.continueLoop || nestedFailure.jumpTarget != null) {
        return nestedFailure;
      }

      if (retryPolicy == 'stop') {
        return _SequenceOutcome.fatal(
          result.message.isEmpty ? 'A step failed' : result.message,
        );
      }
      if (retryPolicy == 'jump') {
        final destination = _text(step.fields['fail_to_step']).trim();
        if (destination.isEmpty) {
          return const _SequenceOutcome.fatal('Choose a failure destination');
        }
        return _SequenceOutcome.jump(destination);
      }
      return const _SequenceOutcome.success();
    }
  }

  Future<_SequenceOutcome> _handleStepFailure(
    MilaTask task,
    MilaStep step,
    String message,
    int depth,
    Set<String> subtaskStack,
  ) async {
    _update(
      failedActions: (_snapshot?.failedActions ?? 0) + 1,
      currentStepId: step.id,
      message: message,
    );
    final rawRetryPolicy = _text(step.fields['on_fail']).trim();
    final retryPolicy = rawRetryPolicy.isEmpty ? 'continue' : rawRetryPolicy;
    if (retryPolicy == 'stop') return _SequenceOutcome.fatal(message);
    if (retryPolicy == 'jump') {
      final target = _text(step.fields['fail_to_step']).trim();
      return target.isEmpty
          ? const _SequenceOutcome.fatal('Choose a failure destination')
          : _SequenceOutcome.jump(target);
    }
    return _runNested(
      task,
      step.sequence('on_failure_actions').isNotEmpty
          ? step.sequence('on_failure_actions')
          : step.sequence('else_actions'),
      depth,
      subtaskStack,
    );
  }

  Future<_SequenceOutcome> _runNested(
    MilaTask task,
    List<MilaStep> nested,
    int depth,
    Set<String> subtaskStack,
  ) async {
    if (nested.isEmpty) return const _SequenceOutcome.success();
    return _runSequence(
      task,
      nested,
      depth: depth + 1,
      subtaskStack: subtaskStack,
      loopDepth: _activeLoopDepth,
    );
  }

  Future<MilaStepResult> _writeLoopVariables(
    MilaTask task,
    String variableName,
    int current,
    int total,
  ) async {
    final values = <String, int>{
      variableName: current,
      'loop_count': total,
    };
    for (final entry in values.entries) {
      final action = MilaStep(
        type: 'set_variable',
        label: '',
        fields: <String, dynamic>{
          'var_name': entry.key,
          'value': entry.value.toString(),
          'value_type': 'number',
          'enabled': true,
          '_mila_internal': true,
        },
      );
      try {
        final result = await _executor.execute(task, action, attempt: 0);
        if (!result.success) return result;
      } catch (error) {
        return MilaStepResult.fail(_safeMessage(error));
      }
    }
    return MilaStepResult.ok();
  }

  int _findLoopEnd(List<MilaStep> steps, int start) {
    var nestedLoops = 0;
    for (var i = start + 1; i < steps.length; i++) {
      if (!steps[i].enabled) continue;
      if (steps[i].type == 'loop') nestedLoops++;
      if (steps[i].type == 'loop_end') {
        if (nestedLoops == 0) return i;
        nestedLoops--;
      }
    }
    return -1;
  }

  String? _jumpTarget(MilaStep step) {
    final value = step.fields['target'] ??
        step.fields['to_step'] ??
        step.fields['to_index'] ??
        step.fields['toUUID'];
    if (value == null) return null;
    return value.toString().trim();
  }

  int? _resolveStepIndex(List<MilaStep> steps, String target) {
    final byId = steps.indexWhere((step) => step.id == target);
    if (byId >= 0) return byId;
    final value = int.tryParse(target);
    if (value == null) return null;
    if (value >= 0 && value < steps.length) return value;
    return null;
  }

  Future<void> _checkpoint() async {
    if (_stopRequested) throw const _StopRun();
    final elapsed = _stopwatch?.elapsedMilliseconds ?? 0;
    if (_maxRuntimeMs > 0 && elapsed >= _maxRuntimeMs) {
      throw const _RuntimeLimit();
    }
    if (_maxActionAttempts > 0 &&
        (_snapshot?.completedActions ?? 0) +
                (_snapshot?.failedActions ?? 0) >=
            _maxActionAttempts) {
      throw const _RuntimeLimit();
    }
    if (_pauseRequested) {
      _publishFromCurrent(status: MilaRunStatus.paused, message: 'Paused');
      final gate = Completer<void>();
      _resumeGate = gate;
      await gate.future;
      if (_stopRequested) throw const _StopRun();
      if (_maxRuntimeMs > 0 &&
          (_stopwatch?.elapsedMilliseconds ?? 0) >= _maxRuntimeMs) {
        throw const _RuntimeLimit();
      }
      _publishFromCurrent(status: MilaRunStatus.running, message: 'Resumed');
    }
  }

  void _incrementAttempt(MilaStep step) {
    final total = (_snapshot?.completedActions ?? 0) +
        (_snapshot?.failedActions ?? 0);
    if (_maxActionAttempts > 0 && total >= _maxActionAttempts) {
      throw const _RuntimeLimit();
    }
    _update(currentStepId: step.id, message: step.label);
  }

  void _update({
    MilaRunStatus? status,
    int? completedActions,
    int? failedActions,
    int? retryCount,
    String? currentStepId,
    String? message,
  }) {
    final old = _snapshot;
    if (old == null) return;
    _publish(
      MilaRunSnapshot(
        taskId: old.taskId,
        taskName: old.taskName,
        status: status ?? old.status,
        startedAt: old.startedAt,
        finishedAt: old.finishedAt,
        completedActions: completedActions ?? old.completedActions,
        failedActions: failedActions ?? old.failedActions,
        retryCount: retryCount ?? old.retryCount,
        currentStepId: currentStepId ?? old.currentStepId,
        message: message ?? old.message,
      ),
    );
  }

  void _publishFromCurrent({
    required MilaRunStatus status,
    required String message,
  }) {
    _update(status: status, message: message);
  }

  void _publish(MilaRunSnapshot value) {
    _snapshot = value;
    _onUpdate?.call(value);
  }

  void _finish(
    MilaTask task,
    MilaRunStatus status,
    String message,
    DateTime startedAt,
  ) {
    _stopwatch?.stop();
    _update(status: status, message: message);
    final current = _snapshot;
    if (current == null) return;
    _publish(
      MilaRunSnapshot(
        taskId: task.id,
        taskName: task.name,
        status: status,
        startedAt: startedAt,
        finishedAt: DateTime.now(),
        completedActions: current.completedActions,
        failedActions: current.failedActions,
        retryCount: current.retryCount,
        currentStepId: current.currentStepId,
        message: message,
      ),
    );
  }

  int _bounded(
    dynamic value, {
    required int min,
    required int max,
    int fallback = 0,
  }) {
    final parsed = value is num
        ? value.toInt()
        : int.tryParse(value?.toString() ?? '');
    return (parsed ?? fallback).clamp(min, max).toInt();
  }

  String _text(dynamic value) => value == null ? '' : value.toString();

  String _safeMessage(Object error) {
    final value = error.toString().trim();
    return value.isEmpty ? 'The action could not be completed' : value;
  }
}

class _SequenceOutcome {
  const _SequenceOutcome.success()
      : fatal = false,
        message = '',
        jumpTarget = null,
        breakLoop = false,
        continueLoop = false;

  const _SequenceOutcome.fatal(this.message)
      : fatal = true,
        jumpTarget = null,
        breakLoop = false,
        continueLoop = false;

  const _SequenceOutcome.jump(String target)
      : fatal = false,
        message = '',
        jumpTarget = target,
        breakLoop = false,
        continueLoop = false;

  const _SequenceOutcome.breaking()
      : fatal = false,
        message = '',
        jumpTarget = null,
        breakLoop = true,
        continueLoop = false;

  const _SequenceOutcome.continuing()
      : fatal = false,
        message = '',
        jumpTarget = null,
        breakLoop = false,
        continueLoop = true;

  final bool fatal;
  final String message;
  final String? jumpTarget;
  final bool breakLoop;
  final bool continueLoop;
}

class _StopRun implements Exception {
  const _StopRun();
}

class _RuntimeLimit implements Exception {
  const _RuntimeLimit();
}
