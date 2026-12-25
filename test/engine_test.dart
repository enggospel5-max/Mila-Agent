import 'package:flutter_test/flutter_test.dart';
import 'package:mila_agent/engine.dart';
import 'package:mila_agent/models.dart';

class _QueuePort implements AutomationPort {
  _QueuePort(this.responses);
  final List<bool> responses;
  int calls = 0;

  @override
  Future<StepExecution> execute(AutomationStep step) async {
    final success = responses[calls.clamp(0, responses.length - 1).toInt()];
    calls++;
    return StepExecution(success, success ? 'ok' : 'failed');
  }
}

void main() {
  group('AutomationEngine', () {
    test('records completed and skipped steps', () async {
      final first = AutomationStep(kind: StepKind.tap);
      final disabled = AutomationStep(kind: StepKind.tap, enabled: false);
      final port = _QueuePort([true]);
      final task = AutomationTask(name: 'Test', steps: [first, disabled]);

      final record = await AutomationEngine(port: port).run(task);

      expect(record.status, 'completed');
      expect(record.stepResults[first.id], 'success');
      expect(record.stepResults[disabled.id], 'skipped');
      expect(port.calls, 1);
    });

    test('retries a failed step before moving on', () async {
      final step = AutomationStep(kind: StepKind.tap, retryCount: 2, retryDelayMs: 0);
      final port = _QueuePort([false, false, true]);
      final record = await AutomationEngine(port: port).run(
        AutomationTask(name: 'Retry', steps: [step]),
      );

      expect(record.status, 'completed');
      expect(record.retryCount, 2);
      expect(port.calls, 3);
    });

    test('follows configured failure destination', () async {
      final first = AutomationStep(kind: StepKind.tap);
      final second = AutomationStep(kind: StepKind.back);
      first.onFailureId = second.id;
      final port = _QueuePort([false, true]);
      final record = await AutomationEngine(port: port).run(
        AutomationTask(name: 'Jump', steps: [first, second]),
      );

      expect(record.status, 'completed');
      expect(record.stepResults[first.id], 'failed');
      expect(record.stepResults[second.id], 'success');
    });

    test('stops after step failure without a failure destination', () async {
      final step = AutomationStep(kind: StepKind.tap);
      final record = await AutomationEngine(port: _QueuePort([false])).run(
        AutomationTask(name: 'Failure', steps: [step]),
      );
      expect(record.status, 'failed');
      expect(record.stepResults[step.id], 'failed');
    });

    test('Stop interrupts a long wait', () async {
      final engine = AutomationEngine();
      final future = engine.run(AutomationTask(
        name: 'Wait then stop',
        steps: [
          AutomationStep(
            kind: StepKind.delay,
            settings: {'durationMs': 10000},
          ),
        ],
      ));
      await Future<void>.delayed(const Duration(milliseconds: 150));
      engine.stop();
      final record = await future;
      expect(record.status, 'stopped');
    });

    test('guards against endless step-jump loops', () async {
      final step = AutomationStep(kind: StepKind.tap);
      step.onSuccessId = step.id;
      final engine = AutomationEngine(
        port: _QueuePort([true]),
        maxStepTransitions: 3,
      );
      final record = await engine.run(
        AutomationTask(name: 'Loop', steps: [step]),
      );
      expect(record.status, 'failed');
      expect(record.message, contains('endless loop'));
    });
  });
}
