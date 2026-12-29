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

    test('AI tap-all is blocked without explicit screenshot consent', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{'steps': <dynamic>[
          <String, dynamic>{'type': 'ai_find_tap_all', 'ai_prompt': 'the heart icons', 'allow_ai_screen_upload': false, 'enabled': true},
        ]},
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );
      expect(report.canRun, isFalse);
      expect(report.requiresScreenCapture, isTrue);
      expect(report.blockers.any((issue) => issue.code == 'ai_screen_consent'), isTrue);
    });

    test('AI double tap and long press share the same explicit consent gate', () {
      for (final type in <String>['ai_find_double_tap', 'ai_find_long_press']) {
        final blocked = TaskPreflight.inspect(
          <String, dynamic>{
            'steps': <dynamic>[
              <String, dynamic>{
                'type': type,
                'ai_prompt': 'the selected control',
                'allow_ai_screen_upload': false,
                'enabled': true,
              },
            ],
          },
          accessibilityEnabled: true,
          notificationListenerEnabled: true,
        );
        expect(blocked.canRun, isFalse, reason: type);
        expect(blocked.requiresScreenCapture, isTrue, reason: type);
        expect(
          blocked.blockers.any((issue) => issue.code == 'ai_screen_consent'),
          isTrue,
          reason: type,
        );

        final approved = TaskPreflight.inspect(
          <String, dynamic>{
            'steps': <dynamic>[
              <String, dynamic>{
                'type': type,
                'ai_prompt': 'the selected control',
                'allow_ai_screen_upload': true,
                'enabled': true,
              },
            ],
          },
          accessibilityEnabled: true,
          notificationListenerEnabled: true,
        );
        expect(approved.canRun, isTrue, reason: type);
      }
    });

    test('AI scroll up and down require explicit screen-sharing consent', () {
      for (final type in <String>['ai_find_scroll_down', 'ai_find_scroll_up']) {
        final blocked = TaskPreflight.inspect(
          <String, dynamic>{
            'steps': <dynamic>[
              <String, dynamic>{
                'type': type,
                'ai_prompt': 'the message list',
                'allow_ai_screen_upload': false,
                'enabled': true,
              },
            ],
          },
          accessibilityEnabled: true,
          notificationListenerEnabled: true,
        );
        expect(blocked.canRun, isFalse, reason: type);
        expect(blocked.requiresScreenCapture, isTrue, reason: type);
        expect(
          blocked.blockers.any((issue) => issue.code == 'ai_screen_consent'),
          isTrue,
          reason: type,
        );

        final approved = TaskPreflight.inspect(
          <String, dynamic>{
            'steps': <dynamic>[
              <String, dynamic>{
                'type': type,
                'ai_prompt': 'the message list',
                'allow_ai_screen_upload': true,
                'enabled': true,
              },
            ],
          },
          accessibilityEnabled: true,
          notificationListenerEnabled: true,
        );
        expect(approved.canRun, isTrue, reason: type);
      }
    });

    test('AI waits require explicit screenshot consent and screen access', () {
      final consentMissing = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'ai_wait_for', 'ai_prompt': 'the Continue button', 'allow_ai_screen_upload': false, 'enabled': true},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );
      expect(consentMissing.canRun, isFalse);
      expect(consentMissing.blockers.any((issue) => issue.code == 'ai_screen_consent'), isTrue);
      expect(consentMissing.requiresScreenCapture, isTrue);

      final consentGiven = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'ai_wait_until_gone', 'ai_prompt': 'the loading spinner', 'allow_ai_screen_upload': true, 'enabled': true},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );
      expect(consentGiven.canRun, isTrue);
      expect(consentGiven.requiresScreenCapture, isTrue);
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

    test('AI screen actions require a prompt, screenshot consent and screen capture', () {
      final missingConsent = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'ai_screen_check',
              'ai_prompt': 'Is the order confirmed?',
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );
      expect(missingConsent.canRun, isFalse);
      expect(
        missingConsent.blockers.any((issue) => issue.code == 'ai_screen_consent'),
        isTrue,
      );
      expect(missingConsent.requiresScreenCapture, isTrue);

      final approved = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'ai_read_value',
              'ai_prompt': 'Read the order number',
              'var_name': 'order_number',
              'allow_ai_screen_upload': true,
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );
      expect(approved.canRun, isTrue);
      expect(approved.requiresScreenCapture, isTrue);
    });

    test('image, colour and text appearance or disappearance waits need targets', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'wait_image'},
            <String, dynamic>{'type': 'wait_color_gone'},
            <String, dynamic>{'type': 'wait_text_gone'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );
      expect(report.canRun, isFalse);
      expect(report.blockers.where((issue) => issue.code == 'missing_target').length, 3);
      expect(report.requiresScreenCapture, isTrue);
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

    test('accepts a Jump whose destination is another ordered step', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'id': 'first', 'type': 'tap', 'target': 'Open'},
            <String, dynamic>{'id': 'jump', 'type': 'jump', 'target': '2'},
            <String, dynamic>{'id': 'next', 'type': 'tap', 'target': 'Continue'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isTrue);
    });

    test('blocks a Jump destination that no longer exists', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'tap', 'target': 'Open'},
            <String, dynamic>{'type': 'jump', 'target': '12'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(
        report.blockers.any((issue) => issue.code == 'invalid_jump_destination'),
        isTrue,
      );
    });

    test('blocks a success or failure route that points outside its ordered list', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'tap',
              'target': 'Continue',
              'success_to_step': 'step-missing',
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(
        report.blockers.any((issue) => issue.code == 'invalid_step_route'),
        isTrue,
      );
    });

    test('accepts Break inside an inline Repeat action group', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'id': 'repeat',
              'type': 'loop',
              'count': 3,
              'microtask_steps': <dynamic>[
                <String, dynamic>{'id': 'tap', 'type': 'tap', 'target': 'Continue'},
                <String, dynamic>{'id': 'break', 'type': 'break_loop'},
              ],
            },
            <String, dynamic>{'type': 'back'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isTrue);
    });

    test('blocks an unmatched End repeat and a Repeat without an end marker', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'loop_end'},
            <String, dynamic>{'id': 'repeat', 'type': 'loop'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(
        report.blockers.any((issue) => issue.code == 'unmatched_loop_end'),
        isTrue,
      );
      expect(
        report.blockers.any((issue) => issue.code == 'missing_loop_end'),
        isTrue,
      );
    });

    test('blocks a loop control action outside any Repeat', () {
      final report = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'break_loop'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
      );

      expect(report.canRun, isFalse);
      expect(
        report.blockers.any((issue) => issue.code == 'loop_control_outside_repeat'),
        isTrue,
      );
    });

    test('requires a saved automation for Run another automation', () {
      final missing = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{'type': 'run_subtask'},
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
        availableTaskIds: <String>{'child'},
      );
      expect(missing.canRun, isFalse);

      final removed = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'run_subtask',
              'task_id': 'deleted-task',
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
        availableTaskIds: <String>{'child'},
      );
      expect(removed.canRun, isFalse);
      expect(removed.blockers.any((issue) => issue.code == 'missing_target'), isTrue);

      final valid = TaskPreflight.inspect(
        <String, dynamic>{
          'steps': <dynamic>[
            <String, dynamic>{
              'type': 'run_subtask',
              'task_id': 'child',
            },
          ],
        },
        accessibilityEnabled: true,
        notificationListenerEnabled: true,
        availableTaskIds: <String>{'child'},
      );
      expect(valid.canRun, isTrue);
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

