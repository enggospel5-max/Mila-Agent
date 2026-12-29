class TaskPreflightIssue {
  const TaskPreflightIssue({
    required this.code,
    required this.message,
    required this.stepName,
    required this.stepIndex,
    required this.blocking,
  });

  final String code;
  final String message;
  final String stepName;
  final int? stepIndex;
  final bool blocking;
}

class TaskPreflightReport {
  const TaskPreflightReport({
    required this.issues,
    required this.stepsChecked,
    required this.requiresScreenCapture,
  });

  final List<TaskPreflightIssue> issues;
  final int stepsChecked;
  final bool requiresScreenCapture;

  bool get canRun => !issues.any((issue) => issue.blocking);
  bool get hasWarnings => issues.any((issue) => !issue.blocking);
  List<TaskPreflightIssue> get blockers =>
      issues.where((issue) => issue.blocking).toList(growable: false);
  List<TaskPreflightIssue> get warnings =>
      issues.where((issue) => !issue.blocking).toList(growable: false);
}

class TaskPreflight {
  TaskPreflight._();

  static const Set<String> _coordinateTapTypes = <String>{
    'tap', 'double_tap', 'multi_tap', 'long_press', 'repeat_click',
    'random_tap',
  };

  static const Set<String> _coordinateGestureTypes = <String>{
    'swipe', 'scroll', 'area_click',
  };

  static const Set<String> _textTargetTypes = <String>{
    'tap_text', 'if_text', 'wait_text', 'wait_text_gone', 'if_ocr_text', 'tap_ocr_text',
  };

  static const Set<String> _aiScreenTypes = <String>{
    'ai_screen_check',
    'ai_read_value',
    'ai_find_tap',
    'ai_find_double_tap',
    'ai_find_long_press',
    'ai_find_scroll_down',
    'ai_find_scroll_up',
    'ai_find_tap_all',
    'ai_wait_for',
    'ai_wait_until_gone',
  };

  static const Set<String> _imageWaitTypes = <String>{
    'wait_image', 'wait_image_gone',
  };

  static const Set<String> _colorWaitTypes = <String>{
    'wait_color', 'wait_color_gone',
  };

  static const Set<String> _buttonTargetTypes = <String>{
    'tap_button', 'if_button', 'wait_button',
  };
  static const Set<String> _eventWaitTypes = <String>{
    'wait_ui_change',
  };

  static const Set<String> _nodeTargetTypes = <String>{
    'focus_node', 'clear_focus_node', 'select_node', 'copy_node_text',
    'scroll_node_forward', 'scroll_node_backward', 'expand_node',
    'collapse_node', 'show_node', 'set_node_progress', 'long_click_node',
    'set_node_text', 'set_node_checked', 'if_node_checked',
    'if_node_enabled', 'if_node_selected',
  };

  static const Set<String> _visualCaptureTypes = <String>{
    'scan_text',
  };

  static TaskPreflightReport inspect(
    Map<String, dynamic> task, {
    required bool accessibilityEnabled,
    required bool notificationListenerEnabled,
    Set<String>? availableTaskIds,
  }) {
    final issues = <TaskPreflightIssue>[];
    final taskSteps = task['steps'];
    final rootSteps = taskSteps is List ? taskSteps : const <dynamic>[];
    var checked = 0;
    var capture = false;

    if (rootSteps.isEmpty) {
      issues.add(const TaskPreflightIssue(
        code: 'empty_task',
        message: 'Add at least one action before running this automation.',
        stepName: 'Automation',
        stepIndex: null,
        blocking: true,
      ));
    }

    void addIssue({
      required String code,
      required String message,
      required String name,
      required int? index,
      required bool blocking,
    }) {
      issues.add(TaskPreflightIssue(
        code: code,
        message: message,
        stepName: name,
        stepIndex: index,
        blocking: blocking,
      ));
    }

    String value(Map<String, dynamic> step, String key) =>
        (step[key] ?? '').toString().trim();

    bool isNumber(dynamic item) {
      if (item is num) return true;
      final text = item?.toString().trim() ?? '';
      return text.isNotEmpty && num.tryParse(text) != null;
    }

    bool hasCoordinatePair(Map<String, dynamic> step) {
      return isNumber(step['x']) &&
          isNumber(step['y']) &&
          isNumber(step['x2']) &&
          isNumber(step['y2']);
    }

    bool hasNodeIdentity(Map<String, dynamic> step) {
      return value(step, 'target').isNotEmpty ||
          value(step, 'view_id').isNotEmpty ||
          value(step, 'description').isNotEmpty;
    }

    bool targetIsReady(String type, Map<String, dynamic> step) {
      if (step['needs_target'] == true) return false;
      if (type == 'reference_unsupported') return false;
      if (type == 'run_subtask') {
        final taskId = value(step, 'task_id').isNotEmpty
            ? value(step, 'task_id')
            : value(step, 'target');
        if (taskId.isEmpty) return false;
        if (availableTaskIds != null && !availableTaskIds.contains(taskId)) {
          return false;
        }
        return true;
      }
      if (type == 'multi_tap') {
        return (step['points'] is List && (step['points'] as List).isNotEmpty) ||
            hasNodeIdentity(step) ||
            (isNumber(step['x']) && isNumber(step['y']));
      }
      if (_coordinateTapTypes.contains(type)) {
        return hasNodeIdentity(step) ||
            (isNumber(step['x']) && isNumber(step['y']));
      }
      if (_coordinateGestureTypes.contains(type)) {
        if (type == 'scroll') {
          return hasNodeIdentity(step) ||
              (isNumber(step['x']) && isNumber(step['y']));
        }
        return hasCoordinatePair(step);
      }
      if (type == 'multi_swipe') {
        return step['fingers'] is List && (step['fingers'] as List).isNotEmpty;
      }
      if (_aiScreenTypes.contains(type)) {
        return value(step, 'ai_prompt').isNotEmpty &&
            (type != 'ai_read_value' || value(step, 'var_name').isNotEmpty);
      }
      if (_imageWaitTypes.contains(type) || type == 'if_image' || type == 'tap_image') {
        return value(step, 'image_uri').isNotEmpty || value(step, 'asset_id').isNotEmpty;
      }
      if (_colorWaitTypes.contains(type) || type == 'if_color' || type == 'tap_color') {
        return value(step, 'color').isNotEmpty ||
            value(step, 'asset_id').isNotEmpty ||
            value(step, 'target').isNotEmpty;
      }
      if (_textTargetTypes.contains(type)) {
        return value(step, 'target').isNotEmpty;
      }
      if (_buttonTargetTypes.contains(type) || _nodeTargetTypes.contains(type)) {
        return hasNodeIdentity(step) ||
            (isNumber(step['x']) && isNumber(step['y']));
      }
      if (type == 'if_color' || type == 'tap_color') {
        return value(step, 'color').isNotEmpty ||
            value(step, 'asset_id').isNotEmpty ||
            value(step, 'target').isNotEmpty;
      }
      if (type == 'if_image' || type == 'tap_image') {
        return value(step, 'image_uri').isNotEmpty ||
            value(step, 'asset_id').isNotEmpty;
      }
      return true;
    }

    void walk(
      List<dynamic> steps, {
      required int depth,
      int parentLoopDepth = 0,
    }) {
      if (depth > 12) {
        addIssue(
          code: 'sequence_depth',
          message: 'This automation contains a nested action sequence that is too deep.',
          name: 'Nested actions',
          index: null,
          blocking: true,
        );
        return;
      }
      final stepIds = <String>{
        for (final raw in steps.whereType<Map>())
          if ((raw['id'] ?? '').toString().trim().isNotEmpty)
            (raw['id'] ?? '').toString().trim(),
      };
      final loopStarts = <int>[];
      final loopDepthAtIndex = List<int>.filled(steps.length, parentLoopDepth);

      bool destinationExists(String destination) {
        final clean = destination.trim();
        if (clean.isEmpty) return false;
        if (stepIds.contains(clean)) return true;
        final numeric = int.tryParse(clean);
        return numeric != null && numeric >= 0 && numeric < steps.length;
      }

      for (var index = 0; index < steps.length; index++) {
        final candidate = steps[index];
        loopDepthAtIndex[index] = parentLoopDepth + loopStarts.length;
        if (candidate is! Map || candidate['enabled'] == false) continue;
        final candidateStep = Map<String, dynamic>.from(candidate);
        final candidateType = value(candidateStep, 'type');
        if (candidateType == 'loop') {
          final inlineBody = candidateStep['microtask_steps'];
          if (inlineBody is List && inlineBody.isNotEmpty) continue;
          loopStarts.add(index);
        } else if (candidateType == 'loop_end') {
          if (loopStarts.isEmpty) {
            addIssue(
              code: 'unmatched_loop_end',
              message: 'This End repeat has no matching Repeat above it.',
              name: value(candidateStep, 'label').isEmpty ? 'End repeat' : value(candidateStep, 'label'),
              index: index,
              blocking: true,
            );
          } else {
            loopStarts.removeLast();
          }
        }
      }
      for (final unmatched in loopStarts) {
        addIssue(
          code: 'missing_loop_end',
          message: 'Add an End repeat after this Repeat group.',
          name: value(Map<String, dynamic>.from(steps[unmatched] as Map), 'label').isEmpty
              ? 'Repeat steps'
              : value(Map<String, dynamic>.from(steps[unmatched] as Map), 'label'),
          index: unmatched,
          blocking: true,
        );
      }

      for (var index = 0; index < steps.length; index++) {
        final candidate = steps[index];
        if (candidate is! Map || candidate['enabled'] == false) continue;
        final candidateStep = Map<String, dynamic>.from(candidate);
        final type = value(candidateStep, 'type');
        final label = value(candidateStep, 'label').isEmpty
            ? type.replaceAll('_', ' ')
            : value(candidateStep, 'label');
        if ((type == 'break_loop' ||
                type == 'continue_loop' ||
                type == 'loop_jump') &&
            loopDepthAtIndex[index] == 0) {
          addIssue(
            code: 'loop_control_outside_repeat',
            message: 'Move this action inside a Repeat group.',
            name: label,
            index: index,
            blocking: true,
          );
        }
        final jump = type == 'jump';
        final jumpTarget = value(candidateStep, 'target').isNotEmpty
            ? value(candidateStep, 'target')
            : (value(candidateStep, 'to_step').isNotEmpty
                ? value(candidateStep, 'to_step')
                : value(candidateStep, 'to_index'));
        if (jump && !destinationExists(jumpTarget)) {
          addIssue(
            code: 'invalid_jump_destination',
            message: jumpTarget.isEmpty
                ? 'Choose the step this action should jump to.'
                : 'Choose a step that still exists in this action list.',
            name: label,
            index: index,
            blocking: true,
          );
        }

        for (final routeKey in <String>['success_to_step', 'fail_to_step']) {
          final route = value(candidateStep, routeKey);
          if (route.isNotEmpty && !destinationExists(route)) {
            addIssue(
              code: 'invalid_step_route',
              message: 'Choose a valid step for this outcome.',
              name: label,
              index: index,
              blocking: true,
            );
          }
        }
        if (value(candidateStep, 'on_fail') == 'jump' &&
            value(candidateStep, 'fail_to_step').isEmpty) {
          addIssue(
            code: 'missing_failure_destination',
            message: 'Choose where to continue when this action fails.',
            name: label,
            index: index,
            blocking: true,
          );
        }
        if (type == 'jump_group') {
          final groupName = value(candidateStep, 'target').isNotEmpty
              ? value(candidateStep, 'target')
              : value(candidateStep, 'group_name');
          final foundLaterGroup = groupName.isNotEmpty &&
              steps.skip(index + 1).whereType<Map>().any(
                    (item) => (item['group_name'] ?? '').toString().trim() == groupName,
                  );
          if (!foundLaterGroup) {
            addIssue(
              code: 'invalid_group_destination',
              message: 'Choose an action group later in this list.',
              name: label,
              index: index,
              blocking: true,
            );
          }
        }
      }

      for (var index = 0; index < steps.length; index++) {
        final raw = steps[index];
        if (raw is! Map) continue;
        final step = Map<String, dynamic>.from(raw);
        if (step['enabled'] == false || step['preview_only'] == true) continue;
        checked++;
        final type = value(step, 'type');
        final inlineRepeat = type == 'loop' &&
            step['microtask_steps'] is List &&
            (step['microtask_steps'] as List).isNotEmpty;
        final label = value(step, 'label').isNotEmpty
            ? value(step, 'label')
            : type.replaceAll('_', ' ');

        if (type.contains('image') ||
            type.contains('color') ||
            type.contains('ocr') ||
            _visualCaptureTypes.contains(type) ||
            _aiScreenTypes.contains(type) ||
            _imageWaitTypes.contains(type) ||
            _colorWaitTypes.contains(type) ||
            type == 'wait_text_gone') {
          capture = true;
        }
        if (_eventWaitTypes.contains(type) &&
            !accessibilityEnabled) {
          addIssue(
            code: 'accessibility_event_wait',
            message: 'Enable Accessibility to wait for screen changes.',
            name: label,
            index: index,
            blocking: true,
          );
        }
        if (_aiScreenTypes.contains(type) && step['allow_ai_screen_upload'] != true) {
          addIssue(
            code: 'ai_screen_consent',
            message: 'Allow this AI step to send a screenshot to your configured AI service.',
            name: label,
            index: index,
            blocking: true,
          );
        }

        if (type == 'wait_notification' && !notificationListenerEnabled) {
          addIssue(
            code: 'notification_access',
            message: 'Enable notification access for this step.',
            name: label,
            index: index,
            blocking: true,
          );
        }

        if (type == 'reference_unsupported' ||
            value(step, 'reference_warning').isNotEmpty) {
          addIssue(
            code: 'unsupported_import',
            message: value(step, 'reference_warning').isNotEmpty
                ? value(step, 'reference_warning')
                : 'This imported action needs review and cannot run yet.',
            name: label,
            index: index,
            blocking: true,
          );
        } else if (!targetIsReady(type, step)) {
          addIssue(
            code: 'missing_target',
            message: 'Select or configure the target for this action.',
            name: label,
            index: index,
            blocking: true,
          );
        }

        for (final key in <String>[
          'microtask_steps',
          'retry_actions',
          'on_success_actions',
          'on_failure_actions',
          'else_actions',
        ]) {
          final nested = step[key];
          if (nested is List) {
            final nestedLoopDepth = key == 'microtask_steps' && inlineRepeat
                ? loopDepthAtIndex[index] + 1
                : loopDepthAtIndex[index];
            walk(
              nested,
              depth: depth + 1,
              parentLoopDepth: nestedLoopDepth,
            );
          }
        }

        final branches = step['branches'];
        if (branches is List) {
          for (final branch in branches) {
            if (branch is! Map) continue;
            final condition = Map<String, dynamic>.from(branch);
            final conditionType = value(condition, 'type').trim().toLowerCase();
            final conditionTarget = value(condition, 'target').isNotEmpty
                ? value(condition, 'target')
                : value(condition, 'condition');
            final hasConditionTarget = switch (conditionType) {
              'image' => value(condition, 'image_uri').isNotEmpty ||
                  value(condition, 'asset_id').isNotEmpty ||
                  conditionTarget.isNotEmpty,
              'color' => value(condition, 'color').isNotEmpty ||
                  value(condition, 'asset_id').isNotEmpty ||
                  conditionTarget.isNotEmpty,
              'text' => conditionTarget.isNotEmpty,
              _ => conditionTarget.isNotEmpty ||
                  value(condition, 'image_uri').isNotEmpty ||
                  value(condition, 'color').isNotEmpty ||
                  value(condition, 'asset_id').isNotEmpty,
            };

            if (!hasConditionTarget) {
              addIssue(
                code: 'missing_condition_target',
                message: 'Pick what this condition should look for.',
                name: value(condition, 'label').isEmpty
                    ? 'Condition'
                    : value(condition, 'label'),
                index: index,
                blocking: true,
              );
            }
            if (conditionType == 'text' ||
                conditionType == 'image' ||
                conditionType == 'color') {
              capture = true;
            }
            final branchActions = condition['actions'];
            if (branchActions is List) {
              if (branchActions.isEmpty) {
                addIssue(
                  code: 'empty_condition_actions',
                  message: 'Add at least one action to this condition.',
                  name: value(condition, 'label').isEmpty
                      ? 'Condition'
                      : value(condition, 'label'),
                  index: index,
                  blocking: true,
                );
              }
              walk(
                branchActions,
                depth: depth + 1,
                parentLoopDepth: loopDepthAtIndex[index] + (inlineRepeat ? 1 : 0),
              );
            } else {
              addIssue(
                code: 'empty_condition_actions',
                message: 'Add at least one action to this condition.',
                name: value(condition, 'label').isEmpty
                    ? 'Condition'
                    : value(condition, 'label'),
                index: index,
                blocking: true,
              );
            }
          }
        }
      }
    }

    walk(rootSteps, depth: 0);
    final taskSuccess = task['on_task_success_actions'];
    if (taskSuccess is List) walk(taskSuccess, depth: 0);
    final taskFailure = task['on_task_failure_actions'];
    if (taskFailure is List) walk(taskFailure, depth: 0);

    if (checked > 0 && !accessibilityEnabled) {
      issues.insert(
        0,
        const TaskPreflightIssue(
          code: 'accessibility_access',
          message: 'Enable Mila Agent in Android Accessibility settings before running actions.',
          stepName: 'Android permission',
          stepIndex: null,
          blocking: true,
        ),
      );
    }

    return TaskPreflightReport(
      issues: List<TaskPreflightIssue>.unmodifiable(issues),
      stepsChecked: checked,
      requiresScreenCapture: capture,
    );
  }
}
