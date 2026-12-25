import 'package:flutter_test/flutter_test.dart';
import 'package:mila_agent/models.dart';

void main() {
  group('automation model serialization', () {
    test('round-trips a task with a semantic target', () {
      final task = AutomationTask(
        id: 'task-1',
        name: 'Open inbox',
        favorite: true,
        steps: [
          AutomationStep(
            id: 'step-1',
            kind: StepKind.tap,
            target: const TargetRef(
              label: 'Inbox',
              packageName: 'com.example.mail',
              bounds: TargetRect(left: .1, top: .2, right: .4, bottom: .5),
              text: 'Inbox',
              viewId: 'com.example.mail:id/inbox',
              role: 'android.widget.Button',
              nodePath: [0, 2, 1],
            ),
            retryCount: 2,
          ),
        ],
      );

      final restored = AutomationTask.fromJson(task.toJson());

      expect(restored.id, 'task-1');
      expect(restored.name, 'Open inbox');
      expect(restored.favorite, isTrue);
      expect(restored.steps.single.kind, StepKind.tap);
      expect(restored.steps.single.target?.text, 'Inbox');
      expect(restored.steps.single.target?.nodePath, [0, 2, 1]);
      expect(restored.steps.single.retryCount, 2);
    });

    test('unknown step kinds safely fall back to tap', () {
      final step = AutomationStep.fromJson({
        'id': 'step-unknown',
        'kind': 'futureStep',
      });
      expect(step.kind, StepKind.tap);
    });

    test('visual target bounds remain normalized in serialization', () {
      const target = TargetRef(
        label: 'Selected area',
        packageName: '',
        bounds: TargetRect(left: .2, top: .1, right: .8, bottom: .9),
        isVisual: true,
      );
      final restored = TargetRef.fromJson(target.toJson());
      expect(restored.isVisual, isTrue);
      expect(restored.bounds.left, .2);
      expect(restored.bounds.bottom, .9);
    });
  });
}
