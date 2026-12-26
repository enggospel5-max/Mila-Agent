import 'package:flutter_test/flutter_test.dart';
import 'package:mila_flutter_module/task_preflight.dart';

void main() {
  group('TaskPreflight', () {
    test('blocks an empty task', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{'steps': <dynamic>[]},
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.single.code, 'empty_task');
      expect(report.stepsChecked, 0);
    });

    test('blocks a target action when no target was selected', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'tap', 'enabled': true},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.single.code, 'missing_target');
      expect(report.blockers.single.stepIndex, 0);
    });

    test('accepts a selected coordinate target in numeric or serialized form', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'tap', 'x': '120.5', 'y': 220, 'enabled': true},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isTrue);
      expect(report.stepsChecked, 1);
    });

    test('identifies screen capture before image recognition', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'if_image',
              'image_uri': 'mila://assets/inbox.png',
              'enabled': true,
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isTrue);
      expect(report.requiresScreenCapture, isTrue);
    });

    test('blocks actions when Accessibility is not enabled', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'delay', 'duration_ms': 1000, 'enabled': true},
          ],
        },
        accessibilityEnabled: false,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.first.code, 'accessibility_access');
    });

    test('blocks notification waits without notification access', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'wait_notification', 'timeout_ms': 10000},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: false,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.single.code, 'notification_access');
    });

    test('checks nested success sequences', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'delay',
              'duration_ms': 1000,
              'on_success_actions': <dynamic>[
                <String, dynamic>{'type': 'tap', 'enabled': true},
              ],
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.single.code, 'missing_target');
      expect(report.blockers.single.stepName, 'tap');
    });

    test('checks task-level success and failure follow-up actions', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'delay', 'duration_ms': 100},
          ],
          'on_task_success_actions': <dynamic>[
            <String, dynamic>{'type': 'tap', 'enabled': true},
          ],
          'on_task_failure_actions': <dynamic>[
            <String, dynamic>{
              'type': 'if_image',
              'image_uri': 'mila://assets/error.png',
              'enabled': true,
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.any((issue) => issue.stepName == 'tap'), isTrue);
      expect(report.requiresScreenCapture, isTrue);
    });

    test('ignores disabled and preview-only actions', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'tap', 'enabled': false},
            <String, dynamic>{'type': 'tap', 'preview_only': true},
            <String, dynamic>{'type': 'delay', 'duration_ms': 100},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isTrue);
      expect(report.stepsChecked, 1);
    });

    test('conditional text, image and colour branches require screen access', () {
      for (final type in <String>['text', 'image', 'color']) {
        final targetField = type == 'image'
            ? <String, dynamic>{'image_uri': 'mila://target'}
            : type == 'color'
                ? <String, dynamic>{'color': '#112233'}
                : <String, dynamic>{'target': 'Continue'};
        final report = TaskPreflight.inspect(
          <String, dynamic>{
            'steps': <dynamic>[
              <String, dynamic>{
                'type': 'conditional_branch_group',
                'branches': <dynamic>[
                  <String, dynamic>{
                    'type': type,
                    ...targetField,
                    'actions': <dynamic>[
                      <String, dynamic>{'type': 'delay', 'duration_ms': 10},
                    ],
                  },
                ],
              },
            ],
          },
          accessibilityEnabled: true,
          notificationListenerEnabled: true,
        );

        expect(report.canRun, isTrue, reason: type);
        expect(report.requiresScreenCapture, isTrue, reason: type);
      }
    });

    test('blocks a conditional branch with no target', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'conditional_branch_group',
              'branches': <dynamic>[
                <String, dynamic>{
                  'type': 'text',
                  'target': '',
                  'actions': <dynamic>[
                    <String, dynamic>{'type': 'delay', 'duration_ms': 10},
                  ],
                },
              ],
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(
        report.blockers.any((issue) => issue.code == 'missing_condition_target'),
        isTrue,
      );
    });

    test('blocks a conditional branch with no Then actions', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'conditional_branch_group',
              'branches': <dynamic>[
                <String, dynamic>{
                  'type': 'button',
                  'target': 'Continue',
                  'actions': <dynamic>[],
                },
              ],
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(
        report.blockers.any((issue) => issue.code == 'empty_condition_actions'),
        isTrue,
      );
    });

    test('blocks imported actions that need review', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'reference_unsupported',
              'reference_warning': 'Reference payload has no destination',
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(report.blockers.single.code, 'unsupported_import');
    });
  });
}

