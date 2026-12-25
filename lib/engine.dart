import 'dart:async';

import 'bridge.dart';
import 'models.dart';

class StepExecution {
  const StepExecution(this.success, this.message);
  final bool success;
  final String message;
}

abstract interface class AutomationPort {
  Future<StepExecution> execute(AutomationStep step);
}

class AndroidAutomationPort implements AutomationPort {
  @override
  Future<StepExecution> execute(AutomationStep step) async {
    switch (step.kind) {
      case StepKind.delay:
        final ms = (step.settings['durationMs'] as num?)?.toInt() ?? 500;
        await Future<void>.delayed(Duration(milliseconds: ms.clamp(0, 3600000).toInt()));
        return const StepExecution(true, 'Wait completed');

      case StepKind.tap:
      case StepKind.doubleTap:
      case StepKind.longPress:
      case StepKind.scroll:
        final target = step.target;
        if (target == null) { return const StepExecution(false, 'Pick a target first'); }
        final action = switch (step.kind) {
          StepKind.tap => 'click',
          StepKind.doubleTap => 'doubleClick',
          StepKind.longPress => 'longClick',
          StepKind.scroll => 'scrollForward',
          _ => 'click',
        };
        final result = await MilaBridge.performNodeAction(
          target.nodePath,
          action,
          bounds: target.bounds,
          target: target,
        );
        return StepExecution(
          result,
          result ? 'Action completed' : 'Selected item is no longer available',
        );

      case StepKind.swipe:
      case StepKind.drag:
        final target = step.target;
        if (target == null) { return const StepExecution(false, 'Pick a swipe area first'); }
        final rect = target.bounds;
        final direction = step.settings['direction'] as String? ?? 'up';
        final centerX = (rect.left + rect.right) / 2;
        final centerY = (rect.top + rect.bottom) / 2;
        final offsetX = (rect.right - rect.left) * .55;
        final offsetY = (rect.bottom - rect.top) * .55;
        final end = switch (direction) {
          'down' => <double>[centerX, (centerY + offsetY).clamp(0.0, 1.0).toDouble()],
          'left' => <double>[(centerX - offsetX).clamp(0.0, 1.0).toDouble(), centerY],
          'right' => <double>[(centerX + offsetX).clamp(0.0, 1.0).toDouble(), centerY],
          _ => <double>[centerX, (centerY - offsetY).clamp(0.0, 1.0).toDouble()],
        };
        final result = await MilaBridge.dispatchGesture(
          start: [centerX, centerY],
          end: end,
          durationMs: (step.settings['durationMs'] as num?)?.toInt() ?? 300,
        );
        return StepExecution(result, result ? 'Gesture completed' : 'Gesture was blocked');

      case StepKind.findText:
      case StepKind.waitForText:
        final expected = (step.settings['text'] as String? ?? '').trim();
        if (expected.isEmpty) { return const StepExecution(false, 'Choose the text to find'); }
        final deadline = DateTime.now().add(Duration(milliseconds: step.timeoutMs));
        do {
          final nodes = await MilaBridge.getVisibleNodes();
          final found = nodes.any((node) {
            final value = '${node['text'] ?? ''} ${node['description'] ?? ''}'.toLowerCase();
            return value.contains(expected.toLowerCase());
          });
          if (found) { return const StepExecution(true, 'Text found'); }
          if (step.kind == StepKind.findText) { break; }
          await Future<void>.delayed(const Duration(milliseconds: 300));
        } while (DateTime.now().isBefore(deadline));
        return StepExecution(false, 'Could not find "$expected"');

      case StepKind.typeText:
      case StepKind.paste:
        final target = step.target;
        if (target == null) { return const StepExecution(false, 'Pick a text field first'); }
        final text = step.settings['text'] as String? ?? '';
        if (text.isEmpty) { return const StepExecution(false, 'Enter the text to type'); }
        final result = await MilaBridge.performNodeAction(
          target.nodePath,
          'setText',
          text: text,
          bounds: target.bounds,
          target: target,
        );
        return StepExecution(result, result ? 'Text entered' : 'Text field is unavailable');

      case StepKind.back:
        final result = await MilaBridge.globalAction('back');
        return StepExecution(result, result ? 'Back' : 'Back action was blocked');

      case StepKind.home:
        final result = await MilaBridge.globalAction('home');
        return StepExecution(result, result ? 'Home' : 'Home action was blocked');

      case StepKind.launchApp:
        final packageName = step.settings['packageName'] as String? ?? '';
        if (packageName.isEmpty) { return const StepExecution(false, 'Choose an app first'); }
        try {
          await MilaBridge.launchApp(packageName);
          return const StepExecution(true, 'App opened');
        } catch (_) {
          return const StepExecution(false, 'Could not open the selected app');
        }

      case StepKind.findImage:
      case StepKind.findColour:
      case StepKind.repeat:
      case StepKind.condition:
      case StepKind.networkCheck:
      case StepKind.soundCheck:
      case StepKind.speechCheck:
      case StepKind.barcode:
        return StepExecution(false, '${step.kind.label} is not connected yet');
    }
  }
}

typedef StepProgress = void Function(AutomationStep step, int index, String status);

class AutomationEngine {
  AutomationEngine({
    AutomationPort? port,
    this.maxStepTransitions = 10000,
  }) : _port = port ?? AndroidAutomationPort();

  final AutomationPort _port;
  final int maxStepTransitions;
  bool _pauseRequested = false;
  bool _stopRequested = false;
  Completer<void>? _resumeSignal;

  void pause() {
    _pauseRequested = true;
    _resumeSignal ??= Completer<void>();
  }

  void resume() {
    _pauseRequested = false;
    final signal = _resumeSignal;
    _resumeSignal = null;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  void stop() {
    _stopRequested = true;
    resume();
  }

  Future<void> _waitWhilePaused() async {
    while (_pauseRequested && !_stopRequested) {
      _resumeSignal ??= Completer<void>();
      await _resumeSignal!.future;
    }
  }

  Future<bool> _interruptibleDelay(Duration duration) async {
    var remaining = duration.inMilliseconds.clamp(0, 3600000).toInt();
    while (remaining > 0) {
      await _waitWhilePaused();
      if (_stopRequested) { return false; }
      final slice = remaining > 80 ? 80 : remaining.toInt();
      await Future<void>.delayed(Duration(milliseconds: slice));
      remaining -= slice;
    }
    return !_stopRequested;
  }

  Future<StepExecution> _executeStep(AutomationStep step) async {
    if (step.kind == StepKind.delay) {
      final ms = (step.settings['durationMs'] as num?)?.toInt() ?? 500;
      final completed = await _interruptibleDelay(Duration(milliseconds: ms));
      return StepExecution(completed, completed ? 'Wait completed' : 'Stopped by user');
    }
    return _port.execute(step);
  }

  Future<RunRecord> run(AutomationTask task, {StepProgress? onProgress}) async {
    _pauseRequested = false;
    _stopRequested = false;
    final startedAt = DateTime.now();
    final results = <String, String>{};
    var retriesUsed = 0;
    var index = 0;
    var transitions = 0;
    var status = 'completed';
    String? message;
    final indexById = <String, int>{
      for (var i = 0; i < task.steps.length; i++) task.steps[i].id: i,
    };

    while (index < task.steps.length) {
      transitions++;
      if (transitions > maxStepTransitions) {
        status = 'failed';
        message = 'Task stopped because a step jump created an endless loop';
        break;
      }
      await _waitWhilePaused();
      if (_stopRequested) {
        status = 'stopped';
        message = 'Stopped by user';
        break;
      }

      final step = task.steps[index];
      if (!step.enabled) {
        results[step.id] = 'skipped';
        onProgress?.call(step, index, 'skipped');
        index++;
        continue;
      }

      var attempt = 0;
      StepExecution execution = const StepExecution(false, 'Not run');
      while (attempt <= step.retryCount) {
        await _waitWhilePaused();
        if (_stopRequested) { break; }
        onProgress?.call(step, index, attempt == 0 ? 'running' : 'retrying');
        execution = await _executeStep(step);
        if (execution.success) { break; }
        if (attempt < step.retryCount && !_stopRequested) {
          attempt++;
          retriesUsed++;
          final waited = await _interruptibleDelay(
            Duration(milliseconds: step.retryDelayMs.clamp(0, 60000).toInt()),
          );
          if (!waited) { break; }
        } else {
          break;
        }
      }

      if (_stopRequested) {
        status = 'stopped';
        message = 'Stopped by user';
        break;
      }

      results[step.id] = execution.success ? 'success' : 'failed';
      onProgress?.call(step, index, execution.success ? 'success' : 'failed');

      final jumpId = execution.success ? step.onSuccessId : step.onFailureId;
      if (jumpId != null && indexById.containsKey(jumpId)) {
        index = indexById[jumpId]!;
      } else if (!execution.success) {
        status = 'failed';
        message = execution.message;
        break;
      } else {
        index++;
      }
    }

    return RunRecord(
      id: createId(),
      taskId: task.id,
      taskName: task.name,
      startedAt: startedAt,
      finishedAt: DateTime.now(),
      status: status,
      stepResults: results,
      message: message,
      retryCount: retriesUsed,
    );
  }
}
