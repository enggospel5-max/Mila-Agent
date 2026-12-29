import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/mila_step_executor.dart';
import 'package:mila_flutter_module/task_models.dart';

void main() {
  test('local image waits default to three scans per second', () {
    final step = MilaStep(type: 'wait_image');
    expect(milaScreenPollIntervalMs(step), 333);
  });

  test('remote AI waits default to one request per second', () {
    final step = MilaStep(type: 'ai_wait_for');
    expect(milaScreenPollIntervalMs(step), 1000);
    expect(
      milaScreenPollIntervalMs(MilaStep(type: 'ai_wait_until_gone')),
      1000,
    );
  });

  test('AI waits cannot exceed two remote requests per second', () {
    final fastLegacyStep = MilaStep(
      type: 'ai_wait_for',
      fields: <String, dynamic>{'poll_ms': 250},
    );
    expect(milaScreenPollIntervalMs(fastLegacyStep), 500);
  });

  test('configured AI scan rate and maximum delay are respected', () {
    expect(
      milaScreenPollIntervalMs(MilaStep(
        type: 'ai_wait_for',
        fields: <String, dynamic>{'poll_ms': 5000},
      )),
      5000,
    );
    expect(
      milaScreenPollIntervalMs(MilaStep(
        type: 'ai_wait_for',
        fields: <String, dynamic>{'poll_ms': 9000},
      )),
      5000,
    );
  });

  test('non-visual waits keep their existing default interval', () {
    expect(
      milaScreenPollIntervalMs(MilaStep(type: 'wait_text')),
      250,
    );
  });
}
