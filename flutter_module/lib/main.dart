import 'action_history.dart';
import 'text_list_codec.dart';
import 'action_editor_model.dart';
import 'overlay.dart' show milaOverlayMain;
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

import 'task_preflight.dart';
import 'mila_runtime.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (const bool.fromEnvironment('mila.overlayEntrypoint')) {
    milaOverlayMain();
  } else {
    runApp(const MilaApp());
  }
}

Map<String, dynamic> _copyMap(Map<String, dynamic> value) {
  return Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);
}

List<Map<String, dynamic>> _mapList(dynamic value) {
  if (value is! List) return <Map<String, dynamic>>[];
  return value.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

String _text(dynamic value, [String fallback = '']) {
  return value == null ? fallback : value.toString();
}

int _int(dynamic value, [int fallback = 0]) {
  if (value is num) return value.toInt();
  return int.tryParse(_text(value)) ?? fallback;
}

bool _bool(dynamic value, [bool fallback = false]) {
  return value is bool ? value : fallback;
}

String _pretty(dynamic value) {
  return const JsonEncoder.withIndent('  ').convert(value);
}

void _showMessage(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> _ensureAccessibilityAccess(BuildContext context) async {
  try {
    final status = await MilaNative.dashboard();
    if (_bool(status['accessibilityEnabled'])) return true;
  } catch (_) {
    // Keep the user-facing permission path available if the status check fails.
  }
  if (!context.mounted) return false;
  final enable = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.accessibility_new_rounded, size: 30),
      title: const Text('Enable Accessibility'),
      content: const Text('Mila needs this to pick controls and run your steps.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Enable'),
        ),
      ],
    ),
  );
  if (enable == true && context.mounted) {
    await MilaNative.openSystemSettings('accessibility');
  }
  return false;
}


class MilaApp extends StatelessWidget {
  const MilaApp({super.key});

  M3EThemeData _expressiveTheme(ColorScheme scheme) {
    final base = scheme.brightness == Brightness.dark
        ? M3EThemeData.dark(seedColor: scheme.primary)
        : M3EThemeData.light(seedColor: scheme.primary);
    return base.copyWith(
      colorScheme: M3EColorScheme.fromColorScheme(scheme),
      keyboardFocusIndicators: true,
      focusRingTheme: M3EFocusRingTheme(
        color: scheme.primary,
        width: 2,
        gap: 2,
      ),
    );
  }

  ThemeData _theme(ColorScheme scheme, M3EThemeData expressive) {
    const radius = 24.0;
    // Start from M3E's own Material projection so both M3E components and
    // host Material widgets use the same dynamic colour and typography tokens.
    return expressive.toThemeData().copyWith(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      splashFactory: InkSparkle.splashFactory,
      appBarTheme: AppBarTheme(
        toolbarHeight: 64,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: expressive.typography.emphasized.titleLarge.copyWith(
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 1,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 80,
        elevation: 0,
        backgroundColor: scheme.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        indicatorColor: scheme.secondaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return expressive.typography.baseline.labelMedium.copyWith(
            color: scheme.onSurface,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          );
        }),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          visualDensity: VisualDensity.standard,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.7)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(40, 44),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          visualDensity: VisualDensity.standard,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          visualDensity: VisualDensity.standard,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        isDense: false,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        selectedColor: scheme.secondaryContainer,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        labelStyle: TextStyle(color: scheme.onSurface, fontSize: 13),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      listTileTheme: ListTileThemeData(
        dense: false,
        minVerticalPadding: 10,
        horizontalTitleGap: 14,
        iconColor: scheme.onSurfaceVariant,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.45),
        thickness: 0.7,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final ColorScheme light = lightDynamic is ColorScheme
            ? lightDynamic
            : ColorScheme.fromSeed(
                seedColor: const Color(0xFF496F91),
                brightness: Brightness.light,
                dynamicSchemeVariant: DynamicSchemeVariant.expressive,
              );
        final ColorScheme dark = darkDynamic is ColorScheme
            ? darkDynamic
            : ColorScheme.fromSeed(
                seedColor: const Color(0xFF496F91),
                brightness: Brightness.dark,
                dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
              );
        final expressiveLight = _expressiveTheme(light);
        final expressiveDark = _expressiveTheme(dark);
        return M3EMaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Mila Agent',
          data: expressiveLight,
          autoTheming: true,
          dynamicColoring: true,
          drawUnderSystemBars: true,
          theme: _theme(light, expressiveLight),
          darkTheme: _theme(dark, expressiveDark),
          home: const _FlutterLaunchEventHost(child: _MainWorkspace()),
        );
      },
    );
  }
}

class _FlutterLaunchEventHost extends StatefulWidget {
  const _FlutterLaunchEventHost({required this.child, super.key});

  final Widget child;

  @override
  State<_FlutterLaunchEventHost> createState() => _FlutterLaunchEventHostState();
}

class _FlutterLaunchEventHostState extends State<_FlutterLaunchEventHost> {
  StreamSubscription<Map<dynamic, dynamic>>? _subscription;

  @override
  void initState() {
    super.initState();
    _subscription = MilaNative.events.listen(_handleNativeEvent);
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  void _handleNativeEvent(Map<dynamic, dynamic> event) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final type = _text(event['event']);
      if (type == 'promptInput' || type == 'promptChoice') {
        _showAutomationPrompt(event, isChoice: type == 'promptChoice');
      } else if (type == 'openRoute') {
        _openRoute(_text(event['route'], 'home'), _text(event['detail']));
      } else if (type == 'sharedTask') {
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _FlutterToolScreen(
            route: 'backup',
            initialSharedContent: _text(event['content']),
          ),
        ));
      } else if (type == 'incomingCmmbk') {
        Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _FlutterToolScreen(
            route: 'backup',
            initialCmmbkUri: _text(event['uri']),
          ),
        ));
      } else if (type == 'overlayAction') {
        _handleOverlayAction(
          _text(event['action']),
          Map<String, dynamic>.from(event),
        );
      }
    });
  }

  Future<void> _runFromFloatingController(String taskId) async {
    var response = await MilaNative.run(taskId);
    if (response['requiresScreenCapture'] == true) {
      final approved = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Screen access needed'),
          content: const Text(
            'This automation needs screen recognition. Android will ask you to approve screen access.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (approved != true || !mounted) return;
      final capture = await MilaNative.startScreenCapture();
      if (capture['granted'] != true) {
        _showMessage(context, _text(capture['message'], 'Screen access was not granted'));
        return;
      }
      response = await MilaNative.run(taskId);
    }
    if (!mounted) return;
    if (response['started'] != true) {
      final issues = response['issues'] is List
          ? (response['issues'] as List)
              .whereType<Map>()
              .map((issue) => _text(issue['message']))
              .where((message) => message.isNotEmpty)
              .toList(growable: false)
          : const <String>[];
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Check automation'),
          content: Text(
            issues.isEmpty
                ? _text(response['message'], 'This automation is not ready')
                : issues.take(5).join('\n'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      );
      return;
    }
    _showMessage(context, _text(response['message'], 'Automation finished'));
  }

  Future<void> _handleOverlayAction(
    String action,
    Map<String, dynamic> values,
  ) async {
    try {
      switch (action) {
        case 'run':
        case 'runLast':
          final taskId = _text(values['taskId'] ?? values['id'] ?? values['task_id']);
          if (taskId.isNotEmpty) {
            await _runFromFloatingController(taskId);
          }
          break;
        case 'pause':
        case 'pauseResume':
          await MilaNative.pauseAutomation();
          break;
        case 'resume':
          await MilaNative.resumeAutomation();
          break;
        case 'stop':
          await MilaNative.stopAutomation();
          break;
        case 'record':
          await MilaNative.record();
          break;
        case 'stopRecording':
        case 'recordStop':
          await MilaNative.stopRecording();
          break;
        case 'close':
        case 'closeOverlay':
        case 'hide':
          await MilaNative.closeFloating();
          break;
        case 'expand':
        case 'panel':
        case 'closeMenu':
          await MilaNative.showFloatingMode('panel');
          break;
        case 'collapse':
          await MilaNative.collapseFloating();
          break;
        case 'library':
        case 'more':
        case 'tasks':
        case 'apps':
        case 'clock':
          await MilaNative.showFloatingMode(action);
          break;
        case 'selectTask':
          await MilaNative.selectFloatingTask(_text(values['id']));
          break;
        case 'newAutomation':
          await MilaNative.createFloatingTask();
          break;
        case 'addAction':
          await _addFloatingAction(_text(values['type']));
          break;
        case 'nodePicker':
        case 'buttonPicker':
          await _addFloatingAction('tap_button');
          break;
        case 'areaPicker':
          await _addFloatingAction('area_click');
          break;
        case 'pointPicker':
          await _addFloatingAction('tap');
          break;
        case 'imagePicker':
          await _addFloatingAction('if_image');
          break;
        case 'textPicker':
          await _addFloatingAction('if_ocr_text');
          break;
        case 'colorPicker':
          await _addFloatingAction('if_color');
          break;
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not complete this action: $error');
    }
  }

  Future<void> _addFloatingAction(String type) async {
    if (type.trim().isEmpty) return;
    final created = await MilaNative.addFloatingAction(type);
    final taskId = _text(created['taskId']);
    final rawStep = created['step'];
    if (taskId.isEmpty || rawStep is! Map) return;
    final step = Map<String, dynamic>.from(rawStep);
    Map<String, dynamic>? picked;
    if (type == 'swipe' || type == 'drag' || type == 'multi_swipe' || type == 'scroll') {
      picked = await MilaNative.pickScreenGesture(title: 'Draw the swipe path');
    } else if (type == 'area_click' || type == 'random_tap') {
      picked = await MilaNative.pickScreenArea(purpose: 'area', title: 'Select the tap area');
    } else if (type.contains('image')) {
      picked = await MilaNative.pickScreenArea(purpose: 'image', title: 'Select the image');
    } else if (type.contains('color')) {
      picked = await MilaNative.pickScreenArea(purpose: 'color', title: 'Select the colour');
    } else if (type.contains('ocr') || type.contains('text') || type == 'tap_text') {
      picked = await MilaNative.pickScreenArea(purpose: 'text', title: 'Select the text');
    } else if (type == 'tap_button' || type == 'if_button' || type == 'wait_button' ||
        type == 'if_node_enabled' || type == 'if_node_selected' || type == 'get_input_text' ||
        type == 'copy_node_text' || type == 'wait_input') {
      picked = await MilaNative.pickAccessibilityNode();
    } else if (type == 'tap' || type == 'double_tap' || type == 'long_press' ||
        type == 'repeat_click' || type == 'multi_tap') {
      picked = await MilaNative.pickScreenPoint();
    } else if (type.startsWith('ai_')) {
      picked = await MilaNative.pickScreenArea(purpose: 'area', title: 'Select the AI search area');
    }
    if (picked != null) {
      if (picked['cancelled'] == true) {
        await MilaNative.removeFloatingStep(taskId, _text(step['id']));
        await MilaNative.refreshFloating();
        return;
      }
      final fields = <String, dynamic>{};
      final event = _text(picked['event']);
      if (event == 'com.mila.agent.SCREEN_POINT_PICKED' || picked['purpose'] == 'point') {
        fields.addAll(<String, dynamic>{
          'x': picked['screen_x'] ?? picked['x'],
          'y': picked['screen_y'] ?? picked['y'],
          'screen_width_px': picked['screen_width_px'] ?? picked['screenWidth'],
          'screen_height_px': picked['screen_height_px'] ?? picked['screenHeight'],
        });
      } else if (event == 'com.mila.agent.SCREEN_GESTURE_PICKED') {
        final points = picked['points'];
        if (points is List && points.length >= 2) {
          fields['points'] = points;
          final first = Map<String, dynamic>.from(points.first as Map);
          final last = Map<String, dynamic>.from(points.last as Map);
          fields.addAll(<String, dynamic>{
            'x': first['x'], 'y': first['y'], 'x2': last['x'], 'y2': last['y'],
            'screen_width_px': picked['screen_width_px'],
            'screen_height_px': picked['screen_height_px'],
          });
        }
      } else if (event == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
        final left = _int(picked['node_left']);
        final top = _int(picked['node_top']);
        final right = _int(picked['node_right']);
        final bottom = _int(picked['node_bottom']);
        fields.addAll(<String, dynamic>{
          'target': _text(picked['node_text'] ?? picked['node_label']),
          'view_id': _text(picked['node_view_id']),
          'target_package': _text(picked['node_package']),
          'x': (left + right) ~/ 2, 'y': (top + bottom) ~/ 2,
        });
      } else if (event == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
        fields['image_uri'] = picked['image_uri'];
        fields['image_name'] = picked['image_name'];
      } else if (event == 'com.mila.agent.SCREEN_TEXT_PICKED') {
        fields['target'] = picked['text'];
      } else if (event == 'com.mila.agent.SCREEN_COLOR_PICKED') {
        fields['color'] = picked['color'];
      } else if (event == 'com.mila.agent.SCREEN_AREA_PICKED' || picked['purpose'] == 'area') {
        final left = _int(picked['area_left'] ?? picked['left']);
        final top = _int(picked['area_top'] ?? picked['top']);
        final right = _int(picked['area_right'] ?? picked['right']);
        final bottom = _int(picked['area_bottom'] ?? picked['bottom']);
        final region = <String, dynamic>{'left': left, 'top': top, 'right': right, 'bottom': bottom};
        if (type.startsWith('ai_') || type == 'if_image' || type == 'if_color' || type == 'if_ocr_text') {
          fields['recognition_region'] = region;
        } else {
          fields.addAll(<String, dynamic>{'x': left, 'y': top, 'x2': right, 'y2': bottom});
        }
        fields.addAll(<String, dynamic>{
          'screen_width_px': picked['screen_width_px'] ?? picked['screenWidth'],
          'screen_height_px': picked['screen_height_px'] ?? picked['screenHeight'],
        });
      }
      if (fields.isNotEmpty) await MilaNative.updateFloatingStep(taskId, _text(step['id']), fields);
    }
    await MilaNative.refreshFloating();
    await _openRoute('editAutomation', taskId);
  }
  Future<void> _showAutomationPrompt(
    Map<dynamic, dynamic> event, {
    required bool isChoice,
  }) async {
    final rawChoices = event['choicesJson'];
    List<String> choices = <String>[];
    if (isChoice) {
      try {
        final decoded = jsonDecode(_text(rawChoices, '[]'));
        if (decoded is List) choices = decoded.map((item) => _text(item)).toList();
      } catch (_) {}
    }
    final initial = _text(event['defaultValue']);
    final timeout = _int(event['timeoutSeconds'], 30).clamp(0, 3600);
    final value = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MilaTimedPromptDialog(
        prompt: _text(event['prompt'], isChoice ? 'Choose an option' : 'Enter a value to continue'),
        initialValue: initial,
        choices: choices,
        timeoutSeconds: timeout,
      ),
    );
    if (value == null || !mounted) return;
    try {
      await MilaNative.submitPromptResult(_text(event['variable'], isChoice ? 'choice' : 'user_input'), value);
    } catch (_) {
      _showMessage(context, 'Could not return the prompt result to the automation');
    }
  }

  Future<void> _openRoute(String route, String detail) async {
    if (route == 'home' || route.isEmpty) return;
    if (route == 'newAutomation') {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const _AutomationEditorPage(),
      ));
      return;
    }
    if (route == 'editAutomation') {
      try {
        final data = await MilaNative.dashboard();
        final tasks = _mapList(data['tasks']);
        final task = tasks.where((item) => _text(item['id']) == detail).firstOrNull;
        if (!mounted || task == null) return;
        await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => _AutomationEditorPage(task: _copyMap(task)),
        ));
      } catch (_) {}
      return;
    }
    if (route == 'buttonPicker' || route == 'imageRecognition'
        || route == 'textRecognition' || route == 'colorRecognition') {
      final action = detail.isNotEmpty ? detail : switch (route) {
        'buttonPicker' => 'tap_button',
        'imageRecognition' => 'if_image',
        'textRecognition' => 'if_ocr_text',
        _ => 'if_color',
      };
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _AutomationEditorPage(initialActionType: action),
      ));
      return;
    }
    if (route == 'variables' || route == 'textGroups' || route == 'recognitionLibrary'
        || route == 'foldersAndSchedules' || route == 'dailyTasks'
        || route == 'backup' || route == 'settings' || route == 'permissions') {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => _FlutterToolScreen(route: route),
      ));
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _MilaTimedPromptDialog extends StatefulWidget {
  const _MilaTimedPromptDialog({
    required this.prompt,
    required this.initialValue,
    required this.choices,
    required this.timeoutSeconds,
  });

  final String prompt;
  final String initialValue;
  final List<String> choices;
  final int timeoutSeconds;

  @override
  State<_MilaTimedPromptDialog> createState() => _MilaTimedPromptDialogState();
}

class _MilaTimedPromptDialogState extends State<_MilaTimedPromptDialog> {
  late final TextEditingController _input;
  Timer? _timer;
  late int _remaining;

  @override
  void initState() {
    super.initState();
    _input = TextEditingController(text: widget.initialValue);
    _remaining = widget.timeoutSeconds;
    if (_remaining > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        if (_remaining <= 1) {
          timer.cancel();
          Navigator.of(context).pop(_fallback);
        } else {
          setState(() => _remaining--);
        }
      });
    }
  }

  String get _fallback => widget.choices.isEmpty
      ? widget.initialValue
      : widget.choices.first;

  @override
  void dispose() {
    _timer?.cancel();
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasChoices = widget.choices.isNotEmpty;
    return PopScope(
      canPop: false,
      child: AlertDialog(
        title: Text(widget.prompt),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (hasChoices)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 340),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.choices.length,
                    itemBuilder: (context, index) => M3EListItem(
                      headline: widget.choices[index],
                      onTap: () => Navigator.of(context).pop(widget.choices[index]),
                    ),
                  ),
                )
              else
                TextField(
                  controller: _input,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (value) => Navigator.of(context).pop(value),
                  decoration: const InputDecoration(
                    labelText: 'Your response',
                    border: OutlineInputBorder(),
                  ),
                ),
              const SizedBox(height: 10),
              Text(
                widget.timeoutSeconds > 0
                    ? (hasChoices
                        ? 'Automatically choose the first option in $_remaining s'
                        : 'Automatically continue in $_remaining s')
                    : 'Waiting for your response',
                style: TextStyle(color: Theme.of(context).colorScheme.secondary, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          if (!hasChoices)
            TextButton(
              onPressed: () => Navigator.of(context).pop(widget.initialValue),
              child: const Text('Use default'),
            ),
          FilledButton(
            onPressed: hasChoices
                ? () => Navigator.of(context).pop(_fallback)
                : () => Navigator.of(context).pop(_input.text),
            child: Text(hasChoices ? 'Choose first' : 'Continue'),
          ),
        ],
      ),
    );
  }
}

class _MainWorkspace extends StatefulWidget {
  const _MainWorkspace();

  @override
  State<_MainWorkspace> createState() => _MainWorkspaceState();
}

class _MainWorkspaceState extends State<_MainWorkspace> with WidgetsBindingObserver {
  int _tab = 0;
  bool _loading = true;
  Map<String, dynamic> _data = <String, dynamic>{};
  final TextEditingController _search = TextEditingController();
  final ScrollController _settingsScrollController = ScrollController();
  String _query = '';
  String _historyStatus = 'All';
  bool _automationFavoritesOnly = false;
  bool _automationSearchOpen = false;

  List<Map<String, dynamic>> get _tasks => _mapList(_data['tasks']);
  List<Map<String, dynamic>> get _history => _mapList(_data['history']);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _search.dispose();
    _settingsScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final next = await MilaNative.dashboard();
      if (mounted) setState(() => _data = next);
    } catch (error, stackTrace) {
      debugPrint('[Mila] Dashboard load failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted && _data.isEmpty) {
        setState(() => _data = <String, dynamic>{
          'tasks': <dynamic>[],
          'history': <dynamic>[],
          'variables': <dynamic>[],
          'folders': <dynamic>[],
          'recognitionAssets': <dynamic>[],
          'assetGroups': <dynamic>['Default'],
          'textGroups': <dynamic>[],
          'actionGroupTemplates': <dynamic>[],
          'actionCatalog': <dynamic>[],
          'accessibilityEnabled': false,
          'notificationListenerEnabled': false,
          'screenCaptureRunning': false,
          'totalExecutions': 0,
          'totalRuntimeMs': 0,
        });
      }
      if (mounted) _showMessage(context, 'Could not load local Mila data');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showGuide() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _MilaGuideDialog(tab: _tab),
    );
  }

  Future<void> _openBuilder([Map<String, dynamic>? task]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _AutomationEditorPage(task: task == null ? null : _copyMap(task)),
      ),
    );
    await _refresh();
  }

  Future<void> _openTaskHistory() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: M3EAppBar.top(titleText: 'Task history', leading: Tooltip(message: 'Back', child: M3EIconButton(icon: const Icon(Icons.arrow_back_rounded), tooltip: 'Back', variant: M3EIconButtonVariant.standard, onPressed: () => Navigator.of(context).maybePop()))),
          body: _historyPage(),
        ),
      ),
    );
    await _refresh();
  }

  Future<void> _openTool(String route) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => _FlutterToolScreen(route: route)),
    );
    await _refresh();
  }

  Future<void> _run(Map<String, dynamic> task) async {
    try {
      final current = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() => _data = current);

      final availableTaskIds = _mapList(current['tasks'])
          .map((saved) => _text(saved['id']).trim())
          .where((savedId) => savedId.isNotEmpty)
          .toSet();
      final report = TaskPreflight.inspect(
        task,
        accessibilityEnabled: _bool(current['accessibilityEnabled']),
        notificationListenerEnabled: _bool(current['notificationListenerEnabled']),
        availableTaskIds: availableTaskIds,
      );
      if (!report.canRun) {
        final hasAccessibilityIssue = report.issues.any(
          (issue) => issue.code == 'accessibility_access' ||
              issue.code == 'notification_access',
        );
        final hasStepIssue = report.issues.any(
          (issue) => issue.code != 'accessibility_access' &&
              issue.code != 'notification_access',
        );
        final choice = await showDialog<String>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Check automation'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${report.blockers.length} item(s) need attention before this task can run.'),
                  const SizedBox(height: 10),
                  ...report.blockers.take(5).map((issue) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          issue.code == 'accessibility_access' || issue.code == 'notification_access'
                              ? Icons.lock_outline_rounded
                              : Icons.warning_amber_rounded,
                          size: 18,
                          color: Theme.of(dialogContext).colorScheme.error,
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(issue.stepName, style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(issue.message, style: Theme.of(dialogContext).textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )),
                  if (report.blockers.length > 5)
                    Text('+ ${report.blockers.length - 5} more', style: Theme.of(dialogContext).textTheme.labelSmall),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, 'cancel'),
                child: const Text('Cancel'),
              ),
              if (hasAccessibilityIssue)
                OutlinedButton(
                  onPressed: () => Navigator.pop(dialogContext, 'permissions'),
                  child: const Text('Open permissions'),
                ),
              if (hasStepIssue)
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, 'fix'),
                  child: const Text('Fix steps'),
                ),
            ],
          ),
        );
        if (!mounted) return;
        if (choice == 'permissions') {
          await _openTool('permissions');
        } else if (choice == 'fix') {
          await _openBuilder(task);
        }
        return;
      }

      if (report.requiresScreenCapture && !_bool(current['screenCaptureRunning'])) {
        final continueToConsent = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Screen access needed'),
            content: const Text(
              'This automation uses image, colour or text recognition. Android will ask you to approve screen capture before it starts.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Continue'),
              ),
            ],
          ),
        );
        if (continueToConsent != true || !mounted) return;
        final capture = await MilaNative.startScreenCapture();
        if (!_bool(capture['granted'])) {
          _showMessage(context, _text(capture['message'], 'Screen access was not granted'));
          return;
        }
      }

      final response = await MilaNative.run(_text(task['id']));
      final message = _text(response['message'], 'Run request sent');
      await _refresh();
      if (mounted) _showMessage(context, message);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not start this automation: $error');
    }
  }

  Future<void> _setAppSetting(String key, dynamic value) async {
    try {
      final next = await MilaNative.setApplicationSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save setting: ' + error.toString());
    }
  }

  Future<void> _setTaskEnabled(Map<String, dynamic> task, bool value) async {
    try {
      await MilaNative.setEnabled(_text(task['id']), value);
      await _refresh();
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not update this automation');
    }
  }

  Future<void> _shareTask(Map<String, dynamic> task) async {
    final password = TextEditingController();
    final confirm = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Password-protect task'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('The recipient needs this password to unlock the task. Mila will not store it.'),
              const SizedBox(height: 10),
              TextField(
                controller: password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Password · at least 8 characters'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirm,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Confirm password'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Encrypt and share')),
        ],
      ),
    );
    if (accepted == true) {
      if (password.text.length < 8 || password.text != confirm.text) {
        _showMessage(context, 'Passwords must match and contain at least 8 characters');
      } else {
        try {
          final encrypted = await MilaNative.createTaskShare(_text(task['id']), password.text);
          await MilaNative.shareText(encrypted);
        } catch (error) {
          _showMessage(context, 'Could not encrypt this task: ' + error.toString());
        }
      }
    }
    password.clear();
    confirm.clear();
    password.dispose();
    confirm.dispose();
  }

  Future<void> _duplicateTask(Map<String, dynamic> task) async {
    try {
      final response = await MilaNative.duplicateTask(_text(task['id']));
      await _refresh();
      if (mounted && _text(response['id']).isNotEmpty) {
        _showMessage(context, 'Automation duplicated');
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not duplicate automation: ' + error.toString());
    }
  }

  Future<void> _deleteTask(Map<String, dynamic> task) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete automation?'),
        content: Text('Delete "' + _text(task['name'], 'this automation') + '" from Mila?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await MilaNative.deleteTask(_text(task['id']));
    await _refresh();
  }

  Future<void> _record() async {
    try {
      final response = await MilaNative.record();
      if (response['requiresAccessibility'] == true) {
        _showMessage(context, 'Enable Mila accessibility access first');
        await _openTool('permissions');
      } else {
        _showMessage(context, 'Recording started');
      }
    } catch (_) {
      _showMessage(context, 'Could not start recording');
    }
  }

  Future<void> _floating() async {
    try {
      final response = await MilaNative.floating();
      if (response['requiresAccessibility'] == true) {
        _showMessage(context, 'Enable Mila accessibility access first');
        await _openTool('permissions');
      } else {
        _showMessage(context, 'Floating controls requested');
      }
    } catch (_) {
      _showMessage(context, 'Could not open floating controls');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _homePage(),
      _automationsPage(),
      _AiChatPage(
        tasks: _tasks,
        actionCatalog: _mapList(_data['actionCatalog']),
        onApply: _openBuilder,
      ),
      _settingsPage(),
    ];
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 14),
          child: Icon(Icons.ads_click_rounded, color: scheme.primary, size: 25),
        ),
        title: Text(const <String>['Home', 'Automation', 'AI Chat', 'Settings'][_tab]),
        actions: [
          IconButton(
            tooltip: 'Guide',
            onPressed: _showGuide,
            icon: const Icon(Icons.help_outline_rounded),
          ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _loading && _data.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : IndexedStack(index: _tab, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) {
          setState(() => _tab = index);
          if (index != 0) _refresh();
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.touch_app_outlined),
            selectedIcon: Icon(Icons.touch_app_rounded),
            label: 'Automation',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'AI Chat',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }

  Widget _homePage() {
    final tasks = _tasks;
    final recent = tasks.take(3).toList();
    final enabled = _bool(_data['accessibilityEnabled']);
    final runs = _int(_data['totalExecutions']);
    final saved = _duration(_int(_data['totalRuntimeMs']));
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
        children: [
          M3ECard(
            variant: M3ECardVariant.elevated,
            expanded: true,
            color: scheme.primaryContainer,
            padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: scheme.primary, borderRadius: const BorderRadius.all(Radius.circular(18))),
                      child: Icon(Icons.ads_click_rounded, color: scheme.onPrimary, size: 25),
                    ),
                    const Spacer(),
                    M3EChip(
                      label: enabled ? 'ACCESS READY' : 'SETUP REQUIRED',
                      type: M3EChipType.filter,
                      selected: enabled,
                      onPressed: enabled ? _openTaskHistory : () => MilaNative.openSystemSettings('accessibility'),
                    ),
                  ],
                ),
                const SizedBox(height: 17),
                Text('Mila Agent', style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: scheme.onPrimaryContainer, fontWeight: FontWeight.w800, letterSpacing: -0.7,
                )),
                const SizedBox(height: 5),
                Text(enabled ? 'Your automation workspace' : 'Enable Accessibility to start automating',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onPrimaryContainer)),
                if (!enabled) ...[
                  const SizedBox(height: 14),
                  M3EButton.filled(
                    onPressed: () => MilaNative.openSystemSettings('accessibility'),
                    icon: const Icon(Icons.accessibility_new_rounded),
                    child: const Text('Enable access'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: M3ECard(
                variant: M3ECardVariant.filled, expanded: true, padding: const EdgeInsets.all(15),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.account_tree_rounded, color: scheme.primary, size: 21),
                  const SizedBox(height: 12),
                  Text(tasks.length.toString(), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text('Automations', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              )),
              const SizedBox(width: 9),
              Expanded(child: M3ECard(
                variant: M3ECardVariant.filled, expanded: true, padding: const EdgeInsets.all(15),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.play_circle_outline_rounded, color: scheme.secondary, size: 21),
                  const SizedBox(height: 12),
                  Text(runs.toString(), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                  Text('Runs', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              )),
              const SizedBox(width: 9),
              Expanded(child: M3ECard(
                variant: M3ECardVariant.filled, expanded: true, padding: const EdgeInsets.all(15),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.timer_outlined, color: scheme.tertiary, size: 21),
                  const SizedBox(height: 12),
                  Text(saved, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                  Text('Saved', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                ]),
              )),
            ],
          ),
          const SizedBox(height: 23),
          Row(children: [
            Expanded(child: Text('Recent automations', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
            M3EIconButton(icon: const Icon(Icons.arrow_forward_rounded), tooltip: 'All automations',
              variant: M3EIconButtonVariant.standard, onPressed: () => setState(() => _tab = 1)),
          ]),
          const SizedBox(height: 9),
          if (recent.isEmpty)
            M3ECard(
              variant: M3ECardVariant.outlined, expanded: true, padding: const EdgeInsets.all(18),
              child: Row(children: [
                Icon(Icons.touch_app_rounded, size: 34, color: scheme.primary),
                const SizedBox(width: 14),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('No automations yet', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text('Create a task in Automation.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                ])),
                M3EIconButton(icon: const Icon(Icons.arrow_forward_rounded), tooltip: 'Open Automation',
                  variant: M3EIconButtonVariant.tonal, onPressed: () => setState(() => _tab = 1)),
              ]),
            )
          else
            ...recent.map((task) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _TaskCard(
                task: task, onRun: () => _run(task), showControls: false, showMenu: false,
                onEdit: () => _openBuilder(task), onToggle: (value) => _setTaskEnabled(task, value),
                onDelete: () => _deleteTask(task), onShare: () => _shareTask(task), onDuplicate: () => _duplicateTask(task),
              ),
            )),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(child: Text('Recent activity', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
            M3EIconButton(icon: const Icon(Icons.history_rounded), tooltip: 'Execution history',
              variant: M3EIconButtonVariant.standard, onPressed: _openTaskHistory),
          ]),
          const SizedBox(height: 8),
          M3ECard(
            variant: M3ECardVariant.filled, expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: _history.isEmpty
                ? M3EListItem(
                    headline: 'No runs yet', supportingText: 'Your execution activity will appear here.',
                    leading: Icon(Icons.history_rounded, color: scheme.onSurfaceVariant),
                  )
                : Column(children: [
                    for (var index = 0; index < _history.take(4).length; index++) ...[
                      if (index > 0) const M3EDivider(),
                      Builder(builder: (context) {
                        final item = _history[index];
                        final success = _text(item['status']) == 'success';
                        return M3EListItem(
                          headline: _text(item['message'], 'Task run'),
                          supportingText: _text(item['status'], 'info'),
                          leading: Icon(success ? Icons.check_circle_rounded : Icons.history_rounded,
                            color: success ? scheme.tertiary : scheme.onSurfaceVariant),
                          onTap: _openTaskHistory,
                        );
                      }),
                    ],
                  ]),
          ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(height: 5),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }

  Widget _automationsPage() {
    final filtered = _tasks.where((task) {
      final name = _text(task['name']).toLowerCase();
      final matchesName = name.contains(_query.trim().toLowerCase());
      final matchesFavorite = !_automationFavoritesOnly || _bool(task['favorite']);
      return matchesName && matchesFavorite;
    }).toList();
    final sortMode = _text(_data['taskSortMode'], 'order');
    if (sortMode == 'name') {
      filtered.sort((a, b) => _text(a['name']).toLowerCase().compareTo(_text(b['name']).toLowerCase()));
    } else if (sortMode == 'priority') {
      filtered.sort((a, b) => _int(b['priority']).compareTo(_int(a['priority'])));
    } else if (sortMode == 'favorites') {
      filtered.sort((a, b) => _bool(b['favorite']) == _bool(a['favorite'])
          ? _text(a['name']).toLowerCase().compareTo(_text(b['name']).toLowerCase())
          : (_bool(b['favorite']) ? 1 : -1));
    }
    final scheme = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${filtered.length} ${filtered.length == 1 ? 'automation' : 'automations'}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant),
                    ),
                  ),
                  Tooltip(
                    message: _automationSearchOpen ? 'Close search' : 'Search',
                    child: M3EIconButton(
                      tooltip: _automationSearchOpen ? 'Close search' : 'Search',
                      icon: Icon(_automationSearchOpen ? Icons.close_rounded : Icons.search_rounded),
                      variant: M3EIconButtonVariant.standard,
                      onPressed: () => setState(() {
                        _automationSearchOpen = !_automationSearchOpen;
                        if (!_automationSearchOpen) {
                          _search.clear();
                          _query = '';
                        }
                      }),
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    onSelected: (value) {
                      if (value == 'history') _openTaskHistory();
                      if (value == 'textGroups') _openTool('textGroups');
                      if (value == 'folders') _openTool('foldersAndSchedules');
                      if (value == 'backup') _openTool('backup');
                      if (value == 'daily') _openTool('dailyTasks');
                      if (value == 'record') _record();
                      if (value.startsWith('sort:')) _setAppSetting('task_sort_mode', value.substring(5));
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(value: 'history', child: Text('History')),
                      const PopupMenuItem(value: 'textGroups', child: Text('Text groups')),
                      const PopupMenuItem(value: 'folders', child: Text('Folders')),
                      const PopupMenuItem(value: 'backup', child: Text('Import / export')),
                      const PopupMenuItem(value: 'daily', child: Text('Daily checklist')),
                      const PopupMenuItem(value: 'record', child: Text('Record actions')),
                      const PopupMenuDivider(),
                      PopupMenuItem(value: 'sort:order', child: Text(sortMode == 'order' ? '✓ Custom order' : 'Custom order')),
                      PopupMenuItem(value: 'sort:name', child: Text(sortMode == 'name' ? '✓ Name A–Z' : 'Name A–Z')),
                      PopupMenuItem(value: 'sort:priority', child: Text(sortMode == 'priority' ? '✓ Priority' : 'Priority')),
                      PopupMenuItem(value: 'sort:favorites', child: Text(sortMode == 'favorites' ? '✓ Favourites first' : 'Favourites first')),
                    ],
                    icon: const Icon(Icons.more_vert_rounded),
                  ),
                ],
              ),
              if (_automationSearchOpen) ...[
                const SizedBox(height: 8),
                M3ETextField(
                  key: const ValueKey<String>('automation-search'),
                  controller: _search,
                  placeholder: 'Search automations',
                  leading: const Icon(Icons.search_rounded),
                  showClearButton: true,
                  onChanged: (value) => setState(() => _query = value),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: M3EChip(label: 'All', type: M3EChipType.filter, selected: !_automationFavoritesOnly,
                    onPressed: () => setState(() => _automationFavoritesOnly = false))),
                  const SizedBox(width: 8),
                  Expanded(child: M3EChip(label: 'Favourites', type: M3EChipType.filter, selected: _automationFavoritesOnly,
                    onPressed: () => setState(() => _automationFavoritesOnly = true))),
                ],
              ),
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                M3ECard(
                  variant: M3ECardVariant.outlined,
                  expanded: true,
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: const BorderRadius.all(Radius.circular(24))),
                        child: Icon(_query.isEmpty ? Icons.touch_app_rounded : Icons.search_off_rounded,
                          size: 30, color: scheme.onPrimaryContainer),
                      ),
                      const SizedBox(height: 15),
                      Text(_query.isEmpty ? 'Build your first automation' : 'No matching automations',
                        textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 5),
                      Text(_query.isEmpty ? 'Combine taps, gestures and screen recognition.' : 'Try another search.',
                        textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    ],
                  ),
                )
              else
                ...filtered.map((task) => Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: _TaskCard(
                    task: task, onRun: () => _run(task), onEdit: () => _openBuilder(task),
                    onToggle: (value) => _setTaskEnabled(task, value), onDelete: () => _deleteTask(task),
                    onShare: () => _shareTask(task), onDuplicate: () => _duplicateTask(task),
                  ),
                )),
            ],
          ),
          Positioned(
            right: 18,
            bottom: 18,
            child: FloatingActionButton.small(
              heroTag: 'automation-add-task',
              tooltip: 'Add task',
              onPressed: _openBuilder,
              child: const Icon(Icons.add_rounded),
            ),
          ),
        ],
      ),
    );
  }

  Widget _historyPage() {
    final filtered = _history.where((item) {
      final status = _text(item['status'], 'info');
      final message = _text(item['message']).toLowerCase();
      final matchesStatus = _historyStatus == 'All' || status.toLowerCase() == _historyStatus.toLowerCase();
      final matchesText = _query.trim().isEmpty || message.contains(_query.trim().toLowerCase());
      return matchesStatus && matchesText;
    }).toList();
    final scheme = Theme.of(context).colorScheme;
    Color statusColor(String status) {
      switch (status.toLowerCase()) {
        case 'success':
        case 'completed':
          return scheme.primary;
        case 'failed':
        case 'error':
        case 'stopped':
          return scheme.error;
        case 'queued':
        case 'running':
          return scheme.tertiary;
        default:
          return scheme.onSurfaceVariant;
      }
    }

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Execution history',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              ),
              M3EIconButton(
                tooltip: 'Clear history',
                onPressed: _history.isEmpty ? null : () async {
                  final ok = await _confirm(context, 'Clear execution history?', 'Lifetime totals are kept separately');
                  if (ok) {
                    await MilaNative.clearHistory();
                    await _refresh();
                  }
                },
                icon: const Icon(Icons.delete_sweep_outlined),
                variant: M3EIconButtonVariant.standard,
              ),
            ],
          ),
          const SizedBox(height: 12),
          M3ETextField(
            placeholder: 'Search run history',
            leading: const Icon(Icons.search_rounded),
            showClearButton: true,
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            value: _historyStatus,
            items: const ['All', 'success', 'failed', 'stopped', 'queued', 'info']
                .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: (value) => setState(() => _historyStatus = value ?? 'All'),
            decoration: const InputDecoration(labelText: 'Outcome'),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const _EmptyCard(
              icon: Icons.history_rounded,
              title: 'No matching runs',
              detail: 'Automation results appear here after you run a task',
            )
          else
            M3ECard(
              variant: M3ECardVariant.filled,
              expanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Column(
                children: [
                  for (var index = 0; index < filtered.take(250).length; index++) ...[
                    if (index > 0) const M3EDivider(),
                    Builder(builder: (context) {
                      final item = filtered[index];
                      final status = _text(item['status'], 'info');
                      final time = item['time'] is num
                          ? DateTime.fromMillisecondsSinceEpoch((item['time'] as num).toInt())
                          : null;
                      final color = statusColor(status);
                      return M3EListItem(
                        headline: _text(item['message'], 'Automation event'),
                        supportingText: (time == null ? '' : _dateLabel(time) + ' · ') + status,
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.12),
                          child: Icon(_statusIcon(status), color: color),
                        ),
                        onTap: () => _showJsonDetail(context, 'Run details', item),
                      );
                    }),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _settingsPage() {
    return ListView(
      key: const ValueKey<String>('settings-page-list'),
      controller: _settingsScrollController,
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
      children: [
        Text('Settings', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        _toolGroup('Automation', [
          _ToolItem(Icons.tune_rounded, 'Variables', '', () => _openTool('variables')),
          _ToolItem(Icons.text_fields_rounded, 'Text groups', '', () => _openTool('textGroups')),
          _ToolItem(Icons.center_focus_strong_rounded, 'Recognition', '', () => _openTool('recognitionLibrary')),
          _ToolItem(Icons.folder_open_rounded, 'Folders', '', () => _openTool('foldersAndSchedules')),
          _ToolItem(Icons.checklist_rounded, 'Daily tasks', '', () => _openTool('dailyTasks')),
        ]),
        const SizedBox(height: 20),
        _toolGroup('App', [
          _ToolItem(Icons.palette_outlined, 'Appearance', '', () => _openTool('settings')),
          _ToolItem(Icons.widgets_outlined, 'Floating controls', '', _floating),
          _ToolItem(Icons.backup_outlined, 'Backup', '', () => _openTool('backup')),
          _ToolItem(Icons.security_outlined, 'Permissions', '', () => _openTool('permissions')),
        ]),
        const SizedBox(height: 20),
        _toolGroup('About', [
          _ToolItem(
            Icons.info_outline_rounded,
            'About Mila',
            '',
            () => showAboutDialog(
              context: context,
              applicationName: 'Mila Agent',
              applicationVersion: '2.11.0',
              applicationIcon: const Icon(Icons.ads_click_rounded),
              children: const [
                Text('User-controlled automation runs locally after Android permissions are granted.'),
                SizedBox(height: 8),
                Text('Mila does not silently grant permissions or bypass the lock screen.'),
              ],
            ),
          ),
        ]),
      ],
    );
  }

  Widget _aboutPage() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        M3ECard(
          variant: M3ECardVariant.filled,
          expanded: true,
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Icon(Icons.ads_click_rounded, size: 34, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(height: 14),
              Text('Mila Agent', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('Screen automation and task runner', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 16),
              const M3EDivider(),
              M3EListItem(
                leading: const Icon(Icons.touch_app_outlined),
                headline: 'User-controlled automation',
                supportingText: 'Clicks, gestures, task sequences and screen recognition run locally after Android permissions are granted.',
              ),
              const M3EDivider(),
              M3EListItem(
                leading: const Icon(Icons.privacy_tip_outlined),
                headline: 'Privacy',
                supportingText: 'Android permission prompts remain under your control. Mila does not silently grant permissions or bypass the lock screen.',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _toolGroup(String title, List<_ToolItem> items) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: scheme.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 9),
        LayoutBuilder(
          builder: (context, constraints) {
            final width = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: items.map((item) => SizedBox(
                width: width,
                child: M3ECard(variant: M3ECardVariant.filled, expanded: true, onPressed: item.onTap, padding: const EdgeInsets.fromLTRB(13, 14, 10, 13),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(item.icon, size: 22, color: scheme.primary),
                          const SizedBox(height: 11),
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                ),
              )).toList(),
            );
          },
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, String action, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        TextButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.arrow_forward_rounded, size: 16),
          label: Text(action),
          style: TextButton.styleFrom(foregroundColor: scheme.primary),
        ),
      ],
    );
  }
}

class _MilaGuideStep {
  const _MilaGuideStep(this.icon, this.title, this.detail);
  final IconData icon;
  final String title;
  final String detail;
}

class _MilaGuideDialog extends StatefulWidget {
  const _MilaGuideDialog({required this.tab});
  final int tab;

  @override
  State<_MilaGuideDialog> createState() => _MilaGuideDialogState();
}

class _MilaGuideDialogState extends State<_MilaGuideDialog> {
  int _index = 0;

  List<_MilaGuideStep> get _steps {
    switch (widget.tab) {
      case 0:
        return const [
          _MilaGuideStep(Icons.verified_user_outlined, 'Check access', 'Use the permission status to enable Mila when Android asks for Accessibility access.'),
          _MilaGuideStep(Icons.touch_app_outlined, 'Open a task', 'Tap a recent task to open its action list. Home never starts a task.'),
          _MilaGuideStep(Icons.history_rounded, 'Review activity', 'Open Task record to inspect previous runs and their outcomes.'),
        ];
      case 1:
        return const [
          _MilaGuideStep(Icons.add_circle_outline_rounded, 'Create a task', 'Create one task, then add actions to its numbered list.'),
          _MilaGuideStep(Icons.ads_click_rounded, 'Choose a target', 'For a tap or recognition action, use Pick and select the visible item or area.'),
          _MilaGuideStep(Icons.tune_rounded, 'Set behavior', 'Expand an action for timing, retry, condition, success and failure settings.'),
          _MilaGuideStep(Icons.play_circle_outline_rounded, 'Review and run', 'Check missing targets and permissions before running. Folders, favourites, import and history are available here.'),
        ];
      case 2:
        return const [
          _MilaGuideStep(Icons.settings_input_component_rounded, 'Connect a model', 'AI is optional. Add your HTTPS endpoint, model and key in AI Chat settings.'),
          _MilaGuideStep(Icons.chat_bubble_outline_rounded, 'Describe a task', 'Ask for an automation or choose an existing task to edit.'),
          _MilaGuideStep(Icons.fact_check_outlined, 'Review the plan', 'AI-generated actions are checked against Mila’s action list. Targets that need picking stay disabled until you review them.'),
        ];
      default:
        return const [
          _MilaGuideStep(Icons.security_rounded, 'Permissions', 'Grant Accessibility, screen capture, notification and overlay access only when the feature needs them.'),
          _MilaGuideStep(Icons.timer_outlined, 'Defaults', 'Set common delays, gesture timing, retries and task safety limits.'),
          _MilaGuideStep(Icons.palette_outlined, 'Appearance', 'Choose a palette and adjust the floating controller size and position.'),
          _MilaGuideStep(Icons.privacy_tip_outlined, 'Privacy', 'Screen frames are processed locally by default. Remote requests require your configured endpoint and consent.'),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    final step = steps[_index];
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
      contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      title: Row(
        children: [
          const Expanded(child: Text('Guide')),
          IconButton(
            tooltip: 'Close guide',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(step.icon, size: 34, color: Theme.of(context).colorScheme.onSecondaryContainer),
            ),
            const SizedBox(height: 16),
            Text(step.title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 7),
            Text(step.detail, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.4)),
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List<Widget>.generate(steps.length, (i) => Container(
                width: i == _index ? 18 : 6,
                height: 6,
                margin: const EdgeInsets.symmetric(horizontal: 3),
                decoration: BoxDecoration(
                  color: i == _index
                      ? Theme.of(context).colorScheme.primary
                      : Theme.of(context).colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(9),
                ),
              )),
            ),
            const SizedBox(height: 4),
            Text('${_index + 1} / ${steps.length}', style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _index == 0 ? null : () => setState(() => _index--),
          child: const Text('Back'),
        ),
        FilledButton(
          onPressed: () {
            if (_index == steps.length - 1) {
              Navigator.pop(context);
            } else {
              setState(() => _index++);
            }
          },
          child: Text(_index == steps.length - 1 ? 'Done' : 'Next'),
        ),
      ],
    );
  }
}

class _AiChatPage extends StatefulWidget {
  const _AiChatPage({
    required this.tasks,
    required this.actionCatalog,
    required this.onApply,
  });

  final List<Map<String, dynamic>> tasks;
  final List<Map<String, dynamic>> actionCatalog;
  final Future<void> Function(Map<String, dynamic>) onApply;

  @override
  State<_AiChatPage> createState() => _AiChatPageState();
}

class _AiChatPageState extends State<_AiChatPage> {
  final TextEditingController _composer = TextEditingController();
  final List<Map<String, String>> _messages = <Map<String, String>>[];
  Map<String, dynamic> _settings = <String, dynamic>{};
  Map<String, dynamic>? _draft;
  String? _selectedTaskId;
  bool _loading = false;
  bool _settingsLoading = true;
  bool _shareScreenNextMessage = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final value = await MilaNative.getAiChatSettings();
      if (mounted) setState(() {
        _settings = value;
        _settingsLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _settingsLoading = false);
    }
  }

  Future<void> _configure() async {
    final endpoint = TextEditingController(
      text: _text(_settings['endpoint'], 'https://api.openai.com/v1/chat/completions'),
    );
    final model = TextEditingController(text: _text(_settings['model']));
    final token = TextEditingController();
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('AI connection'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: endpoint,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'HTTPS chat-completions endpoint',
                    hintText: 'https://api.openai.com/v1/chat/completions',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: model,
                  decoration: const InputDecoration(labelText: 'Model'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: token,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: _bool(_settings['tokenConfigured'])
                        ? 'API key · saved · leave blank to keep'
                        : 'API key',
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'HTTPS only. The API key is encrypted with Android Keystore and is never returned to the app UI.',
                  style: TextStyle(fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
        ],
      ),
    );
    if (accepted == true) {
      try {
        final saved = await MilaNative.saveAiChatSettings(
          endpoint.text.trim(),
          model.text.trim(),
          token.text,
        );
        if (mounted) setState(() => _settings = saved);
      } catch (error) {
        if (mounted) _showMessage(context, 'Could not save AI settings: ' + error.toString());
      }
    }
    endpoint.dispose();
    model.dispose();
    token.clear();
    token.dispose();
  }

  Future<void> _toggleScreenContext() async {
    if (_shareScreenNextMessage) {
      setState(() => _shareScreenNextMessage = false);
      return;
    }
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Share one screen image?'),
        content: const Text(
          'The next AI request will include one screenshot of your current screen. '
          'It is sent to the AI endpoint configured in Mila. Hide private information first. '
          'Android will ask for screen-capture permission if it is not already active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Allow once'),
          ),
        ],
      ),
    );
    if (accepted == true && mounted) {
      setState(() => _shareScreenNextMessage = true);
    }
  }

  Future<void> _send() async {
    final prompt = _composer.text.trim();
    if (prompt.isEmpty || _loading) return;
    if (!_bool(_settings['configured'])) {
      await _configure();
      if (!_bool(_settings['configured'])) return;
    }

    final selected = widget.tasks.where((task) => _text(task['id']) == _selectedTaskId).firstOrNull;
    final contextTask = selected == null
        ? <String, dynamic>{
            'id': 'task-' + DateTime.now().microsecondsSinceEpoch.toString(),
            'name': 'New automation',
            'enabled': true,
            'repeat': 1,
            'priority': 0,
            'max_runtime_seconds': 0,
            'max_action_executions': 0,
            'steps': <dynamic>[],
            'triggers': <dynamic>[],
          }
        : _copyMap(selected);

    setState(() {
      _messages.add(<String, String>{'role': 'user', 'content': prompt});
      _composer.clear();
      _loading = true;
      _draft = null;
    });

    try {
      final includeScreen = _shareScreenNextMessage;
      final screenshot = includeScreen
          ? await MilaNative.pickScreenColorFrame()
          : null;
      if (includeScreen && mounted) {
        setState(() => _shareScreenNextMessage = false);
      }
      if (includeScreen && screenshot == null) {
        throw StateError('Screen capture was not granted. No screenshot was sent.');
      }
      final history = _messages.length > 1
          ? _messages.take(_messages.length - 1).toList(growable: false)
          : const <Map<String, String>>[];
      final response = await MilaNative.sendAiChatMessage(
        prompt,
        contextTask,
        widget.actionCatalog,
        history: history,
        screenSnapshot: screenshot,
      );
      final reply = _text(response['reply'], 'The AI service returned no reply.');
      Map<String, dynamic>? candidate;
      if (response['task'] is Map) {
        candidate = Map<String, dynamic>.from(response['task'] as Map);
        final rawSteps = candidate['steps'];
        if (rawSteps is! List) {
          throw const FormatException('The AI task plan has no ordered action list.');
        }
        final allowedTypes = widget.actionCatalog.map((item) => _text(item['type'])).toSet();
        final steps = <Map<String, dynamic>>[];
        for (var i = 0; i < rawSteps.length; i++) {
          if (rawSteps[i] is! Map) continue;
          final step = Map<String, dynamic>.from(rawSteps[i] as Map);
          final type = _text(step['type']);
          if (!allowedTypes.contains(type)) {
            throw FormatException('The AI returned an unsupported action type: ' + type);
          }
          step['id'] ??= 'ai-' + DateTime.now().microsecondsSinceEpoch.toString() + '-' + i.toString();
          const targetTypes = <String>{
            'tap', 'tap_text', 'tap_button', 'repeat_click', 'random_tap',
            'area_click', 'if_image', 'tap_image', 'if_color', 'tap_color',
            'if_ocr_text', 'tap_ocr_text',
            'ai_screen_check', 'ai_read_value', 'ai_find_tap',
            'ai_find_double_tap', 'ai_find_long_press',
            'ai_find_scroll_down', 'ai_find_scroll_up', 'ai_find_tap_all',
          };
          final needsTarget = type.startsWith('ai_')
              ? _text(step['ai_prompt']).trim().isEmpty
              : targetTypes.contains(type) &&
                  step['target'] == null && step['target_text'] == null &&
                  step['x'] == null && step['ai_prompt'] == null;
          if (type.startsWith('ai_')) {
            // Model-proposed AI screen steps stay disabled until the user opens
            // the editor and explicitly approves sending screenshots.
            step['allow_ai_screen_upload'] = false;
            step['enabled'] = false;
            step['needs_target'] = needsTarget;
          } else if (needsTarget) {
            step['needs_target'] = true;
            step['enabled'] = false;
          } else {
            step['enabled'] ??= true;
          }
          steps.add(step);
        }
        if (steps.isEmpty) throw const FormatException('The AI plan contains no valid actions.');
        candidate['steps'] = steps;
        candidate['id'] ??= contextTask['id'];
        candidate['name'] = _text(candidate['name'], _text(contextTask['name'], 'AI automation'));
        candidate['enabled'] ??= true;
        candidate['repeat'] ??= 1;
        candidate['priority'] ??= 0;
        candidate['max_runtime_seconds'] ??= 0;
        candidate['max_action_executions'] ??= 0;
        candidate['triggers'] ??= contextTask['triggers'] ?? <dynamic>[];
        candidate['created_at'] ??= contextTask['created_at'] ?? DateTime.now().millisecondsSinceEpoch;
      }
      if (!mounted) return;
      setState(() {
        _messages.add(<String, String>{'role': 'assistant', 'content': reply});
        _draft = candidate;
      });
    } catch (error) {
      if (mounted) {
        setState(() => _messages.add(<String, String>{
          'role': 'assistant',
          'content': 'Could not create a verified task plan: ' + error.toString(),
        }));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _applyDraft() async {
    final draft = _draft;
    if (draft == null) return;
    await widget.onApply(_copyMap(draft));
    if (mounted) setState(() => _draft = null);
  }

  Future<void> _chooseTaskContext() async {
    final selected = await showModalBottomSheet<String?>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 14),
              child: Text('AI task context', style: Theme.of(sheetContext).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            M3EListItem(
              headline: 'New automation',
              supportingText: 'Start a fresh task draft',
              leading: const Icon(Icons.add_circle_outline_rounded),
              onTap: () => Navigator.pop(sheetContext, ''),
            ),
            for (final task in widget.tasks)
              M3EListItem(
                headline: _text(task['name'], 'Automation'),
                supportingText: _mapList(task['steps']).length.toString() + ' steps',
                leading: const Icon(Icons.account_tree_rounded),
                trailing: _text(task['id']) == _selectedTaskId ? const Icon(Icons.check_circle_rounded) : null,
                onTap: () => Navigator.pop(sheetContext, _text(task['id'])),
              ),
          ],
        ),
      ),
    );
    if (selected != null && mounted) setState(() => _selectedTaskId = selected.isEmpty ? null : selected);
  }

  void _useSuggestion(String prompt) {
    setState(() {
      _composer.text = prompt;
      _composer.selection = TextSelection.collapsed(offset: prompt.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final configured = _bool(_settings['configured']);
    final selectedTask = widget.tasks.where((task) => _text(task['id']) == _selectedTaskId).firstOrNull;
    final scheme = Theme.of(context).colorScheme;
    final messages = _messages;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 5, 12, 7),
          child: Row(
            children: [
              M3EChip(
                label: configured ? 'AI connected' : 'AI optional',
                type: M3EChipType.filter,
                selected: configured,
                onPressed: _settingsLoading ? null : _configure,
              ),
              const Spacer(),
              if (widget.tasks.isNotEmpty)
                M3EChip(
                  label: selectedTask == null ? 'New task' : _text(selectedTask['name'], 'Task'),
                  type: M3EChipType.filter,
                  selected: selectedTask != null,
                  onPressed: _chooseTaskContext,
                ),
              const SizedBox(width: 4),
              Tooltip(
                message: _shareScreenNextMessage
                    ? 'Remove screenshot from next prompt'
                    : 'Include one screenshot in next prompt',
                child: M3EIconButton(
                  tooltip: '',
                  onPressed: _loading ? null : _toggleScreenContext,
                  icon: Icon(_shareScreenNextMessage
                      ? Icons.screen_share_rounded
                      : Icons.screenshot_monitor_outlined),
                  variant: _shareScreenNextMessage
                      ? M3EIconButtonVariant.filled
                      : M3EIconButtonVariant.standard,
                ),
              ),
              const SizedBox(width: 2),
              Tooltip(
                message: 'AI settings',
                child: M3EIconButton(
                  tooltip: '',
                  onPressed: _settingsLoading ? null : _configure,
                  icon: const Icon(Icons.tune_rounded),
                  variant: M3EIconButtonVariant.standard,
                ),
              ),
            ],
          ),
        ),
        if (!configured)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: M3ECard(
              variant: M3ECardVariant.filled,
              expanded: true,
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              onPressed: _settingsLoading ? null : _configure,
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: scheme.tertiaryContainer, borderRadius: const BorderRadius.all(Radius.circular(15))),
                    child: Icon(Icons.auto_awesome_rounded, color: scheme.onTertiaryContainer),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Connect your AI model', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                        Text('Use AI to build and refine task drafts.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded),
                ],
              ),
            ),
          ),
        Expanded(
          child: messages.isEmpty
              ? ListView(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 20),
                  children: [
                    Center(
                      child: Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: const BorderRadius.all(Radius.circular(28))),
                        child: Icon(Icons.auto_awesome_rounded, size: 38, color: scheme.onPrimaryContainer),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text('Build with Mila', textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    Text(
                      'Describe the job. Mila prepares an editable automation draft.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    Text('TRY A TASK', style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant, fontWeight: FontWeight.w800, letterSpacing: 1.0,
                    )),
                    const SizedBox(height: 9),
                    M3ECard(
                      variant: M3ECardVariant.outlined,
                      expanded: true,
                      padding: const EdgeInsets.all(6),
                      child: Column(
                        children: [
                          M3EListItem(
                            headline: 'Tap a button when it appears',
                            supportingText: 'Screen recognition · wait condition · tap',
                            leading: const Icon(Icons.ads_click_rounded),
                            onTap: () => _useSuggestion('Wait until the Continue button is visible, then tap it once.'),
                          ),
                          const M3EDivider(inset: M3EDividerInset.middle),
                          M3EListItem(
                            headline: 'Repeat a screen workflow',
                            supportingText: 'Find target · repeat · stop condition',
                            leading: const Icon(Icons.repeat_rounded),
                            onTap: () => _useSuggestion('Find the Submit button and tap it repeatedly, stopping when the Success message appears.'),
                          ),
                          const M3EDivider(inset: M3EDividerInset.middle),
                          M3EListItem(
                            headline: 'Paste from a saved text list',
                            supportingText: 'Sequential paste · shared cursor',
                            leading: const Icon(Icons.playlist_add_rounded),
                            onTap: () => _useSuggestion('Choose my saved text list and paste one next message into the selected field each time.'),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
                  itemCount: messages.length + (_draft == null ? 0 : 1),
                  itemBuilder: (context, index) {
                    if (_draft != null && index == messages.length) {
                      final steps = _mapList(_draft!['steps']);
                      final needsReview = steps.where((step) =>
                          step['needs_target'] == true ||
                          (step['type'].toString().startsWith('ai_') && step['allow_ai_screen_upload'] != true)).length;
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: M3ECard(
                          variant: M3ECardVariant.elevated,
                          expanded: true,
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(Icons.fact_check_rounded, color: scheme.primary, size: 22),
                                  const SizedBox(width: 9),
                                  Expanded(child: Text(_text(_draft!['name'], 'Automation draft'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
                                  Text(needsReview == 0 ? 'READY' : 'REVIEW', style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: needsReview == 0 ? scheme.tertiary : scheme.error, fontWeight: FontWeight.w800)),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(steps.length.toString() + ' actions · ' + (needsReview == 0 ? 'ready to review' : needsReview.toString() + ' need review'),
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                              const SizedBox(height: 10),
                              for (var i = 0; i < steps.take(6).length; i++) ...[
                                if (i > 0) const M3EDivider(inset: M3EDividerInset.middle),
                                M3EListItem(
                                  headline: _text(steps[i]['type']).replaceAll('_', ' '),
                                  supportingText: _text(steps[i]['ai_prompt'], _text(steps[i]['target_text'], _text(steps[i]['target'], 'Target review in editor'))),
                                  leading: Icon(Icons.bolt_rounded, color: scheme.primary),
                                ),
                              ],
                              if (steps.length > 6)
                                Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text('+ ' + (steps.length - 6).toString() + ' more actions', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                                ),
                              const SizedBox(height: 12),
                              M3EButton.filled(
                                onPressed: _applyDraft,
                                icon: const Icon(Icons.edit_note_rounded),
                                child: const Text('Review automation'),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final message = messages[index];
                    final isUser = message['role'] == 'user';
                    return Align(
                      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: M3ECard(
                            variant: isUser ? M3ECardVariant.filled : M3ECardVariant.outlined,
                            expanded: true,
                            padding: const EdgeInsets.all(13),
                            child: Text(message['content'] ?? ''),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: M3ETextField(
                    controller: _composer,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    placeholder: 'Ask Mila to build an automation',
                    leading: const Icon(Icons.chat_bubble_outline_rounded),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                M3EIconButton(
                  onPressed: _loading ? null : _send,
                  icon: const Icon(Icons.arrow_upward_rounded),
                  tooltip: 'Send',
                  variant: M3EIconButtonVariant.filled,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

}


class _MiniActionPathPainter extends CustomPainter {
  const _MiniActionPathPainter({required this.points, required this.color});

  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    var minX = points.first.dx;
    var maxX = points.first.dx;
    var minY = points.first.dy;
    var maxY = points.first.dy;
    for (final point in points.skip(1)) {
      if (point.dx < minX) minX = point.dx;
      if (point.dx > maxX) maxX = point.dx;
      if (point.dy < minY) minY = point.dy;
      if (point.dy > maxY) maxY = point.dy;
    }
    final dx = maxX - minX == 0 ? 1.0 : maxX - minX;
    final dy = maxY - minY == 0 ? 1.0 : maxY - minY;
    const inset = 5.0;
    Offset mapPoint(Offset point) => Offset(
      inset + (point.dx - minX) / dx * (size.width - inset * 2),
      inset + (point.dy - minY) / dy * (size.height - inset * 2),
    );
    final first = mapPoint(points.first);
    final path = Path()..moveTo(first.dx, first.dy);
    for (final point in points.skip(1)) {
      final mapped = mapPoint(point);
      path.lineTo(mapped.dx, mapped.dy);
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
    canvas.drawCircle(first, 3, Paint()..color = color);
    canvas.drawCircle(mapPoint(points.last), 3, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _MiniActionPathPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}

class _AutomationEditorPage extends StatefulWidget {
  const _AutomationEditorPage({this.task, this.initialActionType});

  final Map<String, dynamic>? task;
  final String? initialActionType;

  @override
  State<_AutomationEditorPage> createState() => _AutomationEditorPageState();
}

class _AutomationEditorPageState extends State<_AutomationEditorPage> {
  late Map<String, dynamic> _task;
  late List<Map<String, dynamic>> _steps;
  late List<Map<String, dynamic>> _triggers;
  List<Map<String, dynamic>> _catalog = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _savedTasks = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _templates = <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _recognitionAssets = <Map<String, dynamic>>[];
  List<String> _recognitionGroups = <String>['Default'];
  bool _loading = true;
  bool _saving = false;
  bool _repeatUntilStopped = false;
  final GlobalKey<_TaskConfigListPageState> _stepListKey = GlobalKey<_TaskConfigListPageState>();

  late final TextEditingController _name;
  late final TextEditingController _folder;
  late final TextEditingController _repeat;
  late final TextEditingController _priority;
  late final TextEditingController _maxRuntime;
  late final TextEditingController _maxActions;
  late final TextEditingController _successVariable;
  late final TextEditingController _successValue;

  bool _favorite = false;
  bool _retainVariables = true;
  bool _resetTemporary = false;
  bool _dailyRequired = false;
  bool _stopAfterSuccess = false;
  bool _notifyResult = true;
  bool _saveResultScreenshot = false;
  bool _enabled = true;
  String _successCheckType = 'variable';
  String _successOperator = 'equals';

  @override
  void initState() {
    super.initState();
    _task = widget.task == null
        ? <String, dynamic>{
            'id': 'task-' + DateTime.now().microsecondsSinceEpoch.toString(),
            'name': 'My automation',
            'enabled': true,
            'repeat': 1,
            'priority': 0,
            'max_runtime_seconds': 0,
            'max_action_executions': 0,
            'steps': <dynamic>[],
            'triggers': <dynamic>[],
          }
        : _copyMap(widget.task!);
    _steps = _mapList(_task['steps']).map(_copyMap).toList();
    _triggers = _mapList(_task['triggers']).map(_copyMap).toList();
    _name = TextEditingController(text: _text(_task['name'], 'My automation'));
    _folder = TextEditingController(text: _text(_task['folder']));
    _repeat = TextEditingController(text: _text(_task['repeat'], '1'));
    _priority = TextEditingController(text: _text(_task['priority'], '0'));
    _maxRuntime = TextEditingController(text: _text(_task['max_runtime_seconds'], '0'));
    _maxActions = TextEditingController(text: _text(_task['max_action_executions'], '0'));
    _successVariable = TextEditingController(text: _text(_task['success_check_var']));
    _successValue = TextEditingController(text: _text(_task['success_check_value'], 'true'));
    _favorite = _bool(_task['favorite']);
    _repeatUntilStopped = _bool(_task['repeat_until_stopped']);
    _retainVariables = _bool(_task['retain_variables'], true);
    _resetTemporary = _bool(_task['reset_temporary_variables']);
    _dailyRequired = _bool(_task['daily_required']);
    _stopAfterSuccess = _bool(_task['stop_after_success']);
    _notifyResult = _bool(_task['notify_result'], true);
    _saveResultScreenshot = _bool(_task['save_result_screenshot']);
    _enabled = _bool(_task['enabled'], true);
    _successCheckType = _text(_task['success_check_type'], 'variable');
    _successOperator = _text(_task['success_check_operator'], 'equals');
    _loadCatalog();
  }

  @override
  void dispose() {
    _name.dispose();
    _folder.dispose();
    _repeat.dispose();
    _priority.dispose();
    _maxRuntime.dispose();
    _maxActions.dispose();
    _successVariable.dispose();
    _successValue.dispose();
    super.dispose();
  }

  Future<void> _loadCatalog() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() {
        _catalog = _mapList(data['actionCatalog']);
        _savedTasks = _mapList(data['tasks']);
        _templates = _mapList(data['actionGroupTemplates']);
        _recognitionAssets = _mapList(data['recognitionAssets']);
        _recognitionGroups = (data['assetGroups'] is List
            ? (data['assetGroups'] as List).map((e) => _text(e)).toList()
            : <String>['Default']);
        if (_recognitionGroups.isEmpty) _recognitionGroups = <String>['Default'];
        _loading = false;
      });
      if (widget.initialActionType != null && !_initialActionOpened) {
        _initialActionOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openTaskConfiguration(initialActionType: widget.initialActionType);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _initialActionOpened = false;

  String _label(String type) {
    for (final action in _catalog) {
      if (_text(action['type']) == type) return _text(action['label'], type);
    }
    return type.replaceAll('_', ' ');
  }

  Map<String, dynamic> _taskDefaultValues(String type) {
    switch (type) {
      case 'tap':
        return <String, dynamic>{'duration_ms': 65};
      case 'double_tap':
        return <String, dynamic>{'duration_ms': 45};
      case 'long_press':
        return <String, dynamic>{'duration_ms': 600};
      case 'swipe':
        return <String, dynamic>{'duration_ms': 400};
      case 'repeat_click':
        return <String, dynamic>{'count': 3, 'duration_ms': 45, 'interval_ms': 90};
      default:
        return <String, dynamic>{};
    }
  }

  IconData _taskActionIcon(String type) {
    if (type.contains('tap') || type.contains('click') || type.contains('press')) {
      return Icons.touch_app_rounded;
    }
    if (type.contains('swipe') || type.contains('scroll')) return Icons.swipe_rounded;
    if (type.contains('text') || type.contains('paste') || type.contains('input')) {
      return Icons.text_fields_rounded;
    }
    if (type.contains('image') || type.contains('color') || type.contains('ocr')) {
      return Icons.center_focus_strong_rounded;
    }
    if (type.contains('wait') || type.contains('time')) return Icons.timer_outlined;
    if (type.contains('jump') || type.contains('loop') || type.startsWith('if_')) {
      return Icons.alt_route_rounded;
    }
    return Icons.bolt_rounded;
  }

  Future<void> _openTaskConfiguration({String? initialActionType}) async {
    if (initialActionType != null && mounted) {
      await _stepListKey.currentState?._addAction(initialActionType);
    }
  }

  Future<void> _addTrigger() async {
    final trigger = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => const _TriggerEditorDialog(),
    );
    if (trigger != null && mounted) {
      setState(() => _triggers.add(trigger));
    }
  }

  Future<void> _editTrigger(int index) async {
    final updated = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _TriggerEditorDialog(initial: _copyMap(_triggers[index])),
    );
    if (updated != null && mounted) setState(() => _triggers[index] = updated);
  }

  Future<void> _save() async {
    _steps = _stepListKey.currentState?.currentSteps ?? _steps;
    if (_name.text.trim().isEmpty) {
      _showMessage(context, 'Enter an automation name');
      return;
    }
    if (_steps.isEmpty) {
      _showMessage(context, 'Add at least one action first');
      return;
    }
    setState(() => _saving = true);
    _task['name'] = _name.text.trim();
    _task['folder'] = _folder.text.trim();
    _task['repeat'] = _repeatUntilStopped ? 1 : _int(_repeat.text, 1).clamp(1, 999);
    _task['repeat_until_stopped'] = _repeatUntilStopped;
    _task['priority'] = _int(_priority.text).clamp(0, 100);
    _task['max_runtime_seconds'] = _int(_maxRuntime.text).clamp(0, 86400);
    _task['max_action_executions'] = _int(_maxActions.text).clamp(0, 50000);
    _task['favorite'] = _favorite;
    _task['retain_variables'] = _retainVariables;
    _task['reset_temporary_variables'] = _resetTemporary;
    _task['daily_required'] = _dailyRequired;
    _task['stop_after_success'] = _stopAfterSuccess;
    _task['notify_result'] = _notifyResult;
    _task['save_result_screenshot'] = _saveResultScreenshot;
    _task['enabled'] = _enabled;
    _task['steps'] = _steps;
    _task['triggers'] = _triggers;
    _task['on_task_success_actions'] ??= <dynamic>[];
    _task['on_task_failure_actions'] ??= <dynamic>[];
    _task['success_check_type'] = _successCheckType;
    _task['success_check_var'] = _successVariable.text.trim();
    _task['success_check_value'] = _successValue.text;
    _task['success_check_operator'] = _successOperator;
    if (!_task.containsKey('created_at')) _task['created_at'] = DateTime.now().millisecondsSinceEpoch;
    _task['updated_at'] = DateTime.now().millisecondsSinceEpoch;
    try {
      await MilaNative.saveTask(_task);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save automation: ' + error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showTaskSettings() async {
    var favorite = _favorite;
    var enabled = _enabled;
    var repeatUntilStopped = _repeatUntilStopped;
    var dailyRequired = _dailyRequired;
    var notifyResult = _notifyResult;
    var saveScreenshot = _saveResultScreenshot;
    var repeatCount = <int>[1, 3, 5, 10].contains(_int(_repeat.text, 1)) ? _int(_repeat.text, 1) : 1;
    var taskSuccessActions = _mapList(_task['on_task_success_actions']);
    var taskFailureActions = _mapList(_task['on_task_failure_actions']);
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 2, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Task settings',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _folder,
                    decoration: const InputDecoration(
                      labelText: 'Folder',
                      prefixIcon: Icon(Icons.folder_outlined),
                    ),
                  ),
                  M3EListItem(
                    headline: 'Enabled',
                    supportingText: 'Allow this automation to run.',
                    trailing: M3ESwitch(
                      value: enabled,
                      semanticLabel: 'Enabled',
                      onChanged: (value) => setSheetState(() => enabled = value),
                    ),
                  ),
                  M3EListItem(
                    headline: 'Favourite',
                    supportingText: 'Keep this automation easy to find.',
                    trailing: M3ESwitch(
                      value: favorite,
                      semanticLabel: 'Favourite',
                      onChanged: (value) => setSheetState(() => favorite = value),
                    ),
                  ),
                  const M3EDivider(),
                  DropdownButtonFormField<int>(
                    value: repeatCount,
                    decoration: const InputDecoration(labelText: 'Repeat'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('Once')),
                      DropdownMenuItem(value: 3, child: Text('3 times')),
                      DropdownMenuItem(value: 5, child: Text('5 times')),
                      DropdownMenuItem(value: 10, child: Text('10 times')),
                    ],
                    onChanged: repeatUntilStopped
                        ? null
                        : (value) => setSheetState(() => repeatCount = value ?? 1),
                  ),
                  M3EListItem(
                    headline: 'Infinity',
                    supportingText: 'Keep running until you stop the automation.',
                    trailing: M3ESwitch(value: repeatUntilStopped, semanticLabel: 'Infinity',
                      onChanged: (value) => setSheetState(() => repeatUntilStopped = value)),
                  ),
                  M3EListItem(
                    headline: 'Run once each day',
                    trailing: M3ESwitch(value: dailyRequired, semanticLabel: 'Run once each day',
                      onChanged: (value) => setSheetState(() => dailyRequired = value)),
                  ),
                  M3EListItem(
                    headline: 'Notify when finished',
                    trailing: M3ESwitch(value: notifyResult, semanticLabel: 'Notify when finished',
                      onChanged: (value) => setSheetState(() => notifyResult = value)),
                  ),
                  M3EListItem(
                    headline: 'Save screenshot in History',
                    supportingText: 'Store a screenshot with the run result.',
                    trailing: M3ESwitch(value: saveScreenshot, semanticLabel: 'Save screenshot in History',
                      onChanged: (value) => setSheetState(() => saveScreenshot = value)),
                  ),
                  Material(color: Colors.transparent, child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('After task succeeds'),
                    subtitle: Text(taskSuccessActions.length.toString() + ' actions'),
                    children: [
                      _NestedActionSequenceEditor(
                        key: const ValueKey<String>('task-success-actions'),
                        title: 'Success actions',
                        taskId: _text(_task['id']),
                        catalog: _catalog,
                        recognitionAssets: _recognitionAssets,
                        recognitionGroups: _recognitionGroups,
                        initial: taskSuccessActions,
                        defaultValues: _taskDefaultValues,
                        labelFor: _label,
                        iconFor: _taskActionIcon,
                        onChanged: (items) => setSheetState(() => taskSuccessActions = items),
                      ),
                    ],
                  )),
                  Material(color: Colors.transparent, child: ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: const Text('After task fails'),
                    subtitle: Text(taskFailureActions.length.toString() + ' actions'),
                    children: [
                      _NestedActionSequenceEditor(
                        key: const ValueKey<String>('task-failure-actions'),
                        title: 'Failure actions',
                        taskId: _text(_task['id']),
                        catalog: _catalog,
                        recognitionAssets: _recognitionAssets,
                        recognitionGroups: _recognitionGroups,
                        initial: taskFailureActions,
                        defaultValues: _taskDefaultValues,
                        labelFor: _label,
                        iconFor: _taskActionIcon,
                        onChanged: (items) => setSheetState(() => taskFailureActions = items),
                      ),
                    ],
                  )),
                  const SizedBox(height: 10),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheetContext, true),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (result == true && mounted) {
      setState(() {
        _favorite = favorite;
        _enabled = enabled;
        _repeatUntilStopped = repeatUntilStopped;
        _repeat.text = repeatCount.toString();
        _dailyRequired = dailyRequired;
        _notifyResult = notifyResult;
        _saveResultScreenshot = saveScreenshot;
        _task['on_task_success_actions'] = taskSuccessActions;
        _task['on_task_failure_actions'] = taskFailureActions;
      });
    }
  }

  Widget _taskSwitch(String label, bool value, ValueChanged<bool> change) {
    return M3EListItem(
      headline: label,
      trailing: M3ESwitch(
        value: value,
        semanticLabel: label,
        onChanged: change,
      ),
    );
  }

  Widget _field(String label, TextEditingController controller, {bool number = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: M3EAppBar.top(
        leading: Tooltip(message: 'Back', child: M3EIconButton(icon: const Icon(Icons.arrow_back_rounded), tooltip: 'Back', variant: M3EIconButtonVariant.standard, onPressed: () => Navigator.of(context).maybePop())),
        title: TextField(
          controller: _name,
          textInputAction: TextInputAction.done,
          maxLines: 1,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          decoration: const InputDecoration(
            hintText: 'Automation name',
            border: InputBorder.none,
            isDense: true,
          ),
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More editor actions',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              switch (value) {
                case 'undo':
                  _stepListKey.currentState?._undo();
                case 'redo':
                  _stepListKey.currentState?._redo();
                case 'settings':
                  _showTaskSettings();
              }
            },
            itemBuilder: (_) => const <PopupMenuEntry<String>>[
              PopupMenuItem(value: 'undo', child: Text('Undo')),
              PopupMenuItem(value: 'redo', child: Text('Redo')),
              PopupMenuDivider(),
              PopupMenuItem(value: 'settings', child: Text('Task settings')),
            ],
          ),
          M3EIconButton(
            tooltip: 'Save automation',
            variant: M3EIconButtonVariant.filled,
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.save_rounded),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _TaskConfigListPage(
              key: _stepListKey,
              taskId: _text(_task['id']),
              initialSteps: _steps,
              catalog: _catalog,
              savedTasks: _savedTasks,
              templates: _templates,
              recognitionAssets: _recognitionAssets,
              recognitionGroups: _recognitionGroups,
            ),
    );
  }

  Widget _sectionCard(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _jsonField(String label, TextEditingController controller) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(
          labelText: label,
          alignLabelWithHint: true,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  String _stepSummary(Map<String, dynamic> step) {
    final parts = <String>[];
    if (_text(step['target']).isNotEmpty) parts.add(_text(step['target']));
    if (step.containsKey('x') || step.containsKey('y')) parts.add('x ' + _text(step['x']) + '  y ' + _text(step['y']));
    if (step.containsKey('delay_ms')) parts.add(_text(step['delay_ms']) + ' ms delay');
    if (_text(step['group_name']).isNotEmpty) parts.add('group: ' + _text(step['group_name']));
    return parts.join(' · ');
  }

  String _triggerLabel(Map<String, dynamic> trigger) {
    final mode = _text(trigger['mode'], 'trigger');
    if (mode == 'daily' || mode == 'weekly') {
      return mode + ' at ' + _text(trigger['hour'], '9').padLeft(2, '0') + ':' + _text(trigger['minute'], '0').padLeft(2, '0');
    }
    if (mode == 'interval') return 'Every ' + (_int(trigger['interval_ms']) ~/ 60000).toString() + ' minutes';
    if (mode == 'app') return 'App opens · ' + _text(trigger['package']);
    if (mode == 'notification') return 'Notification · ' + _text(trigger['title_contains']);
    return mode + ' · ' + _text(trigger['at']);
  }
}

class _TaskConfigListPage extends StatefulWidget {
  const _TaskConfigListPage({
    super.key,
    required this.taskId,
    required this.initialSteps,
    required this.catalog,
    required this.savedTasks,
    required this.templates,
    required this.recognitionAssets,
    required this.recognitionGroups,
    this.initialActionType,
  });

  final String taskId;
  final List<Map<String, dynamic>> initialSteps;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> savedTasks;
  final List<Map<String, dynamic>> templates;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final String? initialActionType;

  @override
  State<_TaskConfigListPage> createState() => _TaskConfigListPageState();
}

class _TaskConfigListPageState extends State<_TaskConfigListPage> {
  late List<Map<String, dynamic>> _steps;
  final Map<String, ExpansionTileController> _tileControllers = <String, ExpansionTileController>{};
  String? _expandedStepId;
  List<Map<String, dynamic>> get currentSteps => _steps.map(_copyMap).toList();
  bool get canUndo => _editHistory.canUndo;
  bool get canRedo => _editHistory.canRedo;
  late List<Map<String, dynamic>> _catalog;
  late List<Map<String, dynamic>> _savedTasks;
  late List<Map<String, dynamic>> _templates;
  late List<Map<String, dynamic>> _recognitionAssets;
  late List<String> _recognitionGroups;
  final Set<int> _selected = <int>{};
  final TextEditingController _groupName = TextEditingController();
  final ActionEditHistory _editHistory = ActionEditHistory(limit: 100);
  final ScrollController _stepScrollController = ScrollController();
  List<Map<String, dynamic>> _copiedSteps = <Map<String, dynamic>>[];
  bool _busy = false;
  bool _initialActionOpened = false;

  @override
  void initState() {
    super.initState();
    _steps = widget.initialSteps.map(_copyMap).toList();
    _catalog = widget.catalog.map(_copyMap).toList();
    _savedTasks = widget.savedTasks.map(_copyMap).toList();
    _templates = widget.templates.map(_copyMap).toList();
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
    // Open one existing step by default. A newly-added step still opens
    // itself from _addAction, keeping only one editor expanded at a time.
    if (_steps.isNotEmpty && widget.initialActionType == null) {
      final firstId = _text(_steps.first['id'], 'action-0');
      _expandedStepId = firstId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _expandedStepId == firstId) {
          _tileControllerFor(firstId).expand();
        }
      });
    }
    if (widget.initialActionType != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_initialActionOpened) {
          _initialActionOpened = true;
          _addAction(widget.initialActionType);
        }
      });
    }
  }

  @override
  void dispose() {
    _groupName.dispose();
    _stepScrollController.dispose();
    super.dispose();
  }

  ExpansionTileController _tileControllerFor(String stepId) {
    return _tileControllers.putIfAbsent(stepId, () => ExpansionTileController());
  }

  Future<void> _createGroupFromSelection() async {
    if (_selected.isEmpty) {
      _showMessage(context, 'Select steps first');
      return;
    }
    final name = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('New group'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Group name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, name.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    name.dispose();
    if (result == null || result.trim().isEmpty || !mounted) return;
    _groupName.text = result.trim();
    await _saveGroupTemplate();
  }

  String _label(String type) {
    if (MilaActionEditorModel.isTapAction(type)) return 'Tap';
    for (final action in _catalog) {
      if (_text(action['type']) == type) return _text(action['label'], type);
    }
    return type.replaceAll('_', ' ');
  }

  String _summary(Map<String, dynamic> step) {
    final type = _text(step['type']).toLowerCase();
    String value;
    if (MilaActionEditorModel.isTapAction(type)) {
      final mode = MilaActionEditorModel.tapMode(type, _text(step['tap_mode']));
      final count = _int(step['count'], _int(step['repeat_count']));
      final target = _text(step['target']).trim();
      if (mode == 'repeat') {
        value = 'Repeat ' + count.toString() + ' taps';
      } else if (mode == 'image') {
        value = _text(step['image_uri']).trim().isNotEmpty ? 'Image selected' : 'Pick an image';
      } else if (mode == 'color') {
        value = _text(step['color']).trim().isNotEmpty ? 'Colour selected' : 'Pick a colour';
      } else if (mode == 'area' || mode == 'random_area') {
        value = step['x2'] is num && step['y2'] is num ? 'Area selected' : 'Pick an area';
      } else {
        value = target.isNotEmpty || (step['x'] is num && step['y'] is num)
            ? MilaActionEditorModel.modeLabel(mode)
            : 'Pick a target';
      }
    } else if (type == 'paste_text_group' || type == 'paste_text_group_all') {
      value = _text(step['target']).trim().isNotEmpty ? 'Text list selected' : 'Choose a saved list';
    } else {
      final target = _text(step['target']).trim();
      final hasPoint = step['x'] is num && step['y'] is num;
      final hasArea = hasPoint && step['x2'] is num && step['y2'] is num;
      if (target.isNotEmpty) {
        value = target;
      } else if (type == 'area_click' || type == 'random_tap') {
        value = hasArea ? 'Screen area selected' : 'Pick an area';
      } else if (type == 'swipe' || type == 'drag' || type == 'multi_swipe') {
        final hasPath = step['points'] is List && (step['points'] as List).length >= 2;
        value = hasPath || hasArea ? 'Path selected' : 'Pick a path';
      } else if (type == 'tap' || type == 'double_tap' || type == 'long_press' || type == 'repeat_click') {
        value = hasPoint ? 'Target selected' : 'Pick a target';
      } else {
        final count = _int(step['count'], _int(step['repeat_count']));
        final duration = _int(step['duration_ms']);
        if (count > 1) {
          value = count.toString() + ' repeats';
        } else if (type == 'wait' || type == 'delay') {
          value = duration >= 1000
              ? 'Wait ' + (duration / 1000).toStringAsFixed(duration % 1000 == 0 ? 0 : 1) + ' s'
              : 'Wait';
        } else {
          value = 'Ready';
        }
      }
    }
    final group = _text(step['group_name']).trim();
    return group.isEmpty ? value : group + ' · ' + value;
  }

  IconData _actionIcon(String type) {
    if (type.contains('tap') || type.contains('click') || type.contains('press')) return Icons.touch_app_rounded;
    if (type.contains('swipe') || type.contains('scroll')) return Icons.swipe_rounded;
    if (type.contains('text') || type.contains('input') || type.contains('paste')) return Icons.text_fields_rounded;
    if (type.contains('image') || type.contains('color') || type.contains('ocr')) return Icons.center_focus_strong_rounded;
    if (type.contains('wait') || type.contains('time')) return Icons.timer_outlined;
    if (type.contains('loop') || type.contains('jump') || type.contains('branch') || type.startsWith('if_')) {
      return Icons.account_tree_outlined;
    }
    return Icons.bolt_rounded;
  }

  Future<String?> _chooseActionType() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ActionTypePickerSheet(
        catalog: _catalog,
        labelFor: _label,
        iconFor: _actionIcon,
        searchFieldKey: const ValueKey<String>('action-library-search'),
        heightFactor: .78,
        title: 'Add',
      ),
    );
  }

  Map<String, dynamic> _defaultValuesForAction(String type) {
    switch (type) {
      case 'repeat_click':
        return <String, dynamic>{
          'count': 3,
          'duration_ms': 45,
          'interval_ms': 90,
          'random_offset': 0,
        };
      case 'area_click':
        return <String, dynamic>{
          'count': 10,
          'duration_ms': 45,
          'interval_ms': 90,
          'random_offset': 0,
        };
      case 'random_tap':
        return <String, dynamic>{'duration_ms': 45, 'random_offset': 0};
      case 'tap':
        return <String, dynamic>{'duration_ms': 65};
      case 'double_tap':
        return <String, dynamic>{'duration_ms': 45};
      case 'long_press':
        return <String, dynamic>{'duration_ms': 600};
      case 'swipe':
        return <String, dynamic>{'duration_ms': 400};
      default:
        return <String, dynamic>{'duration_ms': 400};
    }
  }

  void _recordUndo() => _editHistory.record(_steps);

  void _undo() {
    final restored = _editHistory.undo(_steps);
    if (restored == null) return;
    setState(() {
      _steps = restored.map(_copyMap).toList(growable: true);
      _selected.clear();
    });
  }

  void _redo() {
    final restored = _editHistory.redo(_steps);
    if (restored == null) return;
    setState(() {
      _steps = restored.map(_copyMap).toList(growable: true);
      _selected.clear();
    });
  }

  void _copySelected() {
    if (_selected.isEmpty) return;
    setState(() {
      final indexes = _selected.toList()..sort();
      _copiedSteps = indexes
          .where((index) => index >= 0 && index < _steps.length)
          .map((index) => _copyMap(_steps[index]))
          .toList(growable: true);
    });
  }

  void _pasteCopied() {
    if (_copiedSteps.isEmpty) return;
    setState(() {
      _recordUndo();
      final insertAt = _selected.isEmpty
          ? _steps.length
          : (_selected.reduce((a, b) => a > b ? a : b) + 1).clamp(0, _steps.length).toInt();
      final pasted = _copiedSteps.map((source) {
        final copy = _copyMap(source);
        copy['id'] = 'paste-' + DateTime.now().microsecondsSinceEpoch.toString()
            + '-' + _steps.length.toString() + '-' + _copiedSteps.indexOf(source).toString();
        return copy;
      }).toList();
      _steps.insertAll(insertAt, pasted);
      _selected
        ..clear()
        ..addAll(List<int>.generate(pasted.length, (index) => insertAt + index));
    });
  }

  Future<void> _addAction([String? initialType]) async {
    final type = initialType ?? await _chooseActionType();
    if (type == null || !mounted) return;
    final defaults = _defaultValuesForAction(type);
    final stepId = 'step-' + DateTime.now().microsecondsSinceEpoch.toString();
    final step = <String, dynamic>{
      'id': stepId,
      'type': type,
      'enabled': true,
      'repeat_count': 1,
      'delay_ms': 250,
      'on_fail': 'continue',
      ...defaults,
    };
    final controller = ExpansionTileController();
    setState(() {
      _recordUndo();
      _steps.add(step);
      _tileControllers[stepId] = controller;
      _expandedStepId = stepId;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) controller.expand();
    });
  }

  void _moveAction(int oldIndex, int newIndex) {
    if (oldIndex == newIndex || oldIndex < 0 || oldIndex >= _steps.length) return;
    setState(() {
      _recordUndo();
      final item = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, item);
      _selected.clear();
    });
  }

  void _toggleSelected(int index) {
    if (index < 0 || index >= _steps.length) return;
    setState(() {
      if (_selected.contains(index)) {
        _selected.remove(index);
      } else {
        _selected.add(index);
      }
    });
  }

  void _duplicateSelected() {
    if (_selected.isEmpty) return;
    final indexes = _selected.toList()..sort();
    final originals = indexes
        .where((index) => index >= 0 && index < _steps.length)
        .map((index) => _copyMap(_steps[index]))
        .toList();
    if (originals.isEmpty) return;
    final next = DateTime.now().microsecondsSinceEpoch;
    final copies = <Map<String, dynamic>>[];
    for (var i = 0; i < originals.length; i++) {
      final copy = originals[i];
      copy['id'] = 'duplicate-$next-$i';
      copies.add(copy);
    }
    final insertAt = (indexes.last + 1).clamp(0, _steps.length);
    setState(() {
      _recordUndo();
      _steps.insertAll(insertAt, copies);
      _selected
        ..clear()
        ..addAll(List<int>.generate(copies.length, (i) => insertAt + i));
    });
  }

  void _moveSelected(int direction) {
    if (_selected.isEmpty || direction == 0) return;
    final selectedIds = _selected
        .where((index) => index >= 0 && index < _steps.length)
        .map((index) => _text(_steps[index]['id']))
        .toSet();
    if (selectedIds.isEmpty) return;
    final order = List<int>.generate(_steps.length, (index) => index);
    var changed = false;
    if (direction < 0) {
      for (var i = 1; i < order.length; i++) {
        final isSelected = selectedIds.contains(_text(_steps[order[i]]['id']));
        final previousSelected = selectedIds.contains(_text(_steps[order[i - 1]]['id']));
        if (isSelected && !previousSelected) {
          final value = order[i - 1];
          order[i - 1] = order[i];
          order[i] = value;
          changed = true;
        }
      }
    } else {
      for (var i = order.length - 2; i >= 0; i--) {
        final isSelected = selectedIds.contains(_text(_steps[order[i]]['id']));
        final nextSelected = selectedIds.contains(_text(_steps[order[i + 1]]['id']));
        if (isSelected && !nextSelected) {
          final value = order[i + 1];
          order[i + 1] = order[i];
          order[i] = value;
          changed = true;
        }
      }
    }
    if (!changed) return;
    setState(() {
      _recordUndo();
      _steps = order.map((index) => _steps[index]).toList(growable: true);
      _selected
        ..clear()
        ..addAll(List<int>.generate(_steps.length, (i) => i)
            .where((i) => selectedIds.contains(_text(_steps[i]['id']))));
    });
  }

  Future<void> _replaceSelected() async {
    if (_selected.isEmpty) return;
    final type = await _chooseActionType();
    if (type == null || !mounted) return;
    final indexes = _selected.toList()..sort();
    setState(() {
      _recordUndo();
      for (final index in indexes) {
        if (index < 0 || index >= _steps.length) continue;
        final previous = _steps[index];
        _steps[index] = <String, dynamic>{
          'id': _text(previous['id']),
          'type': type,
          'enabled': _bool(previous['enabled'], true),
          'repeat_count': 1,
          'delay_ms': 250,
          'on_fail': 'continue',
          if (_text(previous['group_name']).isNotEmpty)
            'group_name': _text(previous['group_name']),
          ..._defaultValuesForAction(type),
        };
      }
      _selected.clear();
    });
  }

  void _deleteAction(int index) {
    if (index < 0 || index >= _steps.length) return;
    setState(() {
      _recordUndo();
      final removedId = _text(_steps[index]['id']);
      _tileControllers.remove(removedId);
      if (_expandedStepId == removedId) _expandedStepId = null;
      _steps.removeAt(index);
      final updated = _selected
          .where((value) => value != index)
          .map((value) => value > index ? value - 1 : value)
          .toList();
      _selected
        ..clear()
        ..addAll(updated);
    });
  }

  void _deleteSelected() {
    final indexes = _selected.toList()..sort((a, b) => b.compareTo(a));
    if (indexes.isEmpty) return;
    setState(() {
      _recordUndo();
      for (final index in indexes) {
        if (index >= 0 && index < _steps.length) {
          final removedId = _text(_steps[index]['id']);
          _tileControllers.remove(removedId);
          if (_expandedStepId == removedId) _expandedStepId = null;
          _steps.removeAt(index);
        }
      }
      _selected.clear();
    });
  }

  void _batchSet(String key, dynamic value) {
    if (_selected.isEmpty) return;
    setState(() {
      _recordUndo();
      for (final index in _selected) {
        if (index >= 0 && index < _steps.length) _steps[index][key] = value;
      }
      _selected.clear();
    });
  }

  Future<void> _applyNumericBatch(String key, String title, int fallback, int maximum) async {
    final controller = TextEditingController(text: fallback.toString());
    final value = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              if (parsed == null || parsed < 0 || parsed > maximum) return;
              Navigator.pop(dialogContext, parsed);
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null) _batchSet(key, value);
  }

  Future<void> _importActions() async {
    final candidates = _savedTasks.where((task) => _text(task['id']) != widget.taskId).toList();
    if (candidates.isEmpty) {
      _showMessage(context, 'There are no other saved tasks to import from');
      return;
    }
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Text('Import actions from task', style: Theme.of(sheetContext).textTheme.titleLarge),
            ),
            ...candidates.map((task) => M3EListItem(
              leading: const Icon(Icons.playlist_add_rounded),
              headline: _text(task['name'], 'Untitled task'),
              supportingText: _mapList(task['steps']).length.toString() + ' actions',
              onTap: () => Navigator.of(sheetContext).pop(task),
            )),
          ],
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    final incoming = _mapList(chosen['steps']);
    if (incoming.isEmpty) return;
    setState(() {
      _recordUndo();
      for (var i = 0; i < incoming.length && _steps.length < 2000; i++) {
        final copy = _copyMap(incoming[i]);
        copy['id'] = 'imported-' + DateTime.now().microsecondsSinceEpoch.toString() + '-' + i.toString();
        copy['imported_from'] = _text(chosen['id']);
        copy.putIfAbsent('group_name', () => 'Imported · ' + _text(chosen['name'], 'Task'));
        _steps.add(copy);
      }
    });
  }

  Future<void> _importGroupTemplate() async {
    if (_templates.isEmpty) {
      _showMessage(context, 'No saved action groups');
      return;
    }
    final template = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 20),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              child: Text('Import action group', style: Theme.of(sheetContext).textTheme.titleLarge),
            ),
            ..._templates.map((item) => M3EListItem(
              leading: const Icon(Icons.library_add_rounded),
              headline: _text(item['name'], 'Action group'),
              supportingText: _mapList(item['steps']).length.toString() + ' actions',
              onTap: () => Navigator.of(sheetContext).pop(item),
            )),
          ],
        ),
      ),
    );
    if (template == null || !mounted) return;
    if (_mapList(template['steps']).isEmpty) return;
    setState(() {
      _recordUndo();
      for (final source in _mapList(template['steps'])) {
        if (_steps.length >= 2000) break;
        final copy = _copyMap(source);
        copy['id'] = 'group-' + DateTime.now().microsecondsSinceEpoch.toString() + '-' + _steps.length.toString();
        copy['group_name'] = _text(template['name'], 'Imported group');
        _steps.add(copy);
      }
    });
  }

  Future<void> _saveGroupTemplate() async {
    final name = _groupName.text.trim();
    final indexes = _selected.where((i) => i >= 0 && i < _steps.length).toList()..sort();
    if (name.isEmpty || indexes.isEmpty) {
      _showMessage(context, 'Select actions and enter a group name first');
      return;
    }
    final selectedSet = indexes.toSet();
    final selectedSteps = indexes.map((index) {
      final copy = _copyMap(_steps[index]);
      copy['group_name'] = name;
      return copy;
    }).toList();
    final remaining = <Map<String, dynamic>>[];
    var insertAt = 0;
    for (var i = 0; i < _steps.length; i++) {
      if (i < indexes.first && !selectedSet.contains(i)) insertAt++;
      if (!selectedSet.contains(i)) remaining.add(_copyMap(_steps[i]));
    }
    final reordered = <Map<String, dynamic>>[
      ...remaining.take(insertAt),
      ...selectedSteps,
      ...remaining.skip(insertAt),
    ];
    setState(() {
      _recordUndo();
      _steps = reordered;
      _selected.clear();
      _groupName.clear();
    });
    try {
      await MilaNative.saveActionGroupTemplate(name, selectedSteps);
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() {
        _templates = _mapList(data['actionGroupTemplates']);
      });
      _showMessage(context, 'Action group created');
    } catch (_) {
      if (mounted) _showMessage(context, 'Group added to this task; template could not be saved');
    }
  }

  List<Map<String, dynamic>> _visibleStepRows() {
    final rows = <Map<String, dynamic>>[];
    var index = 0;
    while (index < _steps.length) {
      final name = _text(_steps[index]['group_name']).trim();
      if (name.isEmpty) {
        rows.add(<String, dynamic>{'kind': 'step', 'start': index, 'end': index + 1});
        index++;
        continue;
      }
      var end = index + 1;
      while (end < _steps.length && _text(_steps[end]['group_name']).trim() == name) {
        end++;
      }
      rows.add(<String, dynamic>{
        'kind': 'group',
        'name': name,
        'start': index,
        'end': end,
      });
      index = end;
    }
    return rows;
  }

  void _moveVisualRow(int oldIndex, int newIndex, List<Map<String, dynamic>> rows) {
    if (oldIndex < 0 || oldIndex >= rows.length || rows.length < 2) return;
    final sourceRow = rows[oldIndex];
    final start = _int(sourceRow['start']);
    final end = _int(sourceRow['end']);
    final selectedIds = _selected
        .where((index) => index >= 0 && index < _steps.length)
        .map((index) => _text(_steps[index]['id']))
        .toSet();
    final moving = _steps.sublist(start, end).map(_copyMap).toList();
    final remaining = _steps.map(_copyMap).toList()..removeRange(start, end);
    final remainingRows = rows.toList()..removeAt(oldIndex);
    final destination = newIndex.clamp(0, remainingRows.length);
    var insertAt = 0;
    for (var i = 0; i < destination; i++) {
      insertAt += _int(remainingRows[i]['end']) - _int(remainingRows[i]['start']);
    }
    final reordered = <Map<String, dynamic>>[
      ...remaining.take(insertAt),
      ...moving,
      ...remaining.skip(insertAt),
    ];
    setState(() {
      _recordUndo();
      _steps = reordered;
      _selected
        ..clear()
        ..addAll(List<int>.generate(_steps.length, (i) => i)
            .where((i) => selectedIds.contains(_text(_steps[i]['id']))));
    });
  }

  void _moveGroupedStep(int index, int direction) {
    final next = index + direction;
    if (next < 0 || next >= _steps.length) return;
    final group = _text(_steps[index]['group_name']).trim();
    if (group.isEmpty || _text(_steps[next]['group_name']).trim() != group) return;
    final selectedIds = _selected
        .where((i) => i >= 0 && i < _steps.length)
        .map((i) => _text(_steps[i]['id']))
        .toSet();
    setState(() {
      _recordUndo();
      final value = _steps[index];
      _steps[index] = _steps[next];
      _steps[next] = value;
      _selected
        ..clear()
        ..addAll(List<int>.generate(_steps.length, (i) => i)
            .where((i) => selectedIds.contains(_text(_steps[i]['id']))));
    });
  }

  Future<void> _renameGroup(String oldName) async {
    final controller = TextEditingController(text: oldName);
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Rename group'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'Group name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.trim().isEmpty || !mounted) return;
    setState(() {
      _recordUndo();
      for (final step in _steps) {
        if (_text(step['group_name']).trim() == oldName) step['group_name'] = value.trim();
      }
    });
  }

  void _duplicateGroup(String name, int start, int end) {
    if (start < 0 || end > _steps.length || start >= end) return;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final copies = <Map<String, dynamic>>[];
    for (var i = start; i < end; i++) {
      final copy = _copyMap(_steps[i]);
      copy['id'] = 'group-copy-' + stamp.toString() + '-' + i.toString();
      copy['group_name'] = name + ' copy';
      copies.add(copy);
    }
    setState(() {
      _recordUndo();
      _steps.insertAll(end, copies);
    });
  }

  void _ungroup(String name) {
    setState(() {
      _recordUndo();
      for (final step in _steps) {
        if (_text(step['group_name']).trim() == name) step.remove('group_name');
      }
    });
  }

  void _setGroupEnabled(String name, bool enabled) {
    setState(() {
      _recordUndo();
      for (final step in _steps) {
        if (_text(step['group_name']).trim() == name) step['enabled'] = enabled;
      }
    });
  }


  Widget _stepVisualPreview(Map<String, dynamic> step, String type, ColorScheme scheme) {
    final imageUri = _text(step['image_uri']).trim();
    if ((type.contains('image') || type == 'tap') && imageUri.startsWith('file:')) {
      final uri = Uri.tryParse(imageUri);
      if (uri != null) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(9),
          child: Image.file(
            File.fromUri(uri),
            width: 38,
            height: 34,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _previewFallback(scheme, Icons.image_outlined),
          ),
        );
      }
    }

    final colorText = _text(step['color']).trim();
    if (RegExp(r'^#[0-9A-Fa-f]{6}    int index,
    ColorScheme scheme, {
    bool grouped = false,
    int dragIndex = 0,
  }) {
    final step = _steps[index];
    final stepId = _text(step['id'], 'action-' + index.toString());
    final type = _text(step['type'], 'reference_unsupported');
    final enabled = _bool(step['enabled'], true);
    final selected = _selected.contains(index);
    final expanded = _expandedStepId == stepId;
    return Padding(
      key: ValueKey<String>('step-' + stepId),
      padding: EdgeInsets.only(bottom: grouped ? 6 : 8, left: grouped ? 8 : 0, right: grouped ? 8 : 0),
      child: M3ECard(
        variant: selected ? M3ECardVariant.outlined : M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.fromLTRB(11, 10, 7, 10),
        child: Column(
          children: [
            Row(
              children: [
                Semantics(
                  button: true,
                  selected: selected,
                  label: selected ? 'Deselect step ' + (index + 1).toString() : 'Select step ' + (index + 1).toString(),
                  child: GestureDetector(
                    onLongPress: () => _toggleSelected(index),
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? scheme.secondaryContainer : scheme.surfaceContainerHighest,
                        borderRadius: const BorderRadius.all(Radius.circular(12)),
                      ),
                      child: selected
                          ? Icon(Icons.check_rounded, size: 19, color: scheme.onSecondaryContainer)
                          : Text((index + 1).toString(), style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _expandedStepId = expanded ? null : stepId),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(_actionIcon(type), size: 18, color: scheme.primary),
                            const SizedBox(width: 7),
                            Expanded(child: Text(_label(type), maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: enabled ? scheme.onSurface : scheme.onSurfaceVariant))),
                          ]),
                          const SizedBox(height: 3),
                          Text(_summary(step), maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
                ),
                M3ESwitch(
                  value: enabled,
                  semanticLabel: 'Enable step ' + (index + 1).toString(),
                  onChanged: (value) => setState(() {
                    _recordUndo();
                    step['enabled'] = value;
                  }),
                ),
                if (grouped) ...[
                  M3EIconButton(
                    tooltip: 'Move up',
                    variant: M3EIconButtonVariant.standard,
                    onPressed: index > 0 && _text(_steps[index - 1]['group_name']).trim() == _text(step['group_name']).trim()
                        ? () => _moveGroupedStep(index, -1) : null,
                    icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  ),
                  M3EIconButton(
                    tooltip: 'Move down',
                    variant: M3EIconButtonVariant.standard,
                    onPressed: index + 1 < _steps.length && _text(_steps[index + 1]['group_name']).trim() == _text(step['group_name']).trim()
                        ? () => _moveGroupedStep(index, 1) : null,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ] else
                  ReorderableDragStartListener(
                    index: dragIndex,
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.drag_indicator_rounded, color: scheme.onSurfaceVariant)),
                  ),
                M3EIconButton(
                  tooltip: expanded ? 'Collapse step' : 'Edit step',
                  variant: expanded ? M3EIconButtonVariant.tonal : M3EIconButtonVariant.standard,
                  onPressed: () => setState(() => _expandedStepId = expanded ? null : stepId),
                  icon: Icon(expanded ? Icons.expand_less_rounded : Icons.tune_rounded),
                ),
              ],
            ),
            if (expanded) ...[
              const M3EDivider(inset: M3EDividerInset.middle),
              const SizedBox(height: 7),
              _ActionStepEditor(
                key: ValueKey<String>('editor-' + stepId + '-' + jsonEncode(step)),
                taskId: widget.taskId,
                catalog: _catalog,
                recognitionAssets: _recognitionAssets,
                recognitionGroups: _recognitionGroups,
                availableSteps: _steps,
                initial: _copyMap(step),
                initialType: type,
                onSaved: (updated) {
                  _recordUndo();
                  setState(() {
                    _steps[index] = _copyMap(updated);
                    _expandedStepId = null;
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGroupCard(Map<String, dynamic> row, int rowIndex, ColorScheme scheme) {
    final name = _text(row['name']);
    final start = _int(row['start']);
    final end = _int(row['end']);
    final count = end - start;
    final firstId = start >= 0 && start < _steps.length ? _text(_steps[start]['id']) : name;
    final allEnabled = count > 0 &&
        _steps.sublist(start, end).every((step) => _bool(step['enabled'], true));
    return Padding(key: ValueKey<String>('group-' + name + '-' + firstId), padding: const EdgeInsets.only(bottom: 9), child: M3ECard(variant: M3ECardVariant.filled, expanded: true, padding: EdgeInsets.zero, child: Material(color: Colors.transparent, child: ExpansionTile(
        leading: Icon(Icons.folder_copy_rounded, color: scheme.primary),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(count.toString() + (count == 1 ? ' step' : ' steps')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            M3ESwitch(
              value: allEnabled,
              semanticLabel: 'Enable all steps in ' + name,
              onChanged: (value) => _setGroupEnabled(name, value),
            ),
            PopupMenuButton<String>(
              tooltip: 'Group actions',
              onSelected: (value) {
                if (value == 'rename') _renameGroup(name);
                if (value == 'duplicate') _duplicateGroup(name, start, end);
                if (value == 'ungroup') _ungroup(name);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                PopupMenuItem(value: 'ungroup', child: Text('Ungroup')),
              ],
              icon: const Icon(Icons.more_vert_rounded),
            ),
            ReorderableDragStartListener(
              index: rowIndex,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Icon(Icons.drag_indicator_rounded, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        children: [
          for (var i = start; i < end; i++) _buildStepCard(i, scheme, grouped: true),
          const SizedBox(height: 4),
        ],
      )),
      ),
    );
  }

  void _finish() => Navigator.of(context).pop(_steps.map(_copyMap).toList());

  @override
  Widget build(BuildContext context) {
    final rows = _visibleStepRows();
    final selectedCount = _selected.length;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _steps.length.toString() + (_steps.length == 1 ? ' step' : ' steps'),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (_steps.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == _steps.length) {
                      _selected.clear();
                    } else {
                      _selected
                        ..clear()
                        ..addAll(List<int>.generate(_steps.length, (i) => i));
                    }
                  }),
                  child: Text(_selected.length == _steps.length ? 'Clear selection' : 'Select all'),
                ),
            ],
          ),
        ),
        if (selectedCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: M3ECard(
              variant: M3ECardVariant.filled,
              color: scheme.secondaryContainer,
              expanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(selectedCount.toString(), style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w800)),
                  ),
                  M3EIconButton(
                    tooltip: 'Delete',
                    onPressed: _deleteSelected,
                    icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
                    variant: M3EIconButtonVariant.tonal,
                  ),
                  M3EIconButton(tooltip: 'Copy', onPressed: _copySelected, icon: const Icon(Icons.copy_rounded), variant: M3EIconButtonVariant.standard),
                  M3EIconButton(tooltip: 'Duplicate', onPressed: _duplicateSelected, icon: const Icon(Icons.control_point_duplicate_rounded), variant: M3EIconButtonVariant.standard),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: 'More selection actions',
                    onSelected: (value) {
                      if (value == 'paste' && _copiedSteps.isNotEmpty) _pasteCopied();
                      if (value == 'up') _moveSelected(-1);
                      if (value == 'down') _moveSelected(1);
                      if (value == 'replace') _replaceSelected();
                      if (value == 'enable') _batchSet('enabled', true);
                      if (value == 'disable') _batchSet('enabled', false);
                      if (value == 'group') _createGroupFromSelection();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'paste', enabled: _copiedSteps.isNotEmpty, child: const Text('Paste')),
                      const PopupMenuItem(value: 'up', child: Text('Move up')),
                      const PopupMenuItem(value: 'down', child: Text('Move down')),
                      const PopupMenuItem(value: 'replace', child: Text('Replace')),
                      const PopupMenuItem(value: 'enable', child: Text('Enable')),
                      const PopupMenuItem(value: 'disable', child: Text('Disable')),
                      const PopupMenuItem(value: 'group', child: Text('Create group')),
                    ],
                    child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.more_horiz_rounded, color: scheme.onSecondaryContainer)),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: _steps.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.touch_app_rounded, size: 36, color: scheme.primary),
                      const SizedBox(height: 10),
                      Text(
                        'Add a step',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                )
              : ReorderableListView.builder(
                  key: const ValueKey<String>('automation-action-list'),
                  scrollController: _stepScrollController,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  buildDefaultDragHandles: false,
                  itemCount: rows.length,
                  onReorderItem: (oldIndex, newIndex) => _moveVisualRow(oldIndex, newIndex, rows),
                  itemBuilder: (context, rowIndex) {
                    final row = rows[rowIndex];
                    if (_text(row['kind']) == 'group') {
                      return _buildGroupCard(row, rowIndex, scheme);
                    }
                    return _buildStepCard(_int(row['start']), scheme, dragIndex: rowIndex);
                  },
                )
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _addAction(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add action'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionStepEditor extends StatefulWidget {
  const _ActionStepEditor({
    super.key,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.availableSteps,
    required this.initial,
    required this.initialType,
    required this.onSaved,
  });

  final ValueChanged<Map<String, dynamic>> onSaved;
  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> availableSteps;
  final Map<String, dynamic> initial;
  final String initialType;

  @override
  State<_ActionStepEditor> createState() => _ActionStepEditorState();
}

class _ActionStepEditorState extends State<_ActionStepEditor> {
  late Map<String, dynamic> _step;
  late String _type;
  late String _tapMode;
  final Map<String, dynamic> _extraFields = <String, dynamic>{};
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  final Map<String, bool> _switchValues = <String, bool>{};
  final ScrollController _formScrollController = ScrollController();
  late List<Map<String, dynamic>> _recognitionAssets;
  late List<String> _recognitionGroups;
  String? _error;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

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

  static const Map<String, String> _fieldLabels = <String, String>{
    'target': 'Target',
    'ai_prompt': 'What should AI look for?',
    'expected_result': 'Expected result',
    'task_id': 'Saved automation',
    'task_name': 'Automation name',
    'x': 'Selected point',
    'y': 'Selected point',
    'x2': 'Selected area',
    'y2': 'Selected area',
    'before_delay_ms': 'Wait before',
    'delay_ms': 'Wait after',
    'duration_ms': 'Duration',
    'repeat_count': 'Repeat',
    'prompt_timeout_seconds': 'Time limit',
    'min_ms': 'Shortest wait',
    'max_ms': 'Longest wait',
    'count': 'Repeat',
    'var_name': 'Name',
    'value': 'Text',
    'choice_source_variable': 'Options source variable',
    'builtin_name': 'Built-in variable',
    'counter_key': 'Counter',
    'counter_operation': 'Change',
    'counter_scope': 'Save count in',
    'counter_unit': 'Unit',
    'counter_amount_expression': 'Amount',
    'color': 'Colour',
    'tolerance': 'Similarity',
    'width': 'Width',
    'height': 'Height',
    'image_uri': 'Image',
    'threshold': 'Accuracy',
    'recognition_precision': 'Accuracy',
    'recognition_script': 'Language',
    'recognition_repeat_mode': 'Repeat matching',
    'recognition_repeat_count': 'Match count',
    'view_id': 'Control ID',
    'description': 'Control label',
    'target_package': 'App',
    'target_class': 'Control type',
    'ui_change_scope': 'Change type',
    'match_index': 'Which match',
    'match_mode': 'Match',
    'operator': 'Compare',
    'value_type': 'Value type',
    'on_fail': 'On failure',
    'success_skip': 'Skip after success',
    'fail_skip': 'Skip after failure',
    'to_step': 'Go to step',
    'success_to_step': 'Next step',
    'fail_to_step': 'Go to step',
    'retry_count': 'Retry times',
    'retry_delay_ms': 'Wait before retry',
    'random_offset': 'Randomise tap',
    'interval_ms': 'Repeat interval',
    'notification_title': 'Notification',
    'duration_seconds': 'Duration',
    'timeout_ms': 'Wait limit',
    'poll_ms': 'Check every',
    'status_var': 'Result name',
    'http_method': 'Request type',
    'http_headers': 'Request options',
    'package': 'App',
    'group_name': 'Group',
    'points': 'Touch path',
    'fingers': 'Finger paths',
    'recognition_region': 'Selected area',
    'microtask_steps': 'Group actions',
    'retry_actions': 'Retry actions',
    'on_success_actions': 'After success',
    'on_failure_actions': 'After failure',
    'else_actions': 'Otherwise',
    'branches': 'Conditions',
    'reference_warning': 'Review needed',
    'jump_mode': 'Paste order',
    'skip_on_failure': 'Skip if it fails',
    'infinite': 'Repeat until stopped',
  };

  static const List<String> _fieldKeys = <String>[
    'target', 'ai_prompt', 'expected_result', 'task_id', 'task_name', 'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms',
    'duration_ms', 'repeat_count', 'prompt_timeout_seconds', 'min_ms',
    'max_ms', 'count', 'var_name', 'value', 'choice_source_variable',
    'builtin_name', 'counter_key', 'counter_operation', 'counter_scope',
    'counter_unit', 'counter_amount_expression', 'color', 'tolerance',
    'width', 'height', 'image_uri', 'threshold', 'recognition_precision',
    'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count',
    'view_id', 'description', 'target_package', 'target_class', 'ui_change_scope', 'match_index',
    'match_mode', 'operator', 'value_type', 'on_fail', 'success_skip',
    'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count',
    'retry_delay_ms', 'random_offset', 'interval_ms', 'notification_title',
    'duration_seconds', 'timeout_ms', 'poll_ms', 'status_var', 'http_method',
    'http_headers', 'package', 'group_name', 'jump_mode', 'points', 'fingers',
    'recognition_region', 'microtask_steps', 'retry_actions',
    'on_success_actions', 'on_failure_actions', 'else_actions', 'branches',
  ];

  static const List<String> _boolKeys = <String>[
    'enabled', 'preview_only', 'allow_network', 'allow_broadcast',
    'allow_intent_uri', 'variable_persistent', 'use_variable_options',
    'save_failure_screenshot', 'sound', 'vibrate', 'is_random',
    'sequential', 'skip_on_failure', 'infinite', 'allow_ai_screen_upload',
  ];

  static const Set<String> _numberKeys = <String>{
    'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms', 'duration_ms',
    'repeat_count', 'prompt_timeout_seconds', 'min_ms', 'max_ms', 'count',
    'tolerance', 'width', 'height', 'threshold', 'recognition_repeat_count',
    'match_index', 'success_skip', 'fail_skip', 'to_step', 'success_to_step',
    'fail_to_step', 'retry_count', 'retry_delay_ms', 'random_offset',
    'interval_ms', 'duration_seconds', 'timeout_ms', 'poll_ms',
  };

  static const Set<String> _jsonKeys = <String>{
    'http_headers', 'points', 'fingers', 'recognition_region',
    'microtask_steps', 'retry_actions', 'on_success_actions',
    'on_failure_actions', 'else_actions', 'branches',
  };

  @override
  void initState() {
    super.initState();
    _step = _copyMap(widget.initial);
    final legacyJump = _step['jump_enabled'] == true;
    final legacyRandom = _step['random_selection'] == true;
    _step['jump_mode'] = legacyRandom
        ? 'random'
        : (legacyJump ? 'jump1' : _text(_step['jump_mode'], 'sequential'));
    _step.remove('jump_enabled');
    _step.remove('jump_count');
    _step.remove('random_selection');
    _step.remove('cursor_variable');
    _type = MilaActionEditorModel.editorType(widget.initialType);
    _tapMode = MilaActionEditorModel.tapMode(widget.initialType, _text(_step['tap_mode']));
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
    for (final key in _fieldKeys) {
      final value = _step[key];
      String display;
      if (_jsonKeys.contains(key) && value is! String) {
        display = _pretty(value ?? (key == 'http_headers' || key == 'recognition_region' ? <String, dynamic>{} : <dynamic>[]));
      } else {
        display = _text(value);
      }
      _controllers[key] = TextEditingController(text: display);
    }
    for (final key in _boolKeys) {
      _switchValues[key] = _bool(
        _step[key],
        key == 'enabled' ||
            key == 'variable_persistent' ||
            (key == 'sequential' && (_type == 'paste_text_group' || _type == 'paste_text_group_all')),
      );
    }
    _selectionSubscription = MilaNative.selections.listen(_handleSelection);
    for (final entry in _step.entries) {
      if (!_fieldKeys.contains(entry.key) &&
          !_boolKeys.contains(entry.key) &&
          entry.key != 'id' &&
          entry.key != 'type') {
        _extraFields[entry.key] = entry.value;
      }
    }
  }

  void _handleSelection(Map<dynamic, dynamic> event) {
    final name = _text(event['event']);
    if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
      final nodeText = _text(event['node_text']);
      final nodeLabel = _text(event['node_label']);
      if (nodeText.trim().isNotEmpty || nodeLabel.trim().isNotEmpty) {
        _controllers['target']?.text = nodeText.trim().isNotEmpty ? nodeText : nodeLabel;
      }
      final mappings = <String, String>{
        'node_view_id': 'view_id',
        'node_description': 'description',
        'node_package': 'target_package',
        'node_class': 'target_class',
        'node_left': 'x',
        'node_top': 'y',
      };
      for (final entry in mappings.entries) {
        final value = event[entry.key];
        if (value != null) _controllers[entry.value]?.text = value.toString();
      }
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
      final uri = _text(event['image_uri']);
      if (uri.isNotEmpty) _controllers['image_uri']?.text = uri;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
      final text = _text(event['text']).trim();
      if (text.isNotEmpty) _controllers['target']?.text = text;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
      final color = _text(event['color']);
      if (color.isNotEmpty) _controllers['color']?.text = color;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_PICK_FAILED') {
      if (mounted) {
        setState(() => _error = _text(event['message'], 'Selection is unavailable on this screen'));
      }
    } else if (name == 'com.mila.agent.SCREEN_POINT_PICKED') {
      _controllers['x']?.text = _text(event['screen_x']);
      _controllers['y']?.text = _text(event['screen_y']);
      if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
      if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_GESTURE_PICKED') {
      final rawPoints = event['points'];
      if (rawPoints is List && rawPoints.length >= 2) {
        final points = rawPoints.whereType<Map>().map((point) => <String, int>{
          'x': _int(point['x']), 'y': _int(point['y']),
        }).toList();
        _step['points'] = points;
        _controllers['x']?.text = points.first['x'].toString();
        _controllers['y']?.text = points.first['y'].toString();
        _controllers['x2']?.text = points.last['x'].toString();
        _controllers['y2']?.text = points.last['y'].toString();
      }
      if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
      if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      final left = _int(event['area_left']);
      final top = _int(event['area_top']);
      final right = _int(event['area_right']);
      final bottom = _int(event['area_bottom']);
      if (_type == 'area_click' || _type == 'random_tap' || _type == 'swipe' || _type == 'drag' ||
          (_type == 'tap' && MilaActionEditorModel.needsAreaSelection(_tapMode))) {
        _controllers['x']?.text = left.toString();
        _controllers['y']?.text = top.toString();
        _controllers['x2']?.text = right.toString();
        _controllers['y2']?.text = bottom.toString();
        if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
        if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      } else {
        final region = <String, dynamic>{
          'left': left,
          'top': top,
          'right': right,
          'bottom': bottom,
        };
        _step['recognition_region'] = region;
        final sourceWidth = event['screenWidth'] ?? event['screen_width_px'];
        final sourceHeight = event['screenHeight'] ?? event['screen_height_px'];
        if (sourceWidth != null) {
          _step['screen_width_px'] = _int(sourceWidth);
        }
        if (sourceHeight != null) {
          _step['screen_height_px'] = _int(sourceHeight);
        }
        _controllers['recognition_region']?.text = _pretty(region);
      }
      if (mounted) setState(() => _error = null);
    }
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _formScrollController.dispose();
    super.dispose();
  }

  String _label(String type) {
    const labels = <String, String>{
      'tap': 'Tap',
      'double_tap': 'Double tap',
      'multi_tap': 'Multi-touch tap',
      'long_press': 'Long press',
      'swipe': 'Swipe',
      'multi_swipe': 'Multi-finger swipe',
      'random_tap': 'Random tap',
      'repeat_click': 'Repeat taps',
      'area_click': 'Tap in area',
      'scroll': 'Scroll',
      'wait': 'Wait',
      'random_wait': 'Random wait',
      'tap_text': 'Tap text',
      'tap_button': 'Tap button',
      'if_text': 'Text appears',
      'if_button': 'Button appears',
      'if_app': 'App is open',
      'if_color': 'Colour appears',
      'tap_color': 'Tap colour',
      'if_image': 'Image appears',
      'tap_image': 'Tap image',
      'if_ocr_text': 'Text on screen appears',
      'tap_ocr_text': 'Tap detected text',
      'wait_text': 'Wait for text',
      'wait_text_gone': 'Wait for text to disappear',
      'wait_image': 'Wait for image',
      'wait_image_gone': 'Wait for image to disappear',
      'wait_color': 'Wait for colour',
      'wait_color_gone': 'Wait for colour to disappear',
      'ai_screen_check': 'AI screen check',
      'ai_read_value': 'AI read value',
      'ai_find_tap': 'AI find and tap',
      'ai_find_tap_all': 'AI tap all matches',
      'wait_button': 'Wait for button',
      'wait_ui_change': 'Wait for screen change',
      'set_text': 'Type text',
      'paste_text': 'Paste text',
      'set_clipboard': 'Copy text',
      'copy_text': 'Copy selected text',
      'paste_text_group': 'Paste from list',
      'paste_text_group_all': 'Paste from list',
      'launch_app': 'Open app',
      'open_url': 'Open link',
      'back': 'Back',
      'home': 'Home',
      'recents': 'Recent apps',
      'set_variable': 'Set value',
      'math_variable': 'Change number',
      'set_variables': 'Set multiple values',
      'scan_text': 'Read screen text',
      'text_variable': 'Edit text',
      'random_number': 'Random number',
      'if_variable': 'Check value',
      'run_subtask': 'Run another automation',
      'jump': 'Jump to step',
      'loop': 'Repeat steps',
      'loop_end': 'End repeat',
      'break_loop': 'Exit repeat',
      'continue_loop': 'Next repeat',
      'jump_group': 'Jump to action group',
      'wait_input': 'Wait for input',
      'pause': 'Pause',
      'notification': 'Show notification',
      'if_time': 'Check time',
      'if_page': 'Check page',
      'choice_dialog': 'Choose an option',
      'random_from_list': 'Choose random item',
      'request_get': 'Check online',
      'popup_message': 'Show message',
      'open_app_settings': 'Open app settings',
      'lock_screen': 'Lock screen',
      'notifications_panel': 'Open notifications',
      'quick_settings': 'Quick settings',
      'power_dialog': 'Power menu',
      'split_screen': 'Split screen',
      'take_screenshot': 'Save screenshot',
      'search_web': 'Search web',
      'read_page_text': 'Read page text',
      'get_input_text': 'Read input field',
      'set_input_text_index': 'Fill input field',
      'wait_app': 'Wait for app',
      'reminder': 'Reminder',
      'wait_notification': 'Wait for notification',
      'microtask': 'Run action group',
      'wake_screen': 'Wake screen',
      'wait_unlock': 'Wait for unlock',
      'online_recognition': 'Online image check',
      'open_dialer': 'Open phone dialer',
      'device_variable': 'Read device value',
      'focus_node': 'Focus control',
      'clear_focus_node': 'Clear focus',
      'select_node': 'Select control',
      'copy_node_text': 'Copy control text',
      'scroll_node_forward': 'Scroll down',
      'scroll_node_backward': 'Scroll up',
      'expand_node': 'Expand control',
      'collapse_node': 'Collapse control',
      'show_node': 'Show control',
      'set_node_progress': 'Adjust slider',
      'long_click_node': 'Long press control',
      'set_node_text': 'Fill selected field',
      'set_node_checked': 'Change checkbox',
      'if_node_checked': 'Check checkbox',
      'if_node_enabled': 'Check control availability',
      'if_node_selected': 'Check selection',
      'execution_counter': 'Execution counter',
      'task_counter': 'Task counter',
      'time_counter': 'Time counter',
      'conditional_branch_group': 'Choose a path',
      'intent_uri': 'Open approved app action',
      'reference_unsupported': 'Unsupported action',
      'open_contacts': 'Open contacts',
    };
    final friendly = labels[type];
    if (friendly != null) return friendly;
    final source = widget.catalog.where((item) => _text(item['type']) == type);
    if (source.isNotEmpty) {
      final raw = _text(source.first['label'], type).trim();
      if (raw.isNotEmpty) return raw;
    }
    final words = type.replaceAll('_', ' ').trim();
    return words.isEmpty ? 'Action' : words[0].toUpperCase() + words.substring(1);
  }

  List<Widget> _fields(Iterable<String> keys) {
    return keys.where((key) => !_jsonKeys.contains(key)).map((key) {
      final multiline = key == 'value' || key == 'target' || key == 'ai_prompt';
      final label = _actionFieldLabel(key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: M3ETextField(
          controller: _controllers[key],
          label: label,
          placeholder: 'Enter ' + label.toLowerCase(),
          minLines: multiline ? 2 : 1,
          maxLines: multiline ? 4 : 1,
          keyboardType: _numberKeys.contains(key)
              ? const TextInputType.numberWithOptions(decimal: true, signed: true)
              : TextInputType.text,
          textCapitalization: key == 'target' || key == 'value' ? TextCapitalization.sentences : TextCapitalization.none,
        ),
      );
    }).toList();
  }

  List<Widget> _switches(Iterable<String> keys) {
    return keys.map<Widget>((key) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(_fieldLabels[key] ?? key, style: Theme.of(context).textTheme.bodyMedium)),
        M3ESwitch(value: _switchValues[key] ?? false, semanticLabel: _fieldLabels[key] ?? key,
          onChanged: (value) => setState(() => _switchValues[key] = value)),
      ]),
    )).toList();
  }

  String _actionFieldLabel(String key) {
    if (_type == 'repeat_click') {
      const labels = <String, String>{
        'x': 'X coordinate',
        'y': 'Y coordinate',
        'count': 'Number of clicks',
        'repeat_count': 'Action repeat execution times',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'interval_ms': 'Click interval time · ms',
        'random_offset': 'Random offset · pixels',
        'before_delay_ms': 'Start delay · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'area_click') {
      const labels = <String, String>{
        'x': 'Area left',
        'y': 'Area top',
        'x2': 'Area right',
        'y2': 'Area bottom',
        'count': 'Number of area taps',
        'repeat_count': 'Action repeat execution times',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'interval_ms': 'Click interval time · ms',
        'random_offset': 'Random offset · pixels',
        'before_delay_ms': 'Start delay · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'random_tap') {
      const labels = <String, String>{
        'x': 'Area left',
        'y': 'Area top',
        'x2': 'Area right',
        'y2': 'Area bottom',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'random_offset': 'Random offset · pixels',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'double_tap' || _type == 'tap' || _type == 'long_press') {
      const labels = <String, String>{
        'x': 'X coordinate',
        'y': 'Y coordinate',
        'duration_ms': 'Press duration · ms',
        'delay_ms': 'Click delay time · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'swipe') {
      const labels = <String, String>{
        'x': 'Start X',
        'y': 'Start Y',
        'x2': 'End X',
        'y2': 'End Y',
        'duration_ms': 'Swipe duration · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    return _fieldLabels[key] ?? key;
  }

  bool _hasCoordinates(Map<String, dynamic> changed, List<String> keys) {
    return keys.every((key) => changed[key] is num);
  }

  Future<void> _reloadRecognitionAssets() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() {
        _recognitionAssets = _mapList(data['recognitionAssets']);
        _recognitionGroups = (data['assetGroups'] is List
            ? (data['assetGroups'] as List).map((e) => _text(e)).toList()
            : <String>['Default']);
        if (_recognitionGroups.isEmpty) _recognitionGroups = <String>['Default'];
      });
    } catch (_) { }
  }

  Future<void> _pickImageTemplate() async {
    try {
      final uri = await MilaNative.pickImageTemplate();
      if (uri != null && uri.isNotEmpty && mounted) {
        setState(() => _controllers['image_uri']?.text = uri);
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image: ' + error.toString());
    }
  }

  Future<void> _pickImageSearchArea() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      final request = await MilaNative.pickScreenArea(
        purpose: 'area',
        title: 'Pick image search area',
      );
      if (request['requiresAccessibility'] == true && mounted) {
        await _ensureAccessibilityAccess(context);
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image search area: ' + error.toString());
    }
  }

  Widget _imageTapMatchSelector() {
    final selected = _controllers['match_mode']?.text.trim() ?? 'best';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('When the image is found', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            M3EChip(
              label: 'Tap best match',
              type: M3EChipType.filter,
              selected: selected != 'all',
              onPressed: () => setState(() => _controllers['match_mode']?.text = 'best'),
            ),
            M3EChip(
              label: 'Tap all matches',
              type: M3EChipType.filter,
              selected: selected == 'all',
              onPressed: () => setState(() => _controllers['match_mode']?.text = 'all'),
            ),
          ],
        ),
        Text(
          'All matches is limited to eight confident results inside the selected area.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _aiMatchChoice() {
    final selected = _text(_step['match_mode'], 'best');
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Which match?', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: M3EChip(label: 'Best', type: M3EChipType.filter, selected: selected == 'best', onPressed: () => setState(() => _step['match_mode'] = 'best'))),
            const SizedBox(width: 6),
            Expanded(child: M3EChip(label: 'First', type: M3EChipType.filter, selected: selected == 'first', onPressed: () => setState(() => _step['match_mode'] = 'first'))),
          ],
        ),
        const SizedBox(height: 4),
        Text('The AI checks the selected region before tapping.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }

  Future<void> _pickPointTarget() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      await MilaNative.pickScreenPoint();
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not open the point picker');
    }
  }

  Future<void> _pickVisibleTarget() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      Map<String, dynamic> request = <String, dynamic>{};
      if (_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) {
        request = await MilaNative.pickScreenArea(purpose: 'color', title: 'Pick colour');
      } else if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) {
        request = await MilaNative.pickScreenArea(purpose: 'image', title: 'Pick image');
      } else if (_type.contains('ocr') || _type == 'find_text' || _type == 'text_recognition' ||
          (_type == 'tap' && _tapMode == 'text')) {
        request = await MilaNative.pickScreenArea(purpose: 'text', title: 'Pick text');
      } else if (_aiScreenTypes.contains(_type)) {
        request = await MilaNative.pickScreenArea(purpose: 'area', title: 'Pick AI search area');
      } else if (_type == 'swipe' || _type == 'drag' || _type == 'multi_swipe') {
        request = await MilaNative.pickScreenGesture(title: 'Draw swipe path');
      } else if (_type == 'area_click' || _type == 'random_tap' ||
          (_type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area'))) {
        request = await MilaNative.pickScreenArea(purpose: 'area', title: 'Pick area');
      } else {
        await MilaNative.pickAccessibilityNode();
        return;
      }
      if (request['requiresAccessibility'] == true && mounted) {
        await _ensureAccessibilityAccess(context);
      }
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not open Pick');
    }
  }

  void _setJumpMode(String mode) {
    final controller = _controllers['jump_mode'];
    if (controller == null) return;
    setState(() {
      controller.text = mode;
      _error = null;
    });
  }

  Widget _tapModeSelector() {
    const modes = <(String, String)>[
      ('single', 'Tap'),
      ('double', 'Double tap'),
      ('hold', 'Long press'),
      ('repeat', 'Repeat taps'),
      ('button', 'Button'),
      ('text_control', 'Text control'),
      ('text', 'Text on screen'),
      ('image', 'Image'),
      ('color', 'Colour'),
      ('area', 'Area'),
      ('random_area', 'Random area'),
    ];
    return DropdownButtonFormField<String>(
      initialValue: modes.any((mode) => mode.$1 == _tapMode) ? _tapMode : 'single',
      decoration: const InputDecoration(
        labelText: 'Tap style',
        prefixIcon: Icon(Icons.touch_app_rounded),
        isDense: true,
      ),
      items: modes.map((mode) => DropdownMenuItem<String>(value: mode.$1, child: Text(mode.$2))).toList(),
      onChanged: (value) => setState(() {
        if (value == null) return;
        final previousMode = _tapMode;
        final durationController = _controllers['duration_ms'];
        final currentDuration = int.tryParse(durationController?.text.trim() ?? '');
        final previousDefault = MilaActionEditorModel.defaultDurationForMode(previousMode);
        final nextDefault = MilaActionEditorModel.defaultDurationForMode(value);
        _tapMode = value;
        if (currentDuration == null ||
            currentDuration == previousDefault ||
            (value == 'hold' && currentDuration < 350)) {
          durationController?.text = nextDefault.toString();
        }
        if (value == 'repeat') {
          if ((_controllers['count']?.text.trim() ?? '').isEmpty) _controllers['count']?.text = '3';
          if ((_controllers['interval_ms']?.text.trim() ?? '').isEmpty) _controllers['interval_ms']?.text = '90';
        }
        _error = null;
      }),
    );
  }

  Widget _tapDurationControl() {
    final maximum = _tapMode == 'hold' ? 5000 : 1000;
    final minimum = _tapMode == 'hold' ? 350 : 1;
    final fallback = MilaActionEditorModel.defaultDurationForMode(_tapMode);
    final duration = _int(_controllers['duration_ms']?.text, fallback).clamp(minimum, maximum).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Press duration')),
          Text('${duration.round()} ms'),
        ]),
        Slider(
          value: duration,
          min: minimum.toDouble(),
          max: maximum.toDouble(),
          divisions: maximum > 1000 ? 99 : 49,
          onChanged: (value) => setState(() {
            _controllers['duration_ms']?.text = value.round().toString();
          }),
        ),
      ],
    );
  }

  Widget _pasteModeSelector() {
    final selected = _controllers['jump_mode']?.text.trim() ?? 'sequential';
    const modes = <(String, String)>[
      ('sequential', '1 → 2 → 3'),
      ('random', 'Random'),
      ('jump1', 'Jump1 · 1, 3, 5…'),
      ('jump2', 'Jump2 · 2, 4, 6…'),
    ];
    return Wrap(spacing: 7, runSpacing: 7, children: modes.map((mode) => M3EChip(
      label: mode.$2, type: M3EChipType.filter, selected: selected == mode.$1,
      onPressed: () => _setJumpMode(mode.$1),
    )).toList());
  }


  Future<void> _resetTextGroupProgress() async {
    final groupId = _controllers['target']?.text.trim() ?? '';
    if (groupId.isEmpty) {
      _showMessage(context, 'Choose a saved text group first');
      return;
    }
    try {
      await MilaNative.resetTextGroupCursor(widget.taskId, groupId);
      if (mounted) _showMessage(context, 'Saved text-group progress reset');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not reset progress: ' + error.toString());
    }
  }

  Future<void> _chooseTextGroup() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final groups = _mapList(data['textGroups']);
      if (groups.isEmpty) {
        _showMessage(context, 'Create a text group in Automation tools first');
        return;
      }
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose text group'),
          children: groups.map((group) => SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, group),
            child: M3EListItem(
              headline: _text(group['name'], 'Text group'),
              supportingText: _mapList(group['items']).length.toString() + ' items',
            ),
          )).toList(),
        ),
      );
      if (selected == null || !mounted) return;
      final id = _text(selected['id'], _text(selected['name']));
      _controllers['target']?.text = id;
      if (mounted) _showMessage(context, 'Text list selected');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not load text groups: ' + error.toString());
    }
  }

  Future<void> _chooseSubtask() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final currentId = _text(_step['id']);
      final tasks = _mapList(data['tasks'])
          .where((task) =>
              _text(task['id']).isNotEmpty &&
              _text(task['id']) != widget.taskId &&
              _text(task['id']) != currentId &&
              task['enabled'] != false)
          .toList()
        ..sort((a, b) => _text(a['name']).toLowerCase().compareTo(
              _text(b['name']).toLowerCase(),
            ));
      if (tasks.isEmpty) {
        _showMessage(context, 'Create another automation first');
        return;
      }

      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose automation'),
          children: tasks.map((task) => M3EListItem(
            headline: _text(task['name'], 'Automation'),
            supportingText: _mapList(task['steps']).length.toString() + ' steps',
            leading: const Icon(Icons.playlist_play_rounded),
            onTap: () => Navigator.pop(dialogContext, task),
          )).toList(growable: false),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() {
        _controllers['task_id']?.text = _text(selected['id']);
        _controllers['task_name']?.text = _text(selected['name']);
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        _showMessage(context, 'Could not load saved automations: ' + error.toString());
      }
    }
  }

  Future<void> _chooseRecognitionResource() async {
    if (_recognitionAssets.isEmpty) {
      _showMessage(context, 'Save a recognition resource first');
      return;
    }
    final asset = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose recognition resource'),
        children: _recognitionAssets.map((item) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, item),
          child: M3EListItem(
            headline: _text(item['name'], 'Recognition resource'),
            supportingText: _text(item['kind']) + ' · ' + _text(item['asset_group'], 'Default'),
          ),
        )).toList(),
      ),
    );
    if (asset == null) return;
    final kind = _text(asset['kind']);
    final value = _text(asset['value']);
    if (kind == 'image') _controllers['image_uri']?.text = value;
    else if (kind == 'color') _controllers['color']?.text = value;
    else {
      _controllers['target']?.text = value;
      _controllers['view_id']?.text = _text(asset['view_id']);
      _controllers['description']?.text = _text(asset['description']);
    }
  }

  Future<void> _saveRecognitionResource() async {
    final type = _type;
    final mode = type == 'tap' ? _tapMode : type;
    String kind = 'button';
    String value = _controllers['target']?.text.trim() ?? '';
    if (type.contains('image') || mode == 'image') {
      kind = 'image';
      value = _controllers['image_uri']?.text.trim() ?? '';
    } else if (type.contains('color') || mode == 'color') {
      kind = 'color';
      value = _controllers['color']?.text.trim() ?? '';
    } else if (value.isEmpty) {
      value = _controllers['view_id']?.text.trim() ?? '';
    }
    if (value.isEmpty) {
      _showMessage(context, 'Enter a button, color or image reference first');
      return;
    }
    final name = TextEditingController();
    String selectedGroup = _recognitionGroups.first;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Save recognition resource'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Resource name')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selectedGroup,
                  items: _recognitionGroups.map((group) => DropdownMenuItem(value: group, child: Text(group))).toList(),
                  onChanged: (value) => setDialogState(() => selectedGroup = value ?? selectedGroup),
                  decoration: const InputDecoration(labelText: 'Resource group'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (save == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveRecognitionAsset(name.text.trim(), kind, value, selectedGroup);
      await _reloadRecognitionAssets();
      _showMessage(context, 'Recognition resource saved');
    }
    name.dispose();
  }

  Widget? _friendlyTimingPreset() {
    if (_type == 'wait' || _type == 'delay') {
      final current = _int(_controllers['duration_ms']?.text, 1000);
      final selected = current <= 1000 ? '1 s' : current <= 2000 ? '2 s' : current <= 5000 ? '5 s' : '10 s';
      return _choiceRow('Wait time', const ['1 s', '2 s', '5 s', '10 s'], selected, (value) {
        const milliseconds = <String, String>{'1 s': '1000', '2 s': '2000', '5 s': '5000', '10 s': '10000'};
        _controllers['duration_ms']?.text = milliseconds[value]!;
        setState(() {});
      });
    }
    final isClick = _type.contains('tap') || _type.contains('click') || _type.contains('press') || _type == 'swipe' || _type == 'drag';
    if (!isClick) return null;
    final intervalKey = _type == 'repeat_click' || _type == 'area_click' || (_type == 'tap' && (_tapMode == 'repeat' || _tapMode == 'area'))
        ? 'interval_ms' : 'delay_ms';
    final current = _int(_controllers[intervalKey]?.text, 90);
    final selected = current <= 60 ? 'Fast' : current >= 150 ? 'Slow' : 'Normal';
    return _choiceRow('Speed', const ['Fast', 'Normal', 'Slow'], selected, (value) {
      const milliseconds = <String, String>{'Fast': '45', 'Normal': '90', 'Slow': '180'};
      _controllers[intervalKey]?.text = milliseconds[value]!;
      setState(() {});
    });
  }

  Widget _choiceRow(String title, List<String> options, String selected, ValueChanged<String> onSelected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, runSpacing: 7, children: options.map((value) => M3EChip(
          label: value, type: M3EChipType.filter, selected: selected == value, onPressed: () => onSelected(value),
        )).toList()),
      ],
    );
  }


  Widget? _friendlyMatchPreset() {
    if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) {
      final raw = num.tryParse(_controllers['threshold']?.text ?? '') ?? 0.82;
      final selected = raw < 0.75 ? 'Flexible' : raw < 0.9 ? 'Balanced' : 'Exact';
      return _choiceRow('Match', const ['Flexible', 'Balanced', 'Exact'], selected, (value) {
        const values = <String, String>{'Flexible': '0.68', 'Balanced': '0.82', 'Exact': '0.94'};
        _controllers['threshold']?.text = values[value]!;
        setState(() {});
      });
    }
    if (_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) {
      final raw = _int(_controllers['tolerance']?.text, 20);
      final selected = raw >= 35 ? 'Similar' : raw >= 12 ? 'Balanced' : 'Exact';
      return _choiceRow('Colour match', const ['Similar', 'Balanced', 'Exact'], selected, (value) {
        const values = <String, String>{'Similar': '45', 'Balanced': '20', 'Exact': '6'};
        _controllers['tolerance']?.text = values[value]!;
        setState(() {});
      });
    }
    if (_type.contains('text') || _type.contains('ocr') || (_type == 'tap' && (_tapMode == 'text' || _tapMode == 'text_control'))) {
      final raw = (_controllers['match_mode']?.text ?? 'contains').toLowerCase();
      final selected = raw == 'exact' ? 'Exact' : raw == 'any' ? 'Any text' : 'Contains';
      return _choiceRow('Text match', const ['Contains', 'Exact', 'Any text'], selected, (value) {
        const values = <String, String>{'Contains': 'contains', 'Exact': 'exact', 'Any text': 'any'};
        _controllers['match_mode']?.text = values[value]!;
        setState(() {});
      });
    }
    return null;
  }


  Widget? _friendlyUiChangeScope() {
    if (_type != 'wait_ui_change') return null;
    final scope = _controllers['ui_change_scope']?.text.trim().toLowerCase() ?? 'any';
    const labels = <String, String>{
      'any': 'Any change',
      'content': 'Content',
      'window': 'Window',
      'interaction': 'Interaction',
    };
    final selected = labels[scope] == null ? 'Any change' : labels[scope]!;
    return _choiceRow(
      'Wait for',
      labels.values.toList(growable: false),
      selected,
      (value) {
        final entry = labels.entries.firstWhere((item) => item.value == value);
        _controllers['ui_change_scope']?.text = entry.key;
        setState(() {});
      },
    );
  }

  Widget? _friendlyScanRatePreset() {
    final imageWait = _type == 'wait_image' || _type == 'wait_image_gone';
    final aiWait = _type == 'ai_wait_for' || _type == 'ai_wait_until_gone';
    if (!imageWait && !aiWait) return null;

    final rates = aiWait
        ? const <String, int>{
            '0.2/sec': 5000,
            '0.5/sec': 2000,
            '1/sec': 1000,
            '2/sec': 500,
          }
        : const <String, int>{
            '0.5/sec': 2000,
            '1/sec': 1000,
            '2/sec': 500,
            '3/sec': 333,
            '5/sec': 200,
          };
    final pollMs = _int(_controllers['poll_ms']?.text, aiWait ? 1000 : 333);
    final selected = rates.entries.reduce((a, b) =>
      (a.value - pollMs).abs() <= (b.value - pollMs).abs() ? a : b).key;
    return _choiceRow(aiWait ? 'AI check rate' : 'Scan rate', rates.keys.toList(growable: false), selected, (value) {
      _controllers['poll_ms']?.text = rates[value]!.toString();
      setState(() {});
    });
  }

  Widget? _friendlyTapCountPreset() {
    final repeatTap = _type == 'repeat_click' || (_type == 'tap' && _tapMode == 'repeat');
    final areaTap = _type == 'area_click' || (_type == 'tap' && _tapMode == 'area');
    if (!repeatTap && !areaTap && _type != 'loop') return null;
    final raw = int.tryParse(_controllers['count']?.text ?? '') ?? 1;
    const options = <int>[1, 3, 5, 10];
    final selected = options.contains(raw) ? raw : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_type == 'loop' ? 'Repeat' : 'Taps per target',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, children: options.map((value) => M3EChip(
          label: value.toString(), type: M3EChipType.filter, selected: selected == value,
          onPressed: () => setState(() => _controllers['count']?.text = value.toString()),
        )).toList()),
      ],
    );
  }


  Widget _stepDestination(String key, String label) {
    final current = int.tryParse(_controllers[key]?.text ?? '');
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('Continue normally')),
      ...widget.availableSteps.asMap().entries
          .where((entry) => _text(entry.value['id']) != _text(_step['id']))
          .map((entry) {
        final stepType = _text(entry.value['type'], 'Step');
        final stepLabel = _label(stepType);
        return DropdownMenuItem<int?>(
          value: entry.key,
          child: Text('Step ' + (entry.key + 1).toString() + ' · ' + stepLabel,
              overflow: TextOverflow.ellipsis),
        );
      }),
    ];
    return DropdownButtonFormField<int?>(
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: (value) => setState(() {
        if (value == null) {
          _controllers[key]?.clear();
        } else {
          _controllers[key]?.text = value.toString();
        }
      }),
    );
  }

  Widget _groupDestination() {
    final groups = widget.availableSteps
        .map((step) => _text(step['group_name']).trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final current = _controllers['group_name']?.text.trim() ?? '';
    return DropdownButtonFormField<String>(
      initialValue: groups.contains(current) ? current : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Action group'),
      items: groups.map((name) => DropdownMenuItem<String>(
        value: name,
        child: Text(name, overflow: TextOverflow.ellipsis),
      )).toList(),
      onChanged: (value) => setState(() {
        _controllers['group_name']?.text = value ?? '';
      }),
    );
  }

  Widget _friendlyLoopCountPreset() {
    final current = _int(_controllers['count']?.text, 3);
    const options = <int>[2, 3, 5, 10];
    final selected = options.contains(current) ? current : 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Repeat steps', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, children: options.map((value) => M3EChip(
          label: value.toString(), type: M3EChipType.filter, selected: selected == value,
          onPressed: () => setState(() => _controllers['count']?.text = value.toString()),
        )).toList()),
      ],
    );
  }


  Widget _stepOutcomeSettings() {
    const failureOptions = <String, String>{
      'continue': 'Continue',
      'stop': 'Stop',
      'retry': 'Retry',
      'jump': 'Jump to',
    };
    var selectedFailure = failureOptions.containsKey(_controllers['on_fail']?.text)
        ? _controllers['on_fail']!.text
        : 'continue';
    var retryCount = int.tryParse(_controllers['retry_count']?.text ?? '') ?? 1;
    return StatefulBuilder(
      builder: (context, setOutcomeState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('If success', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _stepDestination('success_to_step', 'Next step'),
          const SizedBox(height: 14),
          const Text('If failed', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: selectedFailure,
            decoration: const InputDecoration(labelText: 'When a step fails'),
            items: failureOptions.entries.map((entry) => DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value),
            )).toList(),
            onChanged: (value) {
              if (value == null) return;
              setOutcomeState(() => selectedFailure = value);
              _controllers['on_fail']?.text = value;
              setState(() {});
            },
          ),
          if (selectedFailure == 'retry') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: <int>[1, 2, 3, 5, 10].contains(retryCount) ? retryCount : 1,
              decoration: const InputDecoration(labelText: 'Retry times'),
              items: const [1, 2, 3, 5, 10].map((value) => DropdownMenuItem(
                value: value,
                child: Text(value.toString()),
              )).toList(),
              onChanged: (value) {
                if (value == null) return;
                setOutcomeState(() => retryCount = value);
                _controllers['retry_count']?.text = value.toString();
              },
            ),
          ],
          if (selectedFailure == 'jump') ...[
            const SizedBox(height: 8),
            _stepDestination('fail_to_step', 'Jump to'),
          ],
        ],
      ),
    );
  }

  void _save() {
    final changed = _copyMap(_step);
    changed['type'] = _type;
    for (final key in _fieldKeys) {
      final value = _controllers[key]?.text ?? '';
      if (_jsonKeys.contains(key)) {
        try {
          if (value.trim().isNotEmpty) changed[key] = jsonDecode(value);
          else changed.remove(key);
        } catch (_) {
          setState(() => _error = 'The ' + key + ' field must contain valid JSON');
          return;
        }
      } else if (_numberKeys.contains(key)) {
        if (value.trim().isEmpty) {
          changed.remove(key);
        } else {
          final parsed = num.tryParse(value.trim());
          if (parsed == null) {
            setState(() => _error = 'Enter a valid number for ' + key);
            return;
          }
          changed[key] = parsed;
        }
      } else if (value.trim().isNotEmpty) {
        changed[key] = value;
      } else {
        changed.remove(key);
      }
    }
    for (final key in _boolKeys) {
      changed[key] = _switchValues[key] ?? false;
    }
    for (final entry in _extraFields.entries) {
      if (_fieldKeys.contains(entry.key) ||
          _boolKeys.contains(entry.key) ||
          entry.key == 'id' ||
          entry.key == 'type') {
        continue;
      }
      changed[entry.key] = entry.value;
    }
    if (_type == 'repeat_click' || (_type == 'tap' && _tapMode == 'repeat')) {
      if (_text(changed['target']).trim().isEmpty &&
          !_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'Pick a target first');
        return;
      }
      final count = changed['count'];
      final duration = changed['duration_ms'];
      final interval = changed['interval_ms'];
      final offset = changed['random_offset'] ?? 0;
      if (count is! num || count < 1 || count > 100 ||
          duration is! num || duration < 40 || duration > 60000 ||
          interval is! num || interval < 20 || interval > 5000 ||
          offset is! num || offset < 0 || offset > 300) {
        setState(() => _error = 'Check click count (1–100), duration (40–60000 ms), interval (20–5000 ms) and offset (0–300 px)');
        return;
      }
    }
    if (_type == 'area_click' || _type == 'random_tap' || (_type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area'))) {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) ||
          (changed['x2'] as num) <= (changed['x'] as num) ||
          (changed['y2'] as num) <= (changed['y'] as num)) {
        setState(() => _error = 'Select a valid rectangle with right > left and bottom > top');
        return;
      }
      if (_type == 'area_click' || (_type == 'tap' && _tapMode == 'area')) {
        final count = changed['count'];
        final duration = changed['duration_ms'];
        final interval = changed['interval_ms'];
        final offset = changed['random_offset'] ?? 0;
        if (count is! num || count < 1 || count > 100 ||
            duration is! num || duration < 40 || duration > 60000 ||
            interval is! num || interval < 20 || interval > 5000 ||
            offset is! num || offset < 0 || offset > 300) {
          setState(() => _error = 'Check area tap count (1–100), duration (40–60000 ms), interval (20–5000 ms) and offset (0–300 px)');
          return;
        }
      }
    }
    if (_type == 'tap') {
      final hasPickedTarget = switch (_tapMode) {
        'image' => _text(changed['image_uri']).trim().isNotEmpty,
        'color' => _text(changed['color']).trim().isNotEmpty,
        'area' || 'random_area' => _hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']),
        _ => _text(changed['target']).trim().isNotEmpty ||
            _hasCoordinates(changed, const <String>['x', 'y']),
      };
      if (!hasPickedTarget) {
        setState(() => _error = _tapMode == 'image'
            ? 'Pick an image first'
            : _tapMode == 'color'
                ? 'Pick a colour first'
                : _tapMode == 'text'
                    ? 'Choose the screen text to tap'
                    : _tapMode == 'area' || _tapMode == 'random_area'
                        ? 'Pick an area first'
                        : 'Pick a target first');
        return;
      }
    }
    if (_type == 'swipe') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) &&
          (changed['points'] is! List || (changed['points'] as List).length < 2)) {
        setState(() => _error = 'Pick a swipe path');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 400) < 100) {
        setState(() => _error = 'Swipe duration must be at least 100 ms');
        return;
      }
    }
    if (_type == 'paste_text_group' || _type == 'paste_text_group_all') {
      final target = _text(changed['target']).trim();
      if (target.isEmpty) {
        setState(() => _error = 'Choose a saved text group first');
        return;
      }
      final mode = _text(changed['jump_mode'], 'sequential').trim().toLowerCase();
      changed['jump_mode'] = const <String>{
        'sequential', 'random', 'jump1', 'jump2',
      }.contains(mode) ? mode : 'sequential';
      changed.remove('cursor_variable');
      changed.remove('sequential');
      changed.remove('jump_enabled');
      changed.remove('jump_count');
      changed.remove('random_selection');
    }
    if (_aiScreenTypes.contains(_type)) {
      if (_text(changed['ai_prompt']).trim().isEmpty) {
        setState(() => _error = 'Describe what AI should look for');
        return;
      }
      if (changed['allow_ai_screen_upload'] != true) {
        setState(() => _error = 'Allow screen sharing for this AI step before saving');
        return;
      }
      if (_type == 'ai_read_value' && _text(changed['var_name']).trim().isEmpty) {
        setState(() => _error = 'Choose a variable to store the value');
        return;
      }
    }
    if (_type == 'send_broadcast' && changed['allow_broadcast'] != true) {
      setState(() => _error = 'Enable broadcast consent before saving this action');
      return;
    }
    if (_type == 'intent_uri' && changed['allow_intent_uri'] != true) {
      setState(() => _error = 'Review and approve this Intent URI before saving');
      return;
    }
    if ((_type == 'request_get' || _type == 'online_recognition') && changed['allow_network'] != true) {
      setState(() => _error = 'Enable network consent before saving this action');
      return;
    }
    if (_type == 'microtask') {
      final steps = changed['microtask_steps'];
      if (steps is! List || steps.isEmpty) {
        setState(() => _error = 'Add at least one action to this group');
        return;
      }
    }
    if (_type == 'conditional_branch_group') {
      final branches = changed['branches'];
      if (branches is! List || branches.isEmpty) {
        setState(() => _error = 'Add at least one condition');
        return;
      }
      for (final branch in branches.whereType<Map>()) {
        if (_text(branch['target']).trim().isEmpty) {
          setState(() => _error = 'Pick or enter a condition target');
          return;
        }
        if (branch['actions'] is! List || (branch['actions'] as List).isEmpty) {
          setState(() => _error = 'Add at least one action to each condition');
          return;
        }
      }
    }
    if (_type == 'tap') {
      changed['tap_mode'] = _tapMode;
      changed['type'] = MilaActionEditorModel.executionType(_type, _tapMode);
    }
    widget.onSaved(changed);
  }

  Widget _sequenceEditor(String key, String title) {
    return _NestedActionSequenceEditor(
      key: ValueKey<String>('sequence-' + _text(_step['id']) + '-' + key),
      title: title,
      taskId: widget.taskId,
      catalog: widget.catalog,
      recognitionAssets: _recognitionAssets,
      recognitionGroups: _recognitionGroups,
      initial: _mapList(_step[key]),
      defaultValues: _defaultValuesForNested,
      labelFor: _label,
      iconFor: _actionIconForEditor,
      onChanged: (updated) {
        setState(() {
          _step[key] = updated;
          _controllers[key]?.text = _pretty(updated);
        });
      },
    );
  }

  Widget _branchEditor() {
    return _NestedBranchEditor(
      key: ValueKey<String>('branches-' + _text(_step['id'])),
      taskId: widget.taskId,
      catalog: widget.catalog,
      recognitionAssets: _recognitionAssets,
      recognitionGroups: _recognitionGroups,
      initial: _mapList(_step['branches']),
      defaultValues: _defaultValuesForNested,
      labelFor: _label,
      iconFor: _actionIconForEditor,
      onChanged: (branches) {
        setState(() {
          _step['branches'] = branches;
          _controllers['branches']?.text = _pretty(branches);
        });
      },
    );
  }

  Map<String, dynamic> _defaultValuesForNested(String type) {
    switch (type) {
      case 'tap':
        return <String, dynamic>{'duration_ms': 65};
      case 'double_tap':
        return <String, dynamic>{'duration_ms': 45};
      case 'long_press':
        return <String, dynamic>{'duration_ms': 600};
      case 'swipe':
        return <String, dynamic>{'duration_ms': 400};
      case 'repeat_click':
        return <String, dynamic>{'count': 3, 'duration_ms': 45, 'interval_ms': 90};
      default:
        return <String, dynamic>{};
    }
  }

  IconData _actionIconForEditor(String type) {
    if (type.contains('tap') || type.contains('click') || type.contains('press')) {
      return Icons.touch_app_rounded;
    }
    if (type.contains('swipe') || type.contains('scroll')) return Icons.swipe_rounded;
    if (type.contains('text') || type.contains('paste') || type.contains('input')) {
      return Icons.text_fields_rounded;
    }
    if (type.contains('image') || type.contains('color') || type.contains('ocr')) {
      return Icons.center_focus_strong_rounded;
    }
    if (type.contains('wait') || type.contains('time')) return Icons.timer_outlined;
    if (type.contains('jump') || type.contains('loop') || type.startsWith('if_')) {
      return Icons.alt_route_rounded;
    }
    return Icons.bolt_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final variableActions = const <String>{
      'set_variable',
      'math_variable',
      'text_variable',
      'random_number',
      'set_variables',
    }.contains(_type);
    final needsPicker = !_aiScreenTypes.contains(_type) &&
        (_type.contains('tap') || _type.contains('click') ||
            _type.contains('press') || _type.contains('swipe') ||
            _type.contains('drag') || _type.contains('scroll') ||
            _type.contains('image') || (_type == 'tap' && _tapMode == 'image') ||
            _type.contains('color') || (_type == 'tap' && _tapMode == 'color') ||
            _type.contains('ocr') || _type.contains('text') ||
            _type.contains('button') || _type.contains('node') ||
            _type == 'find_text' || _type == 'text_recognition');
    final hasSelectedPoint = _controllers['x']?.text.trim().isNotEmpty == true &&
        _controllers['y']?.text.trim().isNotEmpty == true;
    final hasSelectedArea = hasSelectedPoint &&
        _controllers['x2']?.text.trim().isNotEmpty == true &&
        _controllers['y2']?.text.trim().isNotEmpty == true;
    final tapAreaMode = _type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area');
    final selectedTargetLabel = _type == 'tap' && _tapMode == 'image'
        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'Pick an image')
        : _type == 'tap' && _tapMode == 'color'
            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'Pick a colour')
            : _type == 'tap' && _tapMode == 'text'
                ? (_controllers['target']?.text.trim().isNotEmpty == true ? _controllers['target']!.text : 'Pick text')
                : tapAreaMode
                    ? (hasSelectedArea ? 'Area selected' : 'Pick an area')
                    : _controllers['target']?.text.trim().isNotEmpty == true
                        ? _controllers['target']!.text
                        : _type == 'area_click' || _type == 'random_tap'
                            ? (hasSelectedArea ? 'Area selected' : 'Pick an area')
                            : _type == 'swipe' || _type == 'drag'
                                ? (hasSelectedArea ? 'Path selected' : 'Pick a path')
                                : hasSelectedPoint
                                    ? 'Screen target selected'
                                    : (_type.contains('image') || (_type == 'tap' && _tapMode == 'image'))
                                        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'No image selected')
                                        : (_type.contains('color') || (_type == 'tap' && _tapMode == 'color'))
                                            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'No colour selected')
                                            : 'Pick a target';
    final hasSelectedTarget = tapAreaMode || _type == 'area_click' || _type == 'random_tap'
        ? hasSelectedArea
        : hasSelectedPoint ||
            _controllers['target']?.text.trim().isNotEmpty == true ||
            _controllers['image_uri']?.text.trim().isNotEmpty == true ||
            _controllers['color']?.text.trim().isNotEmpty == true;

    final friendlyTiming = _friendlyTimingPreset();
    final friendlyMatch = _friendlyMatchPreset();
    final friendlyCount = _friendlyTapCountPreset();
    final friendlyScanRate = _friendlyScanRatePreset();
    final friendlyUiChangeScope = _friendlyUiChangeScope();
    final imageUri = _controllers['image_uri']?.text.trim() ?? '';
    final colorValue = _controllers['color']?.text.trim() ?? '';
    final hasColorSample = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colorValue);
    final selectedColor = hasColorSample
        ? Color(int.parse('FF' + colorValue.substring(1), radix: 16))
        : null;
    final isTextMatch = const <String>{
      'if_text', 'tap_text', 'wait_text', 'if_ocr_text',
      'tap_ocr_text', 'find_text', 'text_recognition',
    }.contains(_type) || (_type == 'tap' && (_tapMode == 'text' || _tapMode == 'text_control'));
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
              if (_aiScreenTypes.contains(_type)) ...[
                M3ETextField(
                  key: const ValueKey<String>('ai-screen-prompt'),
                  controller: _controllers['ai_prompt'],
                  label: 'What should AI look for?',
                  placeholder: 'Describe the visible item or screen state',
                  leading: const Icon(Icons.auto_awesome_rounded),
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty
                            ? 'Custom search area selected'
                            : 'Search the full screen',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                    M3EButton.outlined(
                      onPressed: _pickVisibleTarget,
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: Text(_step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty ? 'Change area' : 'Pick area'),
                    ),
                    if (_step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty)
                      M3EIconButton(
                        tooltip: 'Clear search area',
                        icon: const Icon(Icons.close_rounded),
                        variant: M3EIconButtonVariant.standard,
                        onPressed: () => setState(() {
                          _step.remove('recognition_region');
                          _controllers['recognition_region']?.text = '{}';
                        }),
                      ),
                  ],
                ),
                if (_type == 'ai_read_value') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['var_name']),
                ],
                if (_type == 'ai_find_tap' ||
                    _type == 'ai_find_double_tap' ||
                    _type == 'ai_find_long_press' ||
                    _type == 'ai_find_scroll_down' ||
                    _type == 'ai_find_scroll_up' ||
                    _type == 'ai_find_tap_all') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['expected_result']),
                ],
                if (_type == 'ai_find_tap' ||
                    _type == 'ai_find_double_tap' ||
                    _type == 'ai_find_long_press' ||
                    _type == 'ai_find_scroll_down' ||
                    _type == 'ai_find_scroll_up') ...[
                  const SizedBox(height: 10),
                  _aiMatchChoice(),
                ],
                if (_type == 'ai_wait_for' || _type == 'ai_wait_until_gone') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['timeout_ms']),
                ],
                const SizedBox(height: 8),
                M3ECard(
                  variant: M3ECardVariant.filled,
                  expanded: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.screen_share_outlined,
                        color: Theme.of(context).colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Share screen with AI',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      M3ESwitch(
                        value: _switchValues['allow_ai_screen_upload'] ?? false,
                        semanticLabel: 'Allow screen sharing for this step',
                        onChanged: (value) => setState(() => _switchValues['allow_ai_screen_upload'] = value),
                      ),
                    ],
                  ),
                ),
              ],
              if (_type == 'tap') ...[
                _tapModeSelector(),
                if (MilaActionEditorModel.needsDuration(_tapMode)) ...[
                  const SizedBox(height: 8),
                  _tapDurationControl(),
                ],
              ],
              if (_type == 'tap' && _tapMode == 'image') ...[
                const SizedBox(height: 10),
                _imageTapMatchSelector(),
              ],
              if (needsPicker) ...[
                M3ECard(
                  variant: hasSelectedTarget ? M3ECardVariant.filled : M3ECardVariant.outlined,
                  expanded: true,
                  padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                  child: Row(children: [
                    Icon((_type.contains('image') || (_type == 'tap' && _tapMode == 'image'))
                      ? Icons.image_outlined
                      : (_type.contains('color') || (_type == 'tap' && _tapMode == 'color'))
                        ? Icons.palette_outlined
                        : _type.contains('text') || _type.contains('ocr') ? Icons.text_fields_rounded : Icons.touch_app_rounded,
                      color: Theme.of(context).colorScheme.primary, size: 21),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(selectedTargetLabel, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(hasSelectedTarget ? 'Target selected' : 'Choose a live screen target',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ])),
                    FilledButton.icon(
                      onPressed: _pickVisibleTarget,
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: Text(hasSelectedTarget ? 'Change' : 'Pick'),
                    ),
                    if (_type == 'tap' || _type == 'double_tap' || _type == 'long_press' ||
                        _type == 'repeat_click' || _type == 'multi_tap')
                      M3EIconButton(
                        tooltip: 'Pick exact point',
                        variant: M3EIconButtonVariant.standard,
                        onPressed: _pickPointTarget,
                        icon: const Icon(Icons.add_location_alt_rounded),
                      ),
                  ]),
                ),
              ],
              if (friendlyTiming != null) ...[
                const SizedBox(height: 12),
                friendlyTiming,
              ],
              if (friendlyMatch != null) ...[
                const SizedBox(height: 12),
                friendlyMatch,
              ],
              if (friendlyScanRate != null) ...[
                const SizedBox(height: 12),
                friendlyScanRate,
              ],
              if (friendlyUiChangeScope != null) ...[
                const SizedBox(height: 12),
                friendlyUiChangeScope,
              ],
              if (friendlyCount != null) ...[
                const SizedBox(height: 12),
                friendlyCount,
              ],
              if (_type == 'wait_ui_change') ...[
                ..._fields(const <String>['target_package', 'timeout_ms']),
              ],
              if (_type == 'wait_image' || _type == 'wait_image_gone') ...[
                ..._fields(const <String>['timeout_ms', 'recognition_precision']),
              ],
              if (_type == 'wait_color' || _type == 'wait_color_gone' ||
                  _type == 'wait_text_gone') ...[
                ..._fields(const <String>['timeout_ms', 'poll_ms']),
              ],
              if (isTextMatch) ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['target'], label: 'Text to find', placeholder: 'Visible text to match', leading: const Icon(Icons.text_fields_rounded), minLines: 1, maxLines: 3),
              ],
              if (_type == 'paste_text') ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['target'], label: 'Text to paste', placeholder: 'Text to insert', leading: const Icon(Icons.content_paste_rounded), minLines: 2, maxLines: 5),
              ],
              if (_type == 'set_text') ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['value'], label: 'Text to enter', placeholder: 'Text to type into the selected field', leading: const Icon(Icons.text_fields_rounded), minLines: 2, maxLines: 5),
              ],
              if (_type == 'run_subtask') ...[
                OutlinedButton.icon(
                  onPressed: _chooseSubtask,
                  icon: const Icon(Icons.playlist_play_rounded),
                  label: const Text('Choose automation'),
                ),
                if (_controllers['task_name']?.text.trim().isNotEmpty == true)
                  M3EListItem(
                    headline: _controllers['task_name']!.text,
                    supportingText: 'Automation selected',
                    leading: const Icon(Icons.check_circle_rounded),
                  ),
              ],
              if (_type == 'jump') ...[
                const SizedBox(height: 8),
                _stepDestination('target', 'Jump to'),
              ],
              if (_type == 'jump_group') ...[
                const SizedBox(height: 8),
                _groupDestination(),
              ],
              if (_type == 'loop') ...[
                const SizedBox(height: 8),
                _friendlyLoopCountPreset(),
                ..._switches(const <String>['infinite']),
              ],
              if ((_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) && imageUri.startsWith('file:')) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    File.fromUri(Uri.parse(imageUri)),
                    height: 108,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 72,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                ),
              ],
              if ((_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) && selectedColor != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: selectedColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text('Colour selected', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
              if (_type == 'microtask') ...[
                const SizedBox(height: 8),
                _sequenceEditor('microtask_steps', 'Actions in this group'),
              ],
              if (_type == 'loop') ...[
                const SizedBox(height: 8),
                _sequenceEditor('microtask_steps', 'Actions to repeat'),
              ],
              if (_type == 'conditional_branch_group') ...[
                const SizedBox(height: 8),
                _branchEditor(),
                _sequenceEditor('else_actions', 'Otherwise'),
              ],
              if (_type == 'paste_text_group' || _type == 'paste_text_group_all') ...[
                Row(
                  children: [
                    Expanded(child: M3EButton.outlined(onPressed: _chooseTextGroup, icon: const Icon(Icons.list_alt_rounded), child: const Text('Choose text list'))),
                    M3EIconButton(tooltip: 'Reset progress', onPressed: _resetTextGroupProgress, icon: const Icon(Icons.restart_alt_rounded), variant: M3EIconButtonVariant.standard),
                  ],
                ),
                const SizedBox(height: 8),
                _pasteModeSelector(),
                ..._switches(const <String>['skip_on_failure']),
              ],
              if (_type.contains('image') || _type.contains('color') ||
                  (_type == 'tap' && (_tapMode == 'image' || _tapMode == 'color'))) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) ...[
                      OutlinedButton.icon(
                        onPressed: _pickImageTemplate,
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('From device'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _pickImageSearchArea,
                        icon: const Icon(Icons.crop_free_rounded),
                        label: const Text('Search area'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _chooseRecognitionResource,
                      icon: const Icon(Icons.bookmark_outline_rounded),
                      label: const Text('Saved target'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveRecognitionResource,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save target'),
                    ),
                  ],
                ),
              ],
              if (variableActions) ...[
                ..._fields(const <String>['var_name', 'value']),
                ..._switches(const <String>['variable_persistent', 'use_variable_options']),
              ],
              if (_type == 'request_get' || _type == 'online_recognition')
                Row(children: [
                  const Expanded(child: Text('Allow this action to connect')),
                  M3ESwitch(value: _switchValues['allow_network'] ?? false, semanticLabel: 'Allow this action to connect',
                    onChanged: (value) => setState(() => _switchValues['allow_network'] = value)),
                ]),
              M3ECard(
                variant: M3ECardVariant.outlined,
                expanded: true,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Material(color: Colors.transparent, child: ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('On success / failure'), children: [_stepOutcomeSettings()])),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
    );
    final screenHeight = MediaQuery.of(context).size.height;
    final editorMaxHeight = (screenHeight - 220).clamp(260.0, 560.0).toDouble();
    return M3ECard(
      variant: M3ECardVariant.filled,
      expanded: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: editorMaxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                key: const ValueKey<String>('action-editor-form-scroll'),
                controller: _formScrollController,
                child: form,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _ActionTypePickerSheet extends StatefulWidget {
  const _ActionTypePickerSheet({
    required this.catalog,
    required this.labelFor,
    required this.iconFor,
    required this.searchFieldKey,
    required this.heightFactor,
    required this.title,
  });

  final List<Map<String, dynamic>> catalog;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final Key searchFieldKey;
  final double heightFactor;
  final String title;

  @override
  State<_ActionTypePickerSheet> createState() => _ActionTypePickerSheetState();
}

class _ActionTypePickerSheetState extends State<_ActionTypePickerSheet> {
  late final TextEditingController _search;
  String _category = 'Quick';

  static const Set<String> _tapVariants = <String>{
    'double_tap', 'long_press', 'repeat_click',
    'tap_button', 'tap_text', 'tap_ocr_text', 'tap_image', 'tap_color',
    'area_click', 'random_tap',
  };
  static const Set<String> _quick = <String>{
    'tap', 'swipe', 'wait', 'paste_text_group', 'set_text',
    'if_image', 'if_ocr_text', 'jump', 'loop', 'launch_app',
  };
  static const List<String> _categories = <String>[
    'Quick', 'Touch', 'Screen', 'Text', 'AI', 'Timing', 'Flow', 'Device', 'Apps', 'Values', 'All',
  ];

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final filtered = widget.catalog.where((item) {
      final type = _text(item['type']);
      if (_tapVariants.contains(type)) return false;
      final label = _text(item['label']).toLowerCase();
      final category = _text(item['category']);
      final matches = query.isEmpty || label.contains(query) || type.toLowerCase().contains(query);
      if (!matches) return false;
      if (query.isNotEmpty || _category == 'All') return true;
      if (_category == 'Quick') return _quick.contains(type);
      return category.toLowerCase() == _category.toLowerCase();
    }).toList(growable: false);
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * widget.heightFactor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              M3ETextField(key: widget.searchFieldKey, controller: _search, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.search, placeholder: 'Search actions', leading: const Icon(Icons.search_rounded), showClearButton: true),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final category = _categories[index];
                    return M3EChip(label: category, type: M3EChipType.filter, selected: _category == category, onPressed: () => setState(() => _category = category));
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? Center(child: Text(query.isEmpty ? 'No actions here' : 'No matching actions'))
                    : GridView.builder(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final type = _text(item['type']);
                          return M3ECard(
                            variant: M3ECardVariant.filled,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            onPressed: () => Navigator.of(context).pop(type),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(widget.iconFor(type), color: scheme.onSecondaryContainer, size: 19),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.labelFor(type),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Icon(Icons.add_rounded, size: 17, color: scheme.primary),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NestedActionSequenceEditor extends StatefulWidget {
  const _NestedActionSequenceEditor({
    super.key,
    required this.title,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.defaultValues,
    required this.labelFor,
    required this.iconFor,
    required this.onChanged,
  });

  final String title;
  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> initial;
  final Map<String, dynamic> Function(String type) defaultValues;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<_NestedActionSequenceEditor> createState() =>
      _NestedActionSequenceEditorState();
}

class _NestedActionSequenceEditorState
    extends State<_NestedActionSequenceEditor> {
  late List<Map<String, dynamic>> _steps;

  @override
  void initState() {
    super.initState();
    _steps = widget.initial.map(_copyMap).toList(growable: true);
  }

  @override
  void didUpdateWidget(covariant _NestedActionSequenceEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initial, widget.initial)) {
      _steps = widget.initial.map(_copyMap).toList(growable: true);
    }
  }

  void _emit() {
    widget.onChanged(_steps.map(_copyMap).toList(growable: false));
  }

  Future<String?> _chooseType() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ActionTypePickerSheet(
        catalog: widget.catalog,
        labelFor: widget.labelFor,
        iconFor: widget.iconFor,
        searchFieldKey: const ValueKey<String>('nested-action-library-search'),
        heightFactor: .68,
        title: 'Add action',
      ),
    );
  }

  void _add(String type) {
    final now = DateTime.now().microsecondsSinceEpoch;
    final next = <String, dynamic>{
      'id': 'nested-' + now.toString() + '-' + _steps.length.toString(),
      'type': type,
      'enabled': true,
      ...widget.defaultValues(type),
    };
    setState(() => _steps.add(next));
    _emit();
  }

  void _move(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _steps.length) return;
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= _steps.length) return;
    setState(() {
      final item = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, item);
    });
    _emit();
  }

  void _remove(int index) {
    if (index < 0 || index >= _steps.length) return;
    setState(() => _steps.removeAt(index));
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  _steps.length.toString(),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
            if (_steps.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No actions',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              )
            else
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _steps.length,
                onReorder: _move,
                itemBuilder: (context, index) {
                  final step = _steps[index];
                  final id = _text(step['id'], 'nested-$index');
                  final type = _text(step['type'], 'tap');
                  return M3ECard(
                    key: ValueKey<String>('nested-' + id),
                    variant: M3ECardVariant.outlined,
                    expanded: true,
                    padding: EdgeInsets.zero,
                    child: Material(color: Colors.transparent, child: ExpansionTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: scheme.primaryContainer,
                        child: Text(
                          (index + 1).toString(),
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Icon(widget.iconFor(type), size: 17, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.labelFor(type),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 5),
                              child: Icon(Icons.drag_indicator_rounded),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Remove',
                            onPressed: () => _remove(index),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                      children: [
                        _ActionStepEditor(
                          key: ValueKey<String>(
                            'nested-editor-' + id + '-' + jsonEncode(step),
                          ),
                          taskId: widget.taskId,
                          catalog: widget.catalog,
                          recognitionAssets: widget.recognitionAssets,
                          recognitionGroups: widget.recognitionGroups,
                          availableSteps: _steps,
                          initial: _copyMap(step),
                          initialType: type,
                          onSaved: (updated) {
                            setState(() => _steps[index] = _copyMap(updated));
                            _emit();
                          },
                        ),
                      ],
                    )),
                  );
                },
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final type = await _chooseType();
                if (type != null && mounted) _add(type);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add action'),
            ),
          ],
        ),
      ),
    );
  }
}


class _NestedBranchEditor extends StatefulWidget {
  const _NestedBranchEditor({
    super.key,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.defaultValues,
    required this.labelFor,
    required this.iconFor,
    required this.onChanged,
  });

  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> initial;
  final Map<String, dynamic> Function(String type) defaultValues;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<_NestedBranchEditor> createState() => _NestedBranchEditorState();
}

class _NestedBranchEditorState extends State<_NestedBranchEditor> {
  late List<Map<String, dynamic>> _branches;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

  @override
  void initState() {
    super.initState();
    _branches = widget.initial.map(_copyMap).toList(growable: true);
  }

  @override
  void didUpdateWidget(covariant _NestedBranchEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initial, widget.initial)) {
      _branches = widget.initial.map(_copyMap).toList(growable: true);
    }
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(_branches.map(_copyMap).toList(growable: false));
  }

  void _addBranch() {
    final next = <String, dynamic>{
      'id': 'condition-' + DateTime.now().microsecondsSinceEpoch.toString(),
      'label': 'Condition ' + (_branches.length + 1).toString(),
      'condition': '',
      'type': 'text',
      'target': '',
      'actions': <dynamic>[],
    };
    setState(() => _branches.add(next));
    _emit();
  }

  void _removeBranch(int index) {
    if (index < 0 || index >= _branches.length) return;
    setState(() => _branches.removeAt(index));
    _emit();
  }

  Future<void> _pickTarget(int index) async {
    if (index < 0 || index >= _branches.length) return;
    final branch = _branches[index];
    final type = _text(branch['type'], 'text');
    final completer = Completer<String?>();
    await _selectionSubscription?.cancel();
    _selectionSubscription = MilaNative.selections.listen((event) {
      final name = _text(event['event']);
      if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
        completer.complete(
          _text(event['node_text']).trim().isNotEmpty
              ? _text(event['node_text'])
              : _text(event['node_label']),
        );
      } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
        completer.complete(_text(event['text']));
      } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
        completer.complete(_text(event['image_uri']));
      } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
        completer.complete(_text(event['color']));
      } else if (name == 'com.mila.agent.SCREEN_PICK_FAILED') {
        completer.completeError(StateError(_text(event['message'], 'Pick failed')));
      }
    });
    try {
      if (type == 'button') {
        await MilaNative.pickAccessibilityNode();
      } else if (type == 'text' || type == 'image' || type == 'color') {
        await MilaNative.pickScreenArea(
          purpose: type,
          title: type == 'text'
              ? 'Pick text'
              : type == 'image'
                  ? 'Pick image'
                  : 'Pick colour',
        );
      } else {
        return;
      }
      final target = await completer.future.timeout(const Duration(minutes: 2));
      if (target == null || target.trim().isEmpty || !mounted) return;
      setState(() {
        _branches[index]['target'] = target.trim();
        _branches[index]['condition'] = target.trim();
        if (type == 'image') _branches[index]['image_uri'] = target.trim();
        if (type == 'color') _branches[index]['color'] = target.trim();
      });
      _emit();
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not pick this condition: $error');
    } finally {
      await _selectionSubscription?.cancel();
      _selectionSubscription = null;
    }
  }

  void _updateBranch(int index, String key, dynamic value) {
    if (index < 0 || index >= _branches.length) return;
    setState(() {
      _branches[index][key] = value;
      if (key == 'target') _branches[index]['condition'] = value;
    });
    _emit();
  }

  Color? _branchColor(String value) {
    final hex = value.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)) return null;
    return Color(int.parse('FF' + hex, radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Conditions', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  _branches.length.toString(),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
            if (_branches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No conditions',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            for (var index = 0; index < _branches.length; index++)
              M3ECard(
                key: ValueKey<String>(_text(_branches[index]['id'], 'condition-$index')),
                variant: M3ECardVariant.outlined,
                expanded: true,
                padding: EdgeInsets.zero,
                child: Material(color: Colors.transparent, child: ExpansionTile(
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: scheme.tertiaryContainer,
                    child: Text(
                      (index + 1).toString(),
                      style: TextStyle(
                        color: scheme.onTertiaryContainer,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  title: Text(
                    _text(_branches[index]['label'], 'Condition ' + (index + 1).toString()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _text(_branches[index]['type']) == 'image'
                        ? (_text(_branches[index]['image_uri']).isEmpty
                            ? 'Pick an image'
                            : 'Image selected')
                        : _text(_branches[index]['type']) == 'color'
                            ? (_branchColor(_text(_branches[index]['color'])) == null
                                ? 'Pick a colour'
                                : 'Colour selected')
                            : _text(_branches[index]['target'], 'Choose what to check'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove condition',
                    onPressed: () => _removeBranch(index),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: const <String>[
                                      'text', 'button', 'image', 'color', 'app',
                                    ].contains(_text(_branches[index]['type']))
                                ? _text(_branches[index]['type'])
                                : 'text',
                            decoration: const InputDecoration(labelText: 'When'),
                            items: const [
                              DropdownMenuItem(value: 'text', child: Text('Text appears')),
                              DropdownMenuItem(value: 'button', child: Text('Button appears')),
                              DropdownMenuItem(value: 'image', child: Text('Image appears')),
                              DropdownMenuItem(value: 'color', child: Text('Colour appears')),
                              DropdownMenuItem(value: 'app', child: Text('App is open')),
                            ],
                            onChanged: (value) {
                              if (value != null) _updateBranch(index, 'type', value);
                            },
                          ),
                          const SizedBox(height: 8),
                          if (_text(_branches[index]['type']) == 'image')
                            M3EListItem(
                              leading: _text(_branches[index]['image_uri']).startsWith('file:')
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(
                                        File.fromUri(Uri.parse(_text(_branches[index]['image_uri']))),
                                        width: 42,
                                        height: 42,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
                                      ),
                                    )
                                  : const Icon(Icons.image_outlined),
                              headline: _text(_branches[index]['image_uri']).isEmpty
                                  ? 'No image selected'
                                  : 'Image selected',
                            )
                          else if (_text(_branches[index]['type']) == 'color')
                            M3EListItem(
                              leading: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: _branchColor(_text(_branches[index]['color'])) ??
                                      scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: scheme.outlineVariant),
                                ),
                              ),
                              headline: _branchColor(_text(_branches[index]['color'])) == null
                                  ? 'No colour selected'
                                  : 'Colour selected',
                            )
                          else
                            TextFormField(
                              key: ValueKey<String>(
                                'branch-target-$index-' + _text(_branches[index]['target']),
                              ),
                              initialValue: _text(_branches[index]['target']),
                              onChanged: (value) => _updateBranch(index, 'target', value),
                              decoration: InputDecoration(
                                labelText: _text(_branches[index]['type']) == 'app'
                                    ? 'App package or name'
                                    : 'What to look for',
                              ),
                            ),
                          if (_text(_branches[index]['type']) != 'app') ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: () => _pickTarget(index),
                                icon: const Icon(Icons.center_focus_strong_rounded),
                                label: const Text('Pick'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          _NestedActionSequenceEditor(
                            key: ValueKey<String>(
                              'branch-actions-' + _text(_branches[index]['id'], index.toString()),
                            ),
                            title: 'Then',
                            taskId: widget.taskId,
                            catalog: widget.catalog,
                            recognitionAssets: widget.recognitionAssets,
                            recognitionGroups: widget.recognitionGroups,
                            initial: _mapList(_branches[index]['actions']),
                            defaultValues: widget.defaultValues,
                            labelFor: widget.labelFor,
                            iconFor: widget.iconFor,
                            onChanged: (actions) {
                              setState(() => _branches[index]['actions'] = actions);
                              _emit();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                )),
              ),
            OutlinedButton.icon(
              onPressed: _addBranch,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add condition'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TriggerEditorDialog extends StatefulWidget {
  const _TriggerEditorDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_TriggerEditorDialog> createState() => _TriggerEditorDialogState();
}

class _TriggerEditorDialogState extends State<_TriggerEditorDialog> {
  late String _mode;
  late TextEditingController _hour;
  late TextEditingController _minute;
  late TextEditingController _days;
  late TextEditingController _interval;
  late TextEditingController _package;
  late TextEditingController _title;
  late TextEditingController _body;
  late TextEditingController _date;
  bool _queueUnlock = true;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final item = widget.initial ?? <String, dynamic>{};
    _mode = _text(item['mode'], 'daily');
    _hour = TextEditingController(text: _text(item['hour'], '9'));
    _minute = TextEditingController(text: _text(item['minute'], '0'));
    _days = TextEditingController(text: _mapList(item['days']).map((e) => _text(e)).join(','));
    _interval = TextEditingController(text: (_int(item['interval_ms'], 3600000) ~/ 60000).toString());
    _package = TextEditingController(text: _text(item['package']));
    _title = TextEditingController(text: _text(item['title_contains']));
    _body = TextEditingController(text: _text(item['body_contains']));
    _date = TextEditingController(text: _text(item['at']));
    _queueUnlock = _bool(item['run_after_unlock'], true);
    _enabled = _bool(item['enabled'], true);
  }

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    _days.dispose();
    _interval.dispose();
    _package.dispose();
    _title.dispose();
    _body.dispose();
    _date.dispose();
    super.dispose();
  }

  void _save() {
    final value = <String, dynamic>{
      'mode': _mode,
      'enabled': _enabled,
      'run_after_unlock': _queueUnlock,
    };
    if (_mode == 'daily' || _mode == 'weekly') {
      value['hour'] = _int(_hour.text, 9).clamp(0, 23);
      value['minute'] = _int(_minute.text, 0).clamp(0, 59);
      if (_mode == 'weekly') {
        value['days'] = _days.text.split(',').map((e) => int.tryParse(e.trim())).whereType<int>().where((e) => e >= 1 && e <= 7).toSet().toList();
      }
    } else if (_mode == 'interval') {
      value['interval_ms'] = _int(_interval.text, 60).clamp(1, 10080) * 60000;
      value['start_at'] = widget.initial?['start_at'] ?? DateTime.now().millisecondsSinceEpoch;
    } else if (_mode == 'app') {
      value['package'] = _package.text.trim();
    } else if (_mode == 'notification') {
      value['package'] = _package.text.trim();
      value['title_contains'] = _title.text.trim();
      value['body_contains'] = _body.text.trim();
    } else if (_mode == 'once') {
      final parsed = DateTime.tryParse(_date.text.trim());
      if (parsed == null) {
        _showMessage(context, 'Enter a valid one-time date in ISO format');
        return;
      }
      value['at'] = parsed.millisecondsSinceEpoch;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add trigger' : 'Edit trigger'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: _mode,
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily at a time')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly at a time')),
                  DropdownMenuItem(value: 'once', child: Text('One-time date and time')),
                  DropdownMenuItem(value: 'interval', child: Text('Repeat every N minutes')),
                  DropdownMenuItem(value: 'app', child: Text('When an app opens')),
                  DropdownMenuItem(value: 'notification', child: Text('When a notification arrives')),
                ],
                onChanged: (value) => setState(() => _mode = value ?? _mode),
                decoration: const InputDecoration(labelText: 'Trigger type'),
              ),
              const SizedBox(height: 10),
              if (_mode == 'daily' || _mode == 'weekly') ...[
                _simpleField('Hour · 0–23', _hour, number: true),
                _simpleField('Minute · 0–59', _minute, number: true),
                if (_mode == 'weekly') _simpleField('Days · 1=Sun to 7=Sat · comma separated', _days),
              ],
              if (_mode == 'interval') _simpleField('Interval · minutes', _interval, number: true),
              if (_mode == 'app') _simpleField('App package', _package),
              if (_mode == 'notification') ...[
                _simpleField('Source package · optional', _package),
                _simpleField('Notification title contains', _title),
                _simpleField('Notification text contains', _body),
              ],
              if (_mode == 'once') _simpleField('Date and time · ISO format', _date),
              M3EListItem(
                headline: 'Queue until the phone is unlocked',
                supportingText: 'Hold this trigger until the device is unlocked.',
                trailing: M3ESwitch(
                  value: _queueUnlock,
                  semanticLabel: 'Queue until the phone is unlocked',
                  onChanged: (value) => setState(() => _queueUnlock = value),
                ),
              ),
              M3EListItem(
                headline: 'Trigger enabled',
                trailing: M3ESwitch(
                  value: _enabled,
                  semanticLabel: 'Trigger enabled',
                  onChanged: (value) => setState(() => _enabled = value),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save trigger')),
      ],
    );
  }

  Widget _simpleField(String label, TextEditingController controller, {bool number = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: TextField(
        controller: controller,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }
}

class _FlutterToolScreen extends StatefulWidget {
  const _FlutterToolScreen({
    required this.route,
    this.initialSharedContent,
    this.initialCmmbkUri,
  });

  final String route;
  final String? initialSharedContent;
  final String? initialCmmbkUri;

  @override
  State<_FlutterToolScreen> createState() => _FlutterToolScreenState();
}

class _FlutterToolScreenState extends State<_FlutterToolScreen> {
  bool _loading = true;
  Map<String, dynamic> _data = <String, dynamic>{};
  final TextEditingController _backup = TextEditingController();
  final TextEditingController _sharedTask = TextEditingController();
  final TextEditingController _sharePassword = TextEditingController();
  final TextEditingController _remoteEndpoint = TextEditingController();
  final TextEditingController _remoteToken = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialSharedContent != null) {
      _sharedTask.text = widget.initialSharedContent!;
    }
    _load();
    if (widget.initialCmmbkUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _importIncomingCmmbk(widget.initialCmmbkUri!));
    }
  }

  @override
  void dispose() {
    _backup.dispose();
    _sharedTask.dispose();
    _sharePassword.dispose();
    _remoteEndpoint.dispose();
    _remoteToken.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final data = await MilaNative.dashboard();
      if (mounted) setState(() {
        _data = data;
        _remoteEndpoint.text = _text(data['remoteRecognitionEndpoint']);
      });
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not load Mila data');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _variables => _mapList(_data['variables']);
  List<Map<String, dynamic>> get _textGroups => _mapList(_data['textGroups']);
  List<Map<String, dynamic>> get _assets => _mapList(_data['recognitionAssets']);
  List<Map<String, dynamic>> get _tasks => _mapList(_data['tasks']);
  List<String> get _folders => (_data['folders'] is List ? _data['folders'] as List : <dynamic>[])
      .map((e) => _text(e)).toList();

  String get _title {
    switch (widget.route) {
      case 'variables': return 'Variables';
      case 'textGroups': return 'Text groups';
      case 'recognitionLibrary': return 'Recognition library';
      case 'foldersAndSchedules': return 'Folders and schedules';
      case 'dailyTasks': return 'Daily checklist';
      case 'backup': return 'Backup and import';
      case 'settings': return 'Settings';
      case 'permissions': return 'Android permissions';
      default: return 'Mila tools';
    }
  }

  Future<void> _editVariable([Map<String, dynamic>? variable]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _VariableDialog(initial: variable),
    );
    if (result == null) return;
    await MilaNative.saveVariable(result);
    await _load();
  }

  Future<void> _editTextGroup([Map<String, dynamic>? group]) async {
    final name = TextEditingController(text: _text(group?['name'], 'My text group'));
    final items = TextEditingController(
      text: group?['items'] is List
          ? (group!['items'] as List).map((value) => _text(value)).join('\n')
          : '',
    );

    Future<void> importItems() async {
      try {
        final picked = await MilaNative.pickTextListFile();
        if (picked == null || !mounted) return;
        final incoming = TextListCodec.decode(
          fileName: _text(picked['fileName'], 'items.txt'),
          content: _text(picked['content']),
        );
        final existing = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        final combined = <String>[...existing, ...incoming];
        items.text = combined.join('\n');
        _showMessage(context, 'Imported ${incoming.length} items · ${combined.length} total');
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not import text list: ${error.toString()}');
        }
      }
    }

    Future<void> exportItems(String format) async {
      try {
        final values = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        final contents = TextListCodec.encode(values, format: format);
        final safeName = name.text.trim().isEmpty
            ? 'mila-text-list'
            : name.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-');
        await MilaNative.exportTextListFile('$safeName.$format', contents);
        if (mounted) _showMessage(context, 'Text list exported as .$format');
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not export text list: ${error.toString()}');
        }
      }
    }

    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(group == null ? 'Create text group' : 'Edit text group'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Group name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: items,
                  minLines: 5,
                  maxLines: 10,
                  onChanged: (_) {},
                  decoration: const InputDecoration(
                    labelText: 'One reusable text item per line',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: items,
                  builder: (context, value, _) => Text(
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} text entries',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    OutlinedButton.icon(
                      onPressed: importItems,
                      icon: const Icon(Icons.file_open_rounded, size: 17),
                      label: const Text('Import file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => exportItems('txt'),
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('TXT'),
                    ),
                    OutlinedButton(
                      onPressed: () => exportItems('csv'),
                      child: const Text('CSV'),
                    ),
                    OutlinedButton(
                      onPressed: () => exportItems('json'),
                      child: const Text('JSON'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (save == true && name.text.trim().isNotEmpty) {
      try {
        final values = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        if (values.isEmpty) {
          _showMessage(context, 'Add at least one text line');
        } else {
          await MilaNative.saveTextGroup(name.text.trim(), values);
          await _load();
        }
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not save text group: ${error.toString()}');
        }
      }
    }
    name.dispose();
    items.dispose();
  }

  Future<void> _editAsset([Map<String, dynamic>? asset]) async {
    final groups = (_data['assetGroups'] is List ? _data['assetGroups'] as List : <dynamic>['Default'])
        .map((e) => _text(e)).toList();
    final name = TextEditingController(text: _text(asset?['name']));
    final value = TextEditingController(text: _text(asset?['value']));
    String kind = _text(asset?['kind'], 'button');
    String group = _text(asset?['asset_group'], 'Default');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(asset == null ? 'Add recognition resource' : 'Edit recognition resource'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Resource name')),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: kind,
                    items: const [
                      DropdownMenuItem(value: 'button', child: Text('Button / accessibility selector')),
                      DropdownMenuItem(value: 'text', child: Text('Text')),
                      DropdownMenuItem(value: 'color', child: Text('Color')),
                      DropdownMenuItem(value: 'image', child: Text('Image template URI')),
                    ],
                    onChanged: (v) => setDialogState(() => kind = v ?? kind),
                    decoration: const InputDecoration(labelText: 'Resource type'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: value,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(labelText: 'Value / URI / selector', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: groups.contains(group) ? group : groups.first,
                    items: groups.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                    onChanged: (v) => setDialogState(() => group = v ?? group),
                    decoration: const InputDecoration(labelText: 'Group'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved == true && name.text.trim().isNotEmpty && value.text.trim().isNotEmpty) {
      await MilaNative.saveRecognitionAsset(name.text.trim(), kind, value.text.trim(), group);
      await _load();
    }
    name.dispose();
    value.dispose();
  }

  Future<void> _newAssetGroup() async {
    final name = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create recognition group'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Group name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveAssetGroup(name.text.trim());
      await _load();
    }
    name.dispose();
  }

  Future<void> _editFolder() async {
    final name = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create folder'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Folder name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveFolder(name.text.trim());
      await _load();
    }
    name.dispose();
  }

  Future<void> _backupExport() async {
    try {
      final content = await MilaNative.exportBackup();
      await Clipboard.setData(ClipboardData(text: content));
      if (mounted) {
        _backup.text = content;
        _showMessage(context, 'Backup JSON copied to clipboard');
      }
    } catch (_) {
      _showMessage(context, 'Could not export backup');
    }
  }

  Future<void> _backupImport() async {
    try {
      final decoded = jsonDecode(_backup.text);
      if (decoded is! Map<String, dynamic>) throw const FormatException('Backup root must be an object');
      final confirm = await _confirm(context, 'Replace current Mila data?', 'The backup restores tasks, variables, history, templates and settings');
      if (!confirm) return;
      await MilaNative.importBackup(decoded);
      await _load();
      _showMessage(context, 'Backup imported');
    } catch (error) {
      _showMessage(context, 'Import failed: ' + error.toString());
    }
  }

  Future<void> _importSharedTask() async {
    if (_sharedTask.text.trim().isEmpty) {
      _showMessage(context, 'Paste an encrypted Mila task first');
      return;
    }
    try {
      final preview = await MilaNative.previewSharedTask(_sharedTask.text.trim(), _sharePassword.text);
      final task = Map<String, dynamic>.from(preview['task'] as Map);
      final assets = _mapList(preview['recognitionAssets']);
      final groups = preview['assetGroups'] is List
          ? (preview['assetGroups'] as List).map((e) => _text(e)).toList()
          : <String>[];
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Review shared automation'),
          content: Text(
            'Task: ' + _text(task['name']) + '\nActions: ' + _mapList(task['steps']).length.toString()
            + '\nExternal actions requiring approval: ' + _text(preview['disabledExternalActions'], '0')
            + '\nRecognition resources: ' + assets.length.toString()
            + '\n\nThe imported task will be disabled until you review it.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Import safely')),
          ],
        ),
      );
      if (accepted != true) return;
      await MilaNative.importSharedTask(task, assets, groups);
      _sharedTask.clear();
      _sharePassword.clear();
      await _load();
      _showMessage(context, 'Shared automation imported disabled for review');
    } catch (error) {
      _showMessage(context, 'Shared task import failed: ' + error.toString());
    }
  }

  Future<void> _reviewCmmbkReport(Map<String, dynamic> report) async {
    final source = Map<String, dynamic>.from(report['sourceCounts'] as Map? ?? <String, dynamic>{});
    final converted = Map<String, dynamic>.from(report['conversionCounts'] as Map? ?? <String, dynamic>{});
    final warnings = report['warnings'] is List ? (report['warnings'] as List).map((e) => _text(e)).toList() : <String>[];
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Review reference archive'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tasks found: ' + _text(report['taskCount'], '0')),
                Text('Source actions: ' + _text(source['actions'], '0')),
                Text('Converted actions: ' + _text(converted['converted_actions'], '0')),
                Text('Preserved unsupported actions: ' + _text(converted['preserved_unsupported_actions'], '0')),
                Text('Embedded image assets: ' + _text(converted['embedded_image_assets'], '0')),
                const SizedBox(height: 8),
                const Text('Imported tasks stay disabled until reviewed.'),
                if (warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('Warnings', style: TextStyle(fontWeight: FontWeight.w800)),
                  ...warnings.take(20).map((warning) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• ' + warning, style: const TextStyle(fontSize: 11)),
                  )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Import for review')),
        ],
      ),
    );
    if (accepted != true) return;
    final imported = await MilaNative.importCmmbkReport(_text(report['token']));
    await _load();
    _showMessage(context, _text(imported['added'], '0') + ' reference tasks added for review');

  }

  Future<void> _importIncomingCmmbk(String uri) async {
    try {
      final report = await MilaNative.previewCmmbkUri(uri);
      if (!mounted || report.isEmpty) return;
      await _reviewCmmbkReport(report);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not open reference archive: ' + error.toString());
    }
  }

  Future<void> _importCmmbk() async {
    try {
      final report = await MilaNative.pickCmmbkArchive();
      if (report == null || !mounted) return;
      await _reviewCmmbkReport(report);
    } catch (error) {
      if (mounted) _showMessage(context, 'Reference archive import failed: ' + error.toString());
    }
  }

  Future<void> _setAppSetting(String key, dynamic value) async {
    try {
      final next = await MilaNative.setApplicationSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save setting: ' + error.toString());
    }
  }

  Future<void> _setAppearance(String key, dynamic value) async {
    try {
      final next = await MilaNative.setAppearanceSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save appearance setting: ' + error.toString());
    }
  }

  Future<void> _saveRemoteRecognitionSettings() async {
    try {
      final endpoint = _remoteEndpoint.text.trim();
      final next = await MilaNative.saveOnlineRecognitionSettings(endpoint, _remoteToken.text);
      if (!mounted) return;
      setState(() => _data = next);
      _remoteToken.clear();
      _showMessage(context, 'Online recognition settings saved securely');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save online recognition settings: ' + error.toString());
    }
  }

  Future<void> _clearRemoteRecognitionSettings() async {
    final accepted = await _confirm(
      context,
      'Clear online recognition settings?',
      'The saved HTTPS endpoint and encrypted bearer token will be removed.',
    );
    if (!accepted) return;
    try {
      final next = await MilaNative.clearOnlineRecognitionSettings();
      if (!mounted) return;
      setState(() => _data = next);
      _remoteEndpoint.clear();
      _remoteToken.clear();
      _showMessage(context, 'Online recognition settings cleared');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not clear online recognition settings: ' + error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: M3EAppBar.top(titleText: _title, leading: Tooltip(message: 'Back', child: M3EIconButton(icon: const Icon(Icons.arrow_back_rounded), tooltip: 'Back', variant: M3EIconButtonVariant.standard, onPressed: () => Navigator.of(context).maybePop()))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  Widget _body() {
    switch (widget.route) {
      case 'variables': return _variablesBody();
      case 'textGroups': return _textGroupsBody();
      case 'recognitionLibrary': return _recognitionBody();
      case 'foldersAndSchedules': return _foldersBody();
      case 'dailyTasks': return _dailyBody();
      case 'backup': return _backupBody();
      case 'settings': return _settingsBody();
      case 'permissions': return _permissionsBody();
      default: return const Center(child: Text('Tool screen not found'));
    }
  }

  Widget _variablesBody() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Reusable values for your automation steps.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        M3EButton.filled(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          child: const Text('New variable'),
        ),
        const SizedBox(height: 12),
        if (_variables.isEmpty)
          const _EmptyCard(
            icon: Icons.tune_rounded,
            title: 'No variables',
            detail: 'Create a variable to reuse values between actions',
          )
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < _variables.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final item = _variables[index];
                    return M3EListItem(
                      headline: _text(item['name']),
                      supportingText: _text(item['type'], 'string') + ' · ' + _text(item['value']),
                      leading: Icon(Icons.data_object_rounded, color: scheme.primary),
                      onTap: () => _editVariable(item),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Variable actions',
                        onSelected: (value) async {
                          if (value == 'edit') await _editVariable(item);
                          if (value == 'reset') {
                            await MilaNative.resetVariable(_text(item['name']));
                            await _load();
                          }
                          if (value == 'delete') {
                            final ok = await _confirm(context, 'Delete variable?', _text(item['name']));
                            if (ok) {
                              await MilaNative.deleteVariable(_text(item['name']));
                              await _load();
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'reset', child: Text('Reset to default')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _textGroupsBody() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Store separate message lines and paste them sequentially, randomly or by jump pattern.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        M3EButton.filled(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          child: const Text('Create text group'),
        ),
        const SizedBox(height: 12),
        if (_textGroups.isEmpty)
          const _EmptyCard(
            icon: Icons.text_fields_rounded,
            title: 'No text groups',
            detail: 'Saved message groups will appear here',
          )
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < _textGroups.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final group = _textGroups[index];
                    final count = _mapList(group['items']).length;
                    return M3EListItem(
                      headline: _text(group['name']),
                      supportingText: '$count separate messages',
                      leading: Icon(Icons.library_books_outlined, color: scheme.primary),
                      onTap: () => _editTextGroup(group),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Text group actions',
                        onSelected: (value) async {
                          if (value == 'edit') await _editTextGroup(group);
                          if (value == 'delete') {
                            final ok = await _confirm(context, 'Delete text group?', _text(group['name']));
                            if (ok) {
                              await MilaNative.deleteTextGroup(_text(group['id']));
                              await _load();
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _recognitionBody() {
    final groups = (_data['assetGroups'] is List ? _data['assetGroups'] as List : <dynamic>['Default']).map((e) => _text(e)).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Reusable button selectors, text, color and image recognition resources.'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: FilledButton.icon(onPressed: _newAssetGroup, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('New group'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(onPressed: () => _editAsset(), icon: const Icon(Icons.add_rounded), label: const Text('New resource'))),
          ],
        ),
        const SizedBox(height: 12),
        ...groups.map((group) {
          final items = _assets.where((item) => _text(item['asset_group'], 'Default').toLowerCase() == group.toLowerCase()).toList();
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: M3ECard(
              variant: M3ECardVariant.filled,
              expanded: true,
              padding: EdgeInsets.zero,
              child: Material(color: Colors.transparent, child: ExpansionTile(
                leading: Icon(Icons.folder_copy_outlined, color: Theme.of(context).colorScheme.primary),
                title: Text(group, style: Theme.of(context).textTheme.titleMedium),
                subtitle: Text(items.length.toString() + ' resources'),
                children: [
                  for (var index = 0; index < items.length; index++) ...[
                    if (index > 0) const M3EDivider(),
                    Builder(builder: (context) {
                      final asset = items[index];
                      return M3EListItem(
                        headline: _text(asset['name']),
                        supportingText: _text(asset['kind']) + ' · ' + _text(asset['value']),
                        leading: Icon(
                          _text(asset['kind']) == 'image'
                              ? Icons.image_outlined
                              : _text(asset['kind']) == 'color'
                                  ? Icons.palette_outlined
                                  : Icons.touch_app_outlined,
                        ),
                        onTap: () => _editAsset(asset),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Resource actions',
                          onSelected: (value) async {
                            if (value == 'edit') await _editAsset(asset);
                            if (value == 'delete') {
                              await MilaNative.deleteRecognitionAsset(_text(asset['id']));
                              await _load();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      );
                    }),
                  ],
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No resources in this group',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (group != 'Default')
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: M3EButton.text(
                          onPressed: () async {
                            final newName = TextEditingController(text: group);
                            final changed = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title: const Text('Rename recognition group'),
                                content: TextField(
                                  controller: newName,
                                  decoration: const InputDecoration(labelText: 'New name'),
                                ),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Rename')),
                                ],
                              ),
                            );
                            if (changed == true && newName.text.trim().isNotEmpty) {
                              await MilaNative.renameAssetGroup(group, newName.text.trim());
                              await _load();
                            }
                            newName.dispose();
                          },
                          child: const Text('Rename group'),
                        ),
                      ),
                    ),
                ],
              )),
            ),
          );
        }),
        if (_assets.isEmpty) const _EmptyCard(icon: Icons.center_focus_strong_rounded, title: 'No recognition resources', detail: 'Create resources to reuse selectors and matching values'),
      ],
    );
  }

  Widget _foldersBody() {
    final tasks = _tasks;
    final scheduled = tasks.where((task) => _mapList(task['triggers']).isNotEmpty).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(onPressed: _editFolder, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('Create folder')),
        const SizedBox(height: 10),
        const Text('Folders'),
        ..._folders.map((folder) => M3ECard(
          variant: M3ECardVariant.filled,
          expanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: M3EListItem(
            leading: const Icon(Icons.folder_outlined),
            headline: folder,
            supportingText: tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations',
            trailing: PopupMenuButton<String>(
              tooltip: 'Folder actions',
              onSelected: (value) async {
                if (value == 'run') {
                  final result = await MilaNative.runFolder(folder);
                  _showMessage(context, _text(result['started'], '0') + ' automations started or queued');
                }
                if (value == 'delete') {
                  final ok = await _confirm(context, 'Delete folder?', 'Automations are kept; only the folder label is removed');
                  if (ok) {
                    await MilaNative.deleteFolder(folder);
                    await _load();
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'run', child: Text('Run enabled tasks in folder')),
                PopupMenuItem(value: 'delete', child: Text('Delete folder')),
              ],
            ),
          ),
        )),
        const SizedBox(height: 14),
        const Text('Scheduled automations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (scheduled.isEmpty) const _EmptyCard(icon: Icons.schedule_rounded, title: 'No schedules', detail: 'Add a trigger inside an automation to schedule it')
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < scheduled.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final task = scheduled[index];
                    return M3EListItem(
                      headline: _text(task['name']),
                      supportingText: _mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join(' · '),
                      leading: const Icon(Icons.schedule_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task))),
                      ).then((_) => _load()),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  String _triggerLabel(Map<String, dynamic> trigger) {
    final mode = _text(trigger['mode'], 'trigger');
    if (mode == 'daily' || mode == 'weekly') return mode + ' · ' + _text(trigger['hour'], '9').padLeft(2, '0') + ':' + _text(trigger['minute'], '0').padLeft(2, '0');
    if (mode == 'interval') return 'Every ' + (_int(trigger['interval_ms']) ~/ 60000).toString() + ' minutes';
    if (mode == 'app') return 'App · ' + _text(trigger['package']);
    if (mode == 'notification') return 'Notification · ' + _text(trigger['title_contains']);
    return mode;
  }

  Widget _dailyBody() {
    final daily = _tasks.where((task) => _bool(task['daily_required'])).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(daily.length.toString() + ' automations marked as daily'),
        const SizedBox(height: 10),
        if (daily.isEmpty) const _EmptyCard(icon: Icons.checklist_rounded, title: 'Nothing on the checklist', detail: 'Edit an automation and enable its daily requirement')
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < daily.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final task = daily[index];
                    final enabled = _bool(task['enabled'], true);
                    return M3EListItem(
                      headline: _text(task['name']),
                      supportingText: enabled ? 'Enabled' : 'Disabled',
                      leading: const Icon(Icons.checklist_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task))),
                      ).then((_) => _load()),
                      trailing: M3EButton.tonal(
                        onPressed: enabled ? () async {
                          final result = await MilaNative.run(_text(task['id']));
                          _showMessage(context, _text(result['message'], 'Run requested'));
                        } : null,
                        child: const Text('Run'),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        const Text('Password-protected task sharing', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(
          controller: _sharedTask,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Encrypted Mila task text',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _sharePassword,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Share password',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _importSharedTask,
          child: const Text('Decrypt, review and import task'),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _importCmmbk,
          icon: const Icon(Icons.archive_outlined),
          label: const Text('Choose CMmBK archive and review import'),
        ),
        const SizedBox(height: 18),
        const Text('Full Mila data backup', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            try {
              final value = await MilaNative.exportBackup();
              _backup.text = value;
              await Clipboard.setData(ClipboardData(text: value));
              _showMessage(context, 'Backup copied to clipboard');
              setState(() {});
            } catch (_) {
              _showMessage(context, 'Could not export backup');
            }
          },
          icon: const Icon(Icons.copy_all_rounded),
          label: const Text('Export and copy backup JSON'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _backup,
          minLines: 8,
          maxLines: 18,
          decoration: const InputDecoration(
            labelText: 'Backup JSON · paste an existing Mila backup here',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _backupImport,
          child: const Text('Import backup and replace current data'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            final data = await Clipboard.getData('text/plain');
            if (data?.text != null) setState(() => _backup.text = data!.text!);
          },
          child: const Text('Paste from clipboard'),
        ),
      ],
    );
  }

  Widget _settingsBody() {
    final settings = Map<String, dynamic>.from(_data['applicationSettings'] is Map ? _data['applicationSettings'] as Map : <String, dynamic>{});
    final appearance = Map<String, dynamic>.from(_data['appearanceSettings'] is Map ? _data['appearanceSettings'] as Map : <String, dynamic>{});
    final boolSettings = <String, String>{
      'show_panel_text': 'Show labels beside floating controls',
      'show_duration': 'Show action durations in the sequence editor',
      'show_repeat': 'Show repeat counts in the sequence editor',
      'show_preview': 'Show preview-only labels in the sequence editor',
      'show_performance': 'Show live performance timer and action count',
      'failure_screenshot_default': 'Save failure screenshots when capture is active',
      'record_actions_enabled': 'Enable accessibility-event action recording',
      'raw_touch_recording_enabled': 'Capture raw touch paths while recording',
      'action_delay_enabled': 'Apply post-action delays',
      'batch_duration_edit_enabled': 'Enable batch duration editing',
    };
    final numberSettings = <String, String>{
      'default_action_delay_ms': 'Default action delay · ms',
      'default_swipe_duration_ms': 'Default gesture duration · ms',
      'default_random_offset_px': 'Default random tap offset · pixels',
      'default_task_max_runtime_seconds': 'Default task runtime limit · seconds',
      'default_task_max_action_executions': 'Default action attempt limit',
      'default_repeat_click_count': 'Default repeat-click count',
      'default_random_wait_min_ms': 'Default random wait minimum · ms',
      'default_random_wait_max_ms': 'Default random wait maximum · ms',
      'gesture_trail_opacity': 'Gesture trail opacity · percent',
      'point_size_dp': 'Gesture point size · dp',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Automation defaults', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ...numberSettings.entries.map((entry) => _SettingNumberTile(
          label: entry.value,
          value: _int(settings[entry.key], entry.key == 'default_action_delay_ms' ? 250 : 0),
          onSave: (value) => _setAppSetting(entry.key, value),
        )),
        const SizedBox(height: 8),
        ...boolSettings.entries.map((entry) => M3EListItem(
          headline: entry.value,
          trailing: M3ESwitch(
            value: _bool(settings[entry.key]),
            semanticLabel: entry.value,
            onChanged: (value) => _setAppSetting(entry.key, value),
          ),
        )),
        M3EListItem(
          headline: 'Reset persistent variables before the first automation run each day',
          supportingText: 'Clear persistent values once per day before the first task.',
          trailing: M3ESwitch(
            value: _bool(_data['dailyPersistentResetEnabled']),
            semanticLabel: 'Reset persistent variables daily',
            onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
          ),
        ),
        M3EListItem(
          headline: 'Show gesture trails',
          trailing: M3ESwitch(
            value: _bool(_data['gestureTrailsEnabled']),
            semanticLabel: 'Show gesture trails',
            onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
          ),
        ),
        DropdownButtonFormField<String>(
          value: _text(settings['recognition_precision'], _text(_data['recognitionPrecision'], 'balanced')),
          items: const [
            DropdownMenuItem(value: 'fast', child: Text('Fast recognition')),
            DropdownMenuItem(value: 'balanced', child: Text('Balanced recognition')),
            DropdownMenuItem(value: 'accurate', child: Text('Accurate recognition')),
          ],
          onChanged: (value) => _setAppSetting('recognition_precision', value ?? 'balanced'),
          decoration: const InputDecoration(labelText: 'Visual recognition quality'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(settings['task_sort_mode'], _text(_data['taskSortMode'], 'order')),
          items: const [
            DropdownMenuItem(value: 'order', child: Text('Custom order')),
            DropdownMenuItem(value: 'name', child: Text('Name A–Z')),
            DropdownMenuItem(value: 'priority', child: Text('Priority')),
            DropdownMenuItem(value: 'favorites', child: Text('Favorites first')),
          ],
          onChanged: (value) => _setAppSetting('task_sort_mode', value ?? 'order'),
          decoration: const InputDecoration(labelText: 'Automation sorting'),
        ),
        const SizedBox(height: 24),
        const Text('Appearance and floating panel', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _text(appearance['panel_size'], 'medium'),
          items: const [
            DropdownMenuItem(value: 'small', child: Text('Small floating panel')),
            DropdownMenuItem(value: 'medium', child: Text('Medium floating panel')),
            DropdownMenuItem(value: 'large', child: Text('Large floating panel')),
          ],
          onChanged: (value) => _setAppearance('panel_size', value ?? 'medium'),
          decoration: const InputDecoration(labelText: 'Floating panel size'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(appearance['panel_orientation'], 'horizontal'),
          items: const [
            DropdownMenuItem(value: 'horizontal', child: Text('Horizontal controls')),
            DropdownMenuItem(value: 'vertical', child: Text('Vertical controls')),
          ],
          onChanged: (value) => _setAppearance('panel_orientation', value ?? 'horizontal'),
          decoration: const InputDecoration(labelText: 'Floating panel orientation'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(appearance['palette'], 'mila_violet'),
          items: _mapList(_data['paletteOptions']).map((palette) {
            final id = _text(palette['id']);
            return DropdownMenuItem(value: id, child: Text(_text(palette['label'], id)));
          }).toList(),
          onChanged: (value) => _setAppearance('palette', value ?? 'mila_violet'),
          decoration: const InputDecoration(labelText: 'Color palette'),
        ),
        const SizedBox(height: 10),
        M3EListItem(
          headline: 'Lock floating controls in place',
          supportingText: 'Prevent the floating panel from being dragged.',
          trailing: M3ESwitch(
            value: _bool(appearance['panel_drag_locked']),
            semanticLabel: 'Lock floating controls in place',
            onChanged: (value) => _setAppearance('panel_drag_locked', value),
          ),
        ),
        _SettingNumberTile(
          label: 'Floating panel horizontal offset · dp',
          value: _int(appearance['panel_x_dp'], 14),
          onSave: (value) => _setAppearance('panel_x_dp', value.clamp(0, 1200)),
        ),
        _SettingNumberTile(
          label: 'Floating panel vertical offset · dp',
          value: _int(appearance['panel_y_dp'], 180),
          onSave: (value) => _setAppearance('panel_y_dp', value.clamp(0, 3000)),
        ),
        OutlinedButton(
          onPressed: () async {
            await _setAppearance('panel_x_dp', 14);
            await _setAppearance('panel_y_dp', 180);
            await MilaNative.refreshFloating();
          },
          child: const Text('Reset floating panel position'),
        ),
        _SettingTextTile(
          label: 'Custom background color · hex',
          value: _text(appearance['custom_background'], '#F7F7FC'),
          onSave: (value) => _setAppearance('custom_background', value),
        ),
        _SettingTextTile(
          label: 'Custom accent color · hex',
          value: _text(appearance['custom_accent'], '#6860D2'),
          onSave: (value) => _setAppearance('custom_accent', value),
        ),
        const SizedBox(height: 24),
        const Text('Online recognition', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _remoteEndpoint,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'HTTPS recognition endpoint',
            hintText: 'https://your-service.example/recognize',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _remoteToken,
          obscureText: true,
          decoration: InputDecoration(
            labelText: _bool(_data['remoteRecognitionTokenConfigured'])
                ? 'Bearer token · saved · leave blank to keep'
                : 'Bearer token · optional',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _saveRemoteRecognitionSettings,
          child: const Text('Save online recognition settings'),
        ),
        OutlinedButton(
          onPressed: _clearRemoteRecognitionSettings,
          child: const Text('Clear remote recognition settings'),
        ),
        const SizedBox(height: 24),
        const Text('Automation keep-alive wallpaper', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await MilaNative.pickKeepAliveWallpaper();
              await _load();
            } catch (error) {
              _showMessage(context, 'Could not prepare wallpaper image: ' + error.toString());
            }
          },
          icon: const Icon(Icons.wallpaper_rounded),
          label: const Text('Choose image and preview wallpaper'),
        ),
        OutlinedButton(
          onPressed: () => MilaNative.openSystemSettings('wallpaper'),
          child: const Text('Open Android live wallpaper settings'),
        ),
        const SizedBox(height: 18),
        const Text('Data and maintenance', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () async {
            final ok = await _confirm(context, 'Clear run history?', 'Lifetime totals remain available');
            if (ok) {
              await MilaNative.clearHistory();
              await _load();
            }
          },
          child: const Text('Clear run history'),
        ),
        OutlinedButton(
          onPressed: () async {
            final ok = await _confirm(context, 'Reset action counters?', 'Named counter values are reset');
            if (ok) await MilaNative.resetCounters();
          },
          child: const Text('Reset action counters'),
        ),
      ],
    );
  }

  Widget _permissionsBody() {
    final access = _bool(_data['accessibilityEnabled']);
    final notifications = _bool(_data['notificationListenerEnabled']);
    final capture = _bool(_data['screenCaptureRunning']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _PermissionTile(
          title: 'Accessibility service',
          detail: access ? 'Enabled' : 'Required to interact with apps and replay actions',
          enabled: access,
          button: 'Open accessibility settings',
          onPressed: () => MilaNative.openSystemSettings('accessibility'),
        ),
        _PermissionTile(
          title: 'Notification access',
          detail: notifications ? 'Enabled' : 'Required for notification triggers',
          enabled: notifications,
          button: 'Open notification settings',
          onPressed: () => MilaNative.openSystemSettings('notifications'),
        ),
        _PermissionTile(
          title: 'Screen recognition',
          detail: capture ? 'Capture session active' : 'User approval is required for OCR, image and color actions',
          enabled: capture,
          button: capture ? 'Stop screen capture' : 'Request screen capture',
          onPressed: () async {
            if (capture) {
              await MilaNative.stopScreenCapture();
            } else {
              await MilaNative.startScreenCapture();
            }
            await _load();
          },
        ),
        _PermissionTile(
          title: 'Battery and background behavior',
          detail: 'Review Android power restrictions to help scheduled automations run reliably',
          enabled: false,
          button: 'Battery optimization settings',
          onPressed: () => MilaNative.openSystemSettings('battery'),
        ),
        _PermissionTile(
          title: 'Application details',
          detail: 'Android app information, notifications and other permissions',
          enabled: false,
          button: 'Open app settings',
          onPressed: () => MilaNative.openSystemSettings('application'),
        ),
        _PermissionTile(
          title: 'Xiaomi / Redmi auto-start',
          detail: 'On supported Xiaomi and Redmi devices, allow Mila to start automatically when scheduled tasks need to run.',
          enabled: false,
          button: 'Open auto-start settings',
          onPressed: () => MilaNative.openSystemSettings('autostart'),
        ),
        const SizedBox(height: 10),
        Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _VariableDialog extends StatefulWidget {
  const _VariableDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_VariableDialog> createState() => _VariableDialogState();
}

class _VariableDialogState extends State<_VariableDialog> {
  late final TextEditingController _name;
  late final TextEditingController _value;
  late final TextEditingController _default;
  late String _type;
  late bool _persistent;
  late bool _dailyReset;
  late bool _resetOnRun;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.initial ?? <String, dynamic>{};
    _name = TextEditingController(text: _text(item['name']));
    _value = TextEditingController(text: _text(item['value']));
    _default = TextEditingController(text: _text(item['default_value']));
    _type = _text(item['type'], 'string');
    _persistent = _bool(item['persistent'], true);
    _dailyReset = _bool(item['daily_reset']);
    _resetOnRun = _bool(item['reset_on_run']);
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _default.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'New variable' : 'Edit variable'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Variable name')),
              const SizedBox(height: 8),
              TextField(controller: _value, decoration: const InputDecoration(labelText: 'Current value')),
              const SizedBox(height: 8),
              TextField(controller: _default, decoration: const InputDecoration(labelText: 'Default value')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _type,
                items: const [
                  DropdownMenuItem(value: 'string', child: Text('String')),
                  DropdownMenuItem(value: 'number', child: Text('Number')),
                  DropdownMenuItem(value: 'boolean', child: Text('Boolean')),
                  DropdownMenuItem(value: 'json', child: Text('JSON')),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
                decoration: const InputDecoration(labelText: 'Value type'),
              ),
              M3EListItem(
                headline: 'Persistent variable',
                supportingText: 'Keep the current value between sessions.',
                trailing: M3ESwitch(
                  value: _persistent,
                  semanticLabel: 'Persistent variable',
                  onChanged: (value) => setState(() => _persistent = value),
                ),
              ),
              M3EListItem(
                headline: 'Reset to default each day',
                trailing: M3ESwitch(
                  value: _dailyReset,
                  semanticLabel: 'Reset to default each day',
                  onChanged: (value) => setState(() => _dailyReset = value),
                ),
              ),
              M3EListItem(
                headline: 'Reset before every automation run',
                trailing: M3ESwitch(
                  value: _resetOnRun,
                  semanticLabel: 'Reset before every automation run',
                  onChanged: (value) => setState(() => _resetOnRun = value),
                ),
              ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty) {
              setState(() => _error = 'Enter a variable name');
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'name': _name.text.trim(),
              'value': _value.text,
              'default_value': _default.text,
              'type': _type,
              'persistent': _persistent,
              'daily_reset': _dailyReset,
              'reset_on_run': _resetOnRun,
              'updated_at': DateTime.now().millisecondsSinceEpoch,
            });
          },
          child: const Text('Save variable'),
        ),
      ],
    );
  }
}

class _SettingNumberTile extends StatefulWidget {
  const _SettingNumberTile({required this.label, required this.value, required this.onSave});

  final String label;
  final int value;
  final ValueChanged<int> onSave;

  @override
  State<_SettingNumberTile> createState() => _SettingNumberTileState();
}

class _SettingNumberTileState extends State<_SettingNumberTile> {
  late final TextEditingController _controller = TextEditingController(text: widget.value.toString());

  @override
  void didUpdateWidget(covariant _SettingNumberTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.text = widget.value.toString();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 8),
          SizedBox(
            width: 94,
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
            ),
          ),
          IconButton(
            tooltip: 'Save',
            onPressed: () {
              final value = int.tryParse(_controller.text);
              if (value == null) {
                _showMessage(context, 'Enter a valid number');
              } else {
                widget.onSave(value);
              }
            },
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

class _SettingTextTile extends StatefulWidget {
  const _SettingTextTile({required this.label, required this.value, required this.onSave});

  final String label;
  final String value;
  final ValueChanged<String> onSave;

  @override
  State<_SettingTextTile> createState() => _SettingTextTileState();
}

class _SettingTextTileState extends State<_SettingTextTile> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant _SettingTextTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: TextField(controller: _controller, decoration: InputDecoration(labelText: widget.label))),
          IconButton(
            onPressed: () => widget.onSave(_controller.text.trim()),
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.detail,
    required this.enabled,
    required this.button,
    required this.onPressed,
  });

  final String title;
  final String detail;
  final bool enabled;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: M3ECard(
        variant: enabled ? M3ECardVariant.filled : M3ECardVariant.outlined,
        expanded: true,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            M3EButton.outlined(onPressed: onPressed, child: Text(button)),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onRun,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    required this.onShare,
    required this.onDuplicate,
    this.showControls = true,
    this.showMenu = true,
  });

  final Map<String, dynamic> task;
  final VoidCallback onRun;
  final bool showControls;
  final bool showMenu;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback onDuplicate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = _bool(task['enabled'], true);
    final steps = _mapList(task['steps']);
    return M3ECard(
      variant: enabled ? M3ECardVariant.filled : M3ECardVariant.outlined,
      expanded: true,
      padding: const EdgeInsets.fromLTRB(13, 12, 7, 12),
      onPressed: onEdit,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: enabled ? scheme.primaryContainer : scheme.surfaceContainerHighest,
              borderRadius: const BorderRadius.all(Radius.circular(17)),
            ),
            child: Icon(Icons.ads_click_rounded, color: enabled ? scheme.onPrimaryContainer : scheme.onSurfaceVariant, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_text(task['name'], 'Untitled automation'),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text('${steps.length} ${steps.length == 1 ? 'step' : 'steps'}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(width: 7),
                    Container(width: 3, height: 3, decoration: BoxDecoration(color: scheme.outline, shape: BoxShape.circle)),
                    const SizedBox(width: 7),
                    Text(enabled ? 'Enabled' : 'Off',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: enabled ? scheme.primary : scheme.onSurfaceVariant, fontWeight: FontWeight.w600,
                      )),
                    if (_bool(task['favorite'])) ...[
                      const SizedBox(width: 7),
                      Icon(Icons.favorite_rounded, size: 14, color: scheme.tertiary),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (showControls)
            M3EIconButton(
              tooltip: enabled ? 'Run' : 'Task disabled',
              onPressed: enabled ? onRun : null,
              icon: const Icon(Icons.play_arrow_rounded),
              variant: M3EIconButtonVariant.tonal,
            ),
          if (showMenu)
            PopupMenuButton<String>(
              tooltip: 'Task options',
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'toggle') onToggle(!enabled);
                if (value == 'duplicate') onDuplicate();
                if (value == 'share') onShare();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'toggle', child: Text(enabled ? 'Turn off' : 'Turn on')),
                const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                const PopupMenuItem(value: 'share', child: Text('Share')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
              icon: const Icon(Icons.more_vert_rounded),
            ),
          if (!showMenu && !showControls)
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }

}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.detail,
    this.buttonLabel,
    this.onPressed,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String? buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.outlined,
      expanded: true,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(icon, size: 34, color: scheme.primary),
          const SizedBox(height: 10),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (buttonLabel != null && onPressed != null) ...[
            const SizedBox(height: 14),
            M3EButton.filled(onPressed: onPressed, child: Text(buttonLabel!)),
          ],
        ],
      ),
    );
  }
}

class _ToolItem {
  const _ToolItem(this.icon, this.title, this.detail, this.onTap);
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
}

Future<bool> _confirm(BuildContext context, String title, String detail) async {
  return await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Continue')),
      ],
    ),
  ) == true;
}

void _showJsonDetail(BuildContext context, String title, Map<String, dynamic> value) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 500,
        height: 420,
        child: SingleChildScrollView(
          child: SelectableText(_pretty(value), style: const TextStyle(fontSize: 11)),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
      ],
    ),
  );
}

String _duration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  if (seconds >= 3600) return (seconds ~/ 3600).toString() + 'h ' + ((seconds % 3600) ~/ 60).toString() + 'm';
  if (seconds >= 60) return (seconds ~/ 60).toString() + 'm ' + (seconds % 60).toString() + 's';
  return seconds.toString() + 's';
}

String _dateLabel(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return day + '/' + month + ' ' + hour + ':' + minute;
}

IconData _statusIcon(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return Icons.check_rounded;
    case 'failed':
    case 'error': return Icons.error_outline_rounded;
    case 'stopped': return Icons.stop_rounded;
    case 'queued': return Icons.schedule_rounded;
    default: return Icons.bolt_rounded;
  }
}
).hasMatch(colorText)) {
      final sample = Color(int.parse('FF' + colorText.substring(1), radix: 16));
      return Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: sample,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: scheme.outlineVariant),
        ),
      );
    }

    final rawPoints = step['points'];
    if ((type == 'swipe' || type == 'drag' || type == 'multi_swipe') &&
        rawPoints is List && rawPoints.length >= 2) {
      final points = rawPoints.whereType<Map>().map((point) => Offset(
        (point['x'] as num?)?.toDouble() ?? 0,
        (point['y'] as num?)?.toDouble() ?? 0,
      )).toList(growable: false);
      return SizedBox(
        width: 62,
        height: 34,
        child: CustomPaint(
          painter: _MiniActionPathPainter(points: points, color: scheme.primary),
        ),
      );
    }

    final hasPoint = step['x'] is num && step['y'] is num;
    final hasArea = hasPoint && step['x2'] is num && step['y2'] is num;
    if (hasArea || type == 'area_click' || type == 'random_tap') {
      return Container(
        width: 38,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: scheme.primaryContainer.withValues(alpha: .55),
          border: Border.all(color: scheme.primary, width: 1.5),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Icon(Icons.crop_free_rounded, size: 17, color: scheme.onPrimaryContainer),
      );
    }
    if (hasPoint) {
      return SizedBox(
        width: 34,
        height: 34,
        child: DecoratedBox(
          decoration: BoxDecoration(color: scheme.primaryContainer, shape: BoxShape.circle),
          child: Icon(Icons.ads_click_rounded, size: 18, color: scheme.onPrimaryContainer),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _previewFallback(ColorScheme scheme, IconData icon) {
    return Container(
      width: 38,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
    );
  }

  Widget _buildStepCard(
    int index,
    ColorScheme scheme, {
    bool grouped = false,
    int dragIndex = 0,
  }) {
    final step = _steps[index];
    final stepId = _text(step['id'], 'action-' + index.toString());
    final type = _text(step['type'], 'reference_unsupported');
    final enabled = _bool(step['enabled'], true);
    final delayMs = _int(step['delay_ms']);
    final selected = _selected.contains(index);
    final expanded = _expandedStepId == stepId;
    return Padding(
      key: ValueKey<String>('step-' + stepId),
      padding: EdgeInsets.only(bottom: grouped ? 6 : 8, left: grouped ? 8 : 0, right: grouped ? 8 : 0),
      child: M3ECard(
        variant: selected ? M3ECardVariant.outlined : M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.fromLTRB(11, 10, 7, 10),
        child: Column(
          children: [
            Row(
              children: [
                Semantics(
                  button: true,
                  selected: selected,
                  label: selected ? 'Deselect step ' + (index + 1).toString() : 'Select step ' + (index + 1).toString(),
                  child: GestureDetector(
                    onLongPress: () => _toggleSelected(index),
                    child: Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? scheme.secondaryContainer : scheme.surfaceContainerHighest,
                        borderRadius: const BorderRadius.all(Radius.circular(12)),
                      ),
                      child: selected
                          ? Icon(Icons.check_rounded, size: 19, color: scheme.onSecondaryContainer)
                          : Text((index + 1).toString(), style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _expandedStepId = expanded ? null : stepId),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(_actionIcon(type), size: 18, color: scheme.primary),
                            const SizedBox(width: 7),
                            Expanded(child: Text(_label(type), maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: enabled ? scheme.onSurface : scheme.onSurfaceVariant))),
                          ]),
                          const SizedBox(height: 3),
                          Text(_summary(step), maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                          if (delayMs > 0 && type != 'wait' && type != 'delay') ...[
                            const SizedBox(height: 4),
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.timer_outlined, size: 13, color: scheme.onSurfaceVariant),
                              const SizedBox(width: 4),
                              Text('Delay ' + delayMs.toString() + ' ms',
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                            ]),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                _stepVisualPreview(step, type, scheme),
                const SizedBox(width: 5),
                M3ESwitch(
                  value: enabled,
                  semanticLabel: 'Enable step ' + (index + 1).toString(),
                  onChanged: (value) => setState(() {
                    _recordUndo();
                    step['enabled'] = value;
                  }),
                ),
                if (grouped) ...[
                  M3EIconButton(
                    tooltip: 'Move up',
                    variant: M3EIconButtonVariant.standard,
                    onPressed: index > 0 && _text(_steps[index - 1]['group_name']).trim() == _text(step['group_name']).trim()
                        ? () => _moveGroupedStep(index, -1) : null,
                    icon: const Icon(Icons.keyboard_arrow_up_rounded),
                  ),
                  M3EIconButton(
                    tooltip: 'Move down',
                    variant: M3EIconButtonVariant.standard,
                    onPressed: index + 1 < _steps.length && _text(_steps[index + 1]['group_name']).trim() == _text(step['group_name']).trim()
                        ? () => _moveGroupedStep(index, 1) : null,
                    icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  ),
                ] else
                  ReorderableDragStartListener(
                    index: dragIndex,
                    child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.drag_indicator_rounded, color: scheme.onSurfaceVariant)),
                  ),
                M3EIconButton(
                  tooltip: expanded ? 'Collapse step' : 'Edit step',
                  variant: expanded ? M3EIconButtonVariant.tonal : M3EIconButtonVariant.standard,
                  onPressed: () => setState(() => _expandedStepId = expanded ? null : stepId),
                  icon: Icon(expanded ? Icons.expand_less_rounded : Icons.tune_rounded),
                ),
              ],
            ),
            if (expanded) ...[
              const M3EDivider(inset: M3EDividerInset.middle),
              const SizedBox(height: 7),
              _ActionStepEditor(
                key: ValueKey<String>('editor-' + stepId + '-' + jsonEncode(step)),
                taskId: widget.taskId,
                catalog: _catalog,
                recognitionAssets: _recognitionAssets,
                recognitionGroups: _recognitionGroups,
                availableSteps: _steps,
                initial: _copyMap(step),
                initialType: type,
                onSaved: (updated) {
                  _recordUndo();
                  setState(() {
                    _steps[index] = _copyMap(updated);
                    _expandedStepId = null;
                  });
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildGroupCard(Map<String, dynamic> row, int rowIndex, ColorScheme scheme) {
    final name = _text(row['name']);
    final start = _int(row['start']);
    final end = _int(row['end']);
    final count = end - start;
    final firstId = start >= 0 && start < _steps.length ? _text(_steps[start]['id']) : name;
    final allEnabled = count > 0 &&
        _steps.sublist(start, end).every((step) => _bool(step['enabled'], true));
    return Padding(key: ValueKey<String>('group-' + name + '-' + firstId), padding: const EdgeInsets.only(bottom: 9), child: M3ECard(variant: M3ECardVariant.filled, expanded: true, padding: EdgeInsets.zero, child: Material(color: Colors.transparent, child: ExpansionTile(
        leading: Icon(Icons.folder_copy_rounded, color: scheme.primary),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(count.toString() + (count == 1 ? ' step' : ' steps')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            M3ESwitch(
              value: allEnabled,
              semanticLabel: 'Enable all steps in ' + name,
              onChanged: (value) => _setGroupEnabled(name, value),
            ),
            PopupMenuButton<String>(
              tooltip: 'Group actions',
              onSelected: (value) {
                if (value == 'rename') _renameGroup(name);
                if (value == 'duplicate') _duplicateGroup(name, start, end);
                if (value == 'ungroup') _ungroup(name);
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                PopupMenuItem(value: 'ungroup', child: Text('Ungroup')),
              ],
              icon: const Icon(Icons.more_vert_rounded),
            ),
            ReorderableDragStartListener(
              index: rowIndex,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: Icon(Icons.drag_indicator_rounded, color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
        children: [
          for (var i = start; i < end; i++) _buildStepCard(i, scheme, grouped: true),
          const SizedBox(height: 4),
        ],
      )),
      ),
    );
  }

  void _finish() => Navigator.of(context).pop(_steps.map(_copyMap).toList());

  @override
  Widget build(BuildContext context) {
    final rows = _visibleStepRows();
    final selectedCount = _selected.length;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _steps.length.toString() + (_steps.length == 1 ? ' step' : ' steps'),
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (_steps.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    if (_selected.length == _steps.length) {
                      _selected.clear();
                    } else {
                      _selected
                        ..clear()
                        ..addAll(List<int>.generate(_steps.length, (i) => i));
                    }
                  }),
                  child: Text(_selected.length == _steps.length ? 'Clear selection' : 'Select all'),
                ),
            ],
          ),
        ),
        if (selectedCount > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: M3ECard(
              variant: M3ECardVariant.filled,
              color: scheme.secondaryContainer,
              expanded: true,
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(selectedCount.toString(), style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w800)),
                  ),
                  M3EIconButton(
                    tooltip: 'Delete',
                    onPressed: _deleteSelected,
                    icon: Icon(Icons.delete_outline_rounded, color: scheme.error),
                    variant: M3EIconButtonVariant.tonal,
                  ),
                  M3EIconButton(tooltip: 'Copy', onPressed: _copySelected, icon: const Icon(Icons.copy_rounded), variant: M3EIconButtonVariant.standard),
                  M3EIconButton(tooltip: 'Duplicate', onPressed: _duplicateSelected, icon: const Icon(Icons.control_point_duplicate_rounded), variant: M3EIconButtonVariant.standard),
                  const Spacer(),
                  PopupMenuButton<String>(
                    tooltip: 'More selection actions',
                    onSelected: (value) {
                      if (value == 'paste' && _copiedSteps.isNotEmpty) _pasteCopied();
                      if (value == 'up') _moveSelected(-1);
                      if (value == 'down') _moveSelected(1);
                      if (value == 'replace') _replaceSelected();
                      if (value == 'enable') _batchSet('enabled', true);
                      if (value == 'disable') _batchSet('enabled', false);
                      if (value == 'group') _createGroupFromSelection();
                    },
                    itemBuilder: (_) => [
                      PopupMenuItem(value: 'paste', enabled: _copiedSteps.isNotEmpty, child: const Text('Paste')),
                      const PopupMenuItem(value: 'up', child: Text('Move up')),
                      const PopupMenuItem(value: 'down', child: Text('Move down')),
                      const PopupMenuItem(value: 'replace', child: Text('Replace')),
                      const PopupMenuItem(value: 'enable', child: Text('Enable')),
                      const PopupMenuItem(value: 'disable', child: Text('Disable')),
                      const PopupMenuItem(value: 'group', child: Text('Create group')),
                    ],
                    child: Padding(padding: const EdgeInsets.all(8), child: Icon(Icons.more_horiz_rounded, color: scheme.onSecondaryContainer)),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: _steps.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.touch_app_rounded, size: 36, color: scheme.primary),
                      const SizedBox(height: 10),
                      Text(
                        'Add a step',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                )
              : ReorderableListView.builder(
                  key: const ValueKey<String>('automation-action-list'),
                  scrollController: _stepScrollController,
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  buildDefaultDragHandles: false,
                  itemCount: rows.length,
                  onReorderItem: (oldIndex, newIndex) => _moveVisualRow(oldIndex, newIndex, rows),
                  itemBuilder: (context, rowIndex) {
                    final row = rows[rowIndex];
                    if (_text(row['kind']) == 'group') {
                      return _buildGroupCard(row, rowIndex, scheme);
                    }
                    return _buildStepCard(_int(row['start']), scheme, dragIndex: rowIndex);
                  },
                )
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _addAction(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add action'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            ),
          ),
        ),
      ],
    );
  }
}

class _ActionStepEditor extends StatefulWidget {
  const _ActionStepEditor({
    super.key,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.availableSteps,
    required this.initial,
    required this.initialType,
    required this.onSaved,
  });

  final ValueChanged<Map<String, dynamic>> onSaved;
  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> availableSteps;
  final Map<String, dynamic> initial;
  final String initialType;

  @override
  State<_ActionStepEditor> createState() => _ActionStepEditorState();
}

class _ActionStepEditorState extends State<_ActionStepEditor> {
  late Map<String, dynamic> _step;
  late String _type;
  late String _tapMode;
  final Map<String, dynamic> _extraFields = <String, dynamic>{};
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  final Map<String, bool> _switchValues = <String, bool>{};
  final ScrollController _formScrollController = ScrollController();
  late List<Map<String, dynamic>> _recognitionAssets;
  late List<String> _recognitionGroups;
  String? _error;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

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

  static const Map<String, String> _fieldLabels = <String, String>{
    'target': 'Target',
    'ai_prompt': 'What should AI look for?',
    'expected_result': 'Expected result',
    'task_id': 'Saved automation',
    'task_name': 'Automation name',
    'x': 'Selected point',
    'y': 'Selected point',
    'x2': 'Selected area',
    'y2': 'Selected area',
    'before_delay_ms': 'Wait before',
    'delay_ms': 'Wait after',
    'duration_ms': 'Duration',
    'repeat_count': 'Repeat',
    'prompt_timeout_seconds': 'Time limit',
    'min_ms': 'Shortest wait',
    'max_ms': 'Longest wait',
    'count': 'Repeat',
    'var_name': 'Name',
    'value': 'Text',
    'choice_source_variable': 'Options source variable',
    'builtin_name': 'Built-in variable',
    'counter_key': 'Counter',
    'counter_operation': 'Change',
    'counter_scope': 'Save count in',
    'counter_unit': 'Unit',
    'counter_amount_expression': 'Amount',
    'color': 'Colour',
    'tolerance': 'Similarity',
    'width': 'Width',
    'height': 'Height',
    'image_uri': 'Image',
    'threshold': 'Accuracy',
    'recognition_precision': 'Accuracy',
    'recognition_script': 'Language',
    'recognition_repeat_mode': 'Repeat matching',
    'recognition_repeat_count': 'Match count',
    'view_id': 'Control ID',
    'description': 'Control label',
    'target_package': 'App',
    'target_class': 'Control type',
    'ui_change_scope': 'Change type',
    'match_index': 'Which match',
    'match_mode': 'Match',
    'operator': 'Compare',
    'value_type': 'Value type',
    'on_fail': 'On failure',
    'success_skip': 'Skip after success',
    'fail_skip': 'Skip after failure',
    'to_step': 'Go to step',
    'success_to_step': 'Next step',
    'fail_to_step': 'Go to step',
    'retry_count': 'Retry times',
    'retry_delay_ms': 'Wait before retry',
    'random_offset': 'Randomise tap',
    'interval_ms': 'Repeat interval',
    'notification_title': 'Notification',
    'duration_seconds': 'Duration',
    'timeout_ms': 'Wait limit',
    'poll_ms': 'Check every',
    'status_var': 'Result name',
    'http_method': 'Request type',
    'http_headers': 'Request options',
    'package': 'App',
    'group_name': 'Group',
    'points': 'Touch path',
    'fingers': 'Finger paths',
    'recognition_region': 'Selected area',
    'microtask_steps': 'Group actions',
    'retry_actions': 'Retry actions',
    'on_success_actions': 'After success',
    'on_failure_actions': 'After failure',
    'else_actions': 'Otherwise',
    'branches': 'Conditions',
    'reference_warning': 'Review needed',
    'jump_mode': 'Paste order',
    'skip_on_failure': 'Skip if it fails',
    'infinite': 'Repeat until stopped',
  };

  static const List<String> _fieldKeys = <String>[
    'target', 'ai_prompt', 'expected_result', 'task_id', 'task_name', 'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms',
    'duration_ms', 'repeat_count', 'prompt_timeout_seconds', 'min_ms',
    'max_ms', 'count', 'var_name', 'value', 'choice_source_variable',
    'builtin_name', 'counter_key', 'counter_operation', 'counter_scope',
    'counter_unit', 'counter_amount_expression', 'color', 'tolerance',
    'width', 'height', 'image_uri', 'threshold', 'recognition_precision',
    'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count',
    'view_id', 'description', 'target_package', 'target_class', 'ui_change_scope', 'match_index',
    'match_mode', 'operator', 'value_type', 'on_fail', 'success_skip',
    'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count',
    'retry_delay_ms', 'random_offset', 'interval_ms', 'notification_title',
    'duration_seconds', 'timeout_ms', 'poll_ms', 'status_var', 'http_method',
    'http_headers', 'package', 'group_name', 'jump_mode', 'points', 'fingers',
    'recognition_region', 'microtask_steps', 'retry_actions',
    'on_success_actions', 'on_failure_actions', 'else_actions', 'branches',
  ];

  static const List<String> _boolKeys = <String>[
    'enabled', 'preview_only', 'allow_network', 'allow_broadcast',
    'allow_intent_uri', 'variable_persistent', 'use_variable_options',
    'save_failure_screenshot', 'sound', 'vibrate', 'is_random',
    'sequential', 'skip_on_failure', 'infinite', 'allow_ai_screen_upload',
  ];

  static const Set<String> _numberKeys = <String>{
    'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms', 'duration_ms',
    'repeat_count', 'prompt_timeout_seconds', 'min_ms', 'max_ms', 'count',
    'tolerance', 'width', 'height', 'threshold', 'recognition_repeat_count',
    'match_index', 'success_skip', 'fail_skip', 'to_step', 'success_to_step',
    'fail_to_step', 'retry_count', 'retry_delay_ms', 'random_offset',
    'interval_ms', 'duration_seconds', 'timeout_ms', 'poll_ms',
  };

  static const Set<String> _jsonKeys = <String>{
    'http_headers', 'points', 'fingers', 'recognition_region',
    'microtask_steps', 'retry_actions', 'on_success_actions',
    'on_failure_actions', 'else_actions', 'branches',
  };

  @override
  void initState() {
    super.initState();
    _step = _copyMap(widget.initial);
    final legacyJump = _step['jump_enabled'] == true;
    final legacyRandom = _step['random_selection'] == true;
    _step['jump_mode'] = legacyRandom
        ? 'random'
        : (legacyJump ? 'jump1' : _text(_step['jump_mode'], 'sequential'));
    _step.remove('jump_enabled');
    _step.remove('jump_count');
    _step.remove('random_selection');
    _step.remove('cursor_variable');
    _type = MilaActionEditorModel.editorType(widget.initialType);
    _tapMode = MilaActionEditorModel.tapMode(widget.initialType, _text(_step['tap_mode']));
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
    _recognitionAssets = widget.recognitionAssets.map(_copyMap).toList();
    _recognitionGroups = List<String>.from(widget.recognitionGroups);
    for (final key in _fieldKeys) {
      final value = _step[key];
      String display;
      if (_jsonKeys.contains(key) && value is! String) {
        display = _pretty(value ?? (key == 'http_headers' || key == 'recognition_region' ? <String, dynamic>{} : <dynamic>[]));
      } else {
        display = _text(value);
      }
      _controllers[key] = TextEditingController(text: display);
    }
    for (final key in _boolKeys) {
      _switchValues[key] = _bool(
        _step[key],
        key == 'enabled' ||
            key == 'variable_persistent' ||
            (key == 'sequential' && (_type == 'paste_text_group' || _type == 'paste_text_group_all')),
      );
    }
    _selectionSubscription = MilaNative.selections.listen(_handleSelection);
    for (final entry in _step.entries) {
      if (!_fieldKeys.contains(entry.key) &&
          !_boolKeys.contains(entry.key) &&
          entry.key != 'id' &&
          entry.key != 'type') {
        _extraFields[entry.key] = entry.value;
      }
    }
  }

  void _handleSelection(Map<dynamic, dynamic> event) {
    final name = _text(event['event']);
    if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
      final nodeText = _text(event['node_text']);
      final nodeLabel = _text(event['node_label']);
      if (nodeText.trim().isNotEmpty || nodeLabel.trim().isNotEmpty) {
        _controllers['target']?.text = nodeText.trim().isNotEmpty ? nodeText : nodeLabel;
      }
      final mappings = <String, String>{
        'node_view_id': 'view_id',
        'node_description': 'description',
        'node_package': 'target_package',
        'node_class': 'target_class',
        'node_left': 'x',
        'node_top': 'y',
      };
      for (final entry in mappings.entries) {
        final value = event[entry.key];
        if (value != null) _controllers[entry.value]?.text = value.toString();
      }
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
      final uri = _text(event['image_uri']);
      if (uri.isNotEmpty) _controllers['image_uri']?.text = uri;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
      final text = _text(event['text']).trim();
      if (text.isNotEmpty) _controllers['target']?.text = text;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
      final color = _text(event['color']);
      if (color.isNotEmpty) _controllers['color']?.text = color;
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_PICK_FAILED') {
      if (mounted) {
        setState(() => _error = _text(event['message'], 'Selection is unavailable on this screen'));
      }
    } else if (name == 'com.mila.agent.SCREEN_POINT_PICKED') {
      _controllers['x']?.text = _text(event['screen_x']);
      _controllers['y']?.text = _text(event['screen_y']);
      if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
      if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_GESTURE_PICKED') {
      final rawPoints = event['points'];
      if (rawPoints is List && rawPoints.length >= 2) {
        final points = rawPoints.whereType<Map>().map((point) => <String, int>{
          'x': _int(point['x']), 'y': _int(point['y']),
        }).toList();
        _step['points'] = points;
        _controllers['x']?.text = points.first['x'].toString();
        _controllers['y']?.text = points.first['y'].toString();
        _controllers['x2']?.text = points.last['x'].toString();
        _controllers['y2']?.text = points.last['y'].toString();
      }
      if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
      if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      final left = _int(event['area_left']);
      final top = _int(event['area_top']);
      final right = _int(event['area_right']);
      final bottom = _int(event['area_bottom']);
      if (_type == 'area_click' || _type == 'random_tap' || _type == 'swipe' || _type == 'drag' ||
          (_type == 'tap' && MilaActionEditorModel.needsAreaSelection(_tapMode))) {
        _controllers['x']?.text = left.toString();
        _controllers['y']?.text = top.toString();
        _controllers['x2']?.text = right.toString();
        _controllers['y2']?.text = bottom.toString();
        if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
        if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      } else {
        final region = <String, dynamic>{
          'left': left,
          'top': top,
          'right': right,
          'bottom': bottom,
        };
        _step['recognition_region'] = region;
        final sourceWidth = event['screenWidth'] ?? event['screen_width_px'];
        final sourceHeight = event['screenHeight'] ?? event['screen_height_px'];
        if (sourceWidth != null) {
          _step['screen_width_px'] = _int(sourceWidth);
        }
        if (sourceHeight != null) {
          _step['screen_height_px'] = _int(sourceHeight);
        }
        _controllers['recognition_region']?.text = _pretty(region);
      }
      if (mounted) setState(() => _error = null);
    }
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    _formScrollController.dispose();
    super.dispose();
  }

  String _label(String type) {
    const labels = <String, String>{
      'tap': 'Tap',
      'double_tap': 'Double tap',
      'multi_tap': 'Multi-touch tap',
      'long_press': 'Long press',
      'swipe': 'Swipe',
      'multi_swipe': 'Multi-finger swipe',
      'random_tap': 'Random tap',
      'repeat_click': 'Repeat taps',
      'area_click': 'Tap in area',
      'scroll': 'Scroll',
      'wait': 'Wait',
      'random_wait': 'Random wait',
      'tap_text': 'Tap text',
      'tap_button': 'Tap button',
      'if_text': 'Text appears',
      'if_button': 'Button appears',
      'if_app': 'App is open',
      'if_color': 'Colour appears',
      'tap_color': 'Tap colour',
      'if_image': 'Image appears',
      'tap_image': 'Tap image',
      'if_ocr_text': 'Text on screen appears',
      'tap_ocr_text': 'Tap detected text',
      'wait_text': 'Wait for text',
      'wait_text_gone': 'Wait for text to disappear',
      'wait_image': 'Wait for image',
      'wait_image_gone': 'Wait for image to disappear',
      'wait_color': 'Wait for colour',
      'wait_color_gone': 'Wait for colour to disappear',
      'ai_screen_check': 'AI screen check',
      'ai_read_value': 'AI read value',
      'ai_find_tap': 'AI find and tap',
      'ai_find_tap_all': 'AI tap all matches',
      'wait_button': 'Wait for button',
      'wait_ui_change': 'Wait for screen change',
      'set_text': 'Type text',
      'paste_text': 'Paste text',
      'set_clipboard': 'Copy text',
      'copy_text': 'Copy selected text',
      'paste_text_group': 'Paste from list',
      'paste_text_group_all': 'Paste from list',
      'launch_app': 'Open app',
      'open_url': 'Open link',
      'back': 'Back',
      'home': 'Home',
      'recents': 'Recent apps',
      'set_variable': 'Set value',
      'math_variable': 'Change number',
      'set_variables': 'Set multiple values',
      'scan_text': 'Read screen text',
      'text_variable': 'Edit text',
      'random_number': 'Random number',
      'if_variable': 'Check value',
      'run_subtask': 'Run another automation',
      'jump': 'Jump to step',
      'loop': 'Repeat steps',
      'loop_end': 'End repeat',
      'break_loop': 'Exit repeat',
      'continue_loop': 'Next repeat',
      'jump_group': 'Jump to action group',
      'wait_input': 'Wait for input',
      'pause': 'Pause',
      'notification': 'Show notification',
      'if_time': 'Check time',
      'if_page': 'Check page',
      'choice_dialog': 'Choose an option',
      'random_from_list': 'Choose random item',
      'request_get': 'Check online',
      'popup_message': 'Show message',
      'open_app_settings': 'Open app settings',
      'lock_screen': 'Lock screen',
      'notifications_panel': 'Open notifications',
      'quick_settings': 'Quick settings',
      'power_dialog': 'Power menu',
      'split_screen': 'Split screen',
      'take_screenshot': 'Save screenshot',
      'search_web': 'Search web',
      'read_page_text': 'Read page text',
      'get_input_text': 'Read input field',
      'set_input_text_index': 'Fill input field',
      'wait_app': 'Wait for app',
      'reminder': 'Reminder',
      'wait_notification': 'Wait for notification',
      'microtask': 'Run action group',
      'wake_screen': 'Wake screen',
      'wait_unlock': 'Wait for unlock',
      'online_recognition': 'Online image check',
      'open_dialer': 'Open phone dialer',
      'device_variable': 'Read device value',
      'focus_node': 'Focus control',
      'clear_focus_node': 'Clear focus',
      'select_node': 'Select control',
      'copy_node_text': 'Copy control text',
      'scroll_node_forward': 'Scroll down',
      'scroll_node_backward': 'Scroll up',
      'expand_node': 'Expand control',
      'collapse_node': 'Collapse control',
      'show_node': 'Show control',
      'set_node_progress': 'Adjust slider',
      'long_click_node': 'Long press control',
      'set_node_text': 'Fill selected field',
      'set_node_checked': 'Change checkbox',
      'if_node_checked': 'Check checkbox',
      'if_node_enabled': 'Check control availability',
      'if_node_selected': 'Check selection',
      'execution_counter': 'Execution counter',
      'task_counter': 'Task counter',
      'time_counter': 'Time counter',
      'conditional_branch_group': 'Choose a path',
      'intent_uri': 'Open approved app action',
      'reference_unsupported': 'Unsupported action',
      'open_contacts': 'Open contacts',
    };
    final friendly = labels[type];
    if (friendly != null) return friendly;
    final source = widget.catalog.where((item) => _text(item['type']) == type);
    if (source.isNotEmpty) {
      final raw = _text(source.first['label'], type).trim();
      if (raw.isNotEmpty) return raw;
    }
    final words = type.replaceAll('_', ' ').trim();
    return words.isEmpty ? 'Action' : words[0].toUpperCase() + words.substring(1);
  }

  List<Widget> _fields(Iterable<String> keys) {
    return keys.where((key) => !_jsonKeys.contains(key)).map((key) {
      final multiline = key == 'value' || key == 'target' || key == 'ai_prompt';
      final label = _actionFieldLabel(key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: M3ETextField(
          controller: _controllers[key],
          label: label,
          placeholder: 'Enter ' + label.toLowerCase(),
          minLines: multiline ? 2 : 1,
          maxLines: multiline ? 4 : 1,
          keyboardType: _numberKeys.contains(key)
              ? const TextInputType.numberWithOptions(decimal: true, signed: true)
              : TextInputType.text,
          textCapitalization: key == 'target' || key == 'value' ? TextCapitalization.sentences : TextCapitalization.none,
        ),
      );
    }).toList();
  }

  List<Widget> _switches(Iterable<String> keys) {
    return keys.map<Widget>((key) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Expanded(child: Text(_fieldLabels[key] ?? key, style: Theme.of(context).textTheme.bodyMedium)),
        M3ESwitch(value: _switchValues[key] ?? false, semanticLabel: _fieldLabels[key] ?? key,
          onChanged: (value) => setState(() => _switchValues[key] = value)),
      ]),
    )).toList();
  }

  String _actionFieldLabel(String key) {
    if (_type == 'repeat_click') {
      const labels = <String, String>{
        'x': 'X coordinate',
        'y': 'Y coordinate',
        'count': 'Number of clicks',
        'repeat_count': 'Action repeat execution times',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'interval_ms': 'Click interval time · ms',
        'random_offset': 'Random offset · pixels',
        'before_delay_ms': 'Start delay · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'area_click') {
      const labels = <String, String>{
        'x': 'Area left',
        'y': 'Area top',
        'x2': 'Area right',
        'y2': 'Area bottom',
        'count': 'Number of area taps',
        'repeat_count': 'Action repeat execution times',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'interval_ms': 'Click interval time · ms',
        'random_offset': 'Random offset · pixels',
        'before_delay_ms': 'Start delay · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'random_tap') {
      const labels = <String, String>{
        'x': 'Area left',
        'y': 'Area top',
        'x2': 'Area right',
        'y2': 'Area bottom',
        'duration_ms': 'Click duration · ms',
        'delay_ms': 'Click delay time · ms',
        'random_offset': 'Random offset · pixels',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'double_tap' || _type == 'tap' || _type == 'long_press') {
      const labels = <String, String>{
        'x': 'X coordinate',
        'y': 'Y coordinate',
        'duration_ms': 'Press duration · ms',
        'delay_ms': 'Click delay time · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    if (_type == 'swipe') {
      const labels = <String, String>{
        'x': 'Start X',
        'y': 'Start Y',
        'x2': 'End X',
        'y2': 'End Y',
        'duration_ms': 'Swipe duration · ms',
      };
      return labels[key] ?? _fieldLabels[key] ?? key;
    }
    return _fieldLabels[key] ?? key;
  }

  bool _hasCoordinates(Map<String, dynamic> changed, List<String> keys) {
    return keys.every((key) => changed[key] is num);
  }

  Future<void> _reloadRecognitionAssets() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      setState(() {
        _recognitionAssets = _mapList(data['recognitionAssets']);
        _recognitionGroups = (data['assetGroups'] is List
            ? (data['assetGroups'] as List).map((e) => _text(e)).toList()
            : <String>['Default']);
        if (_recognitionGroups.isEmpty) _recognitionGroups = <String>['Default'];
      });
    } catch (_) { }
  }

  Future<void> _pickImageTemplate() async {
    try {
      final uri = await MilaNative.pickImageTemplate();
      if (uri != null && uri.isNotEmpty && mounted) {
        setState(() => _controllers['image_uri']?.text = uri);
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image: ' + error.toString());
    }
  }

  Future<void> _pickImageSearchArea() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      final request = await MilaNative.pickScreenArea(
        purpose: 'area',
        title: 'Pick image search area',
      );
      if (request['requiresAccessibility'] == true && mounted) {
        await _ensureAccessibilityAccess(context);
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image search area: ' + error.toString());
    }
  }

  Widget _imageTapMatchSelector() {
    final selected = _controllers['match_mode']?.text.trim() ?? 'best';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('When the image is found', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            M3EChip(
              label: 'Tap best match',
              type: M3EChipType.filter,
              selected: selected != 'all',
              onPressed: () => setState(() => _controllers['match_mode']?.text = 'best'),
            ),
            M3EChip(
              label: 'Tap all matches',
              type: M3EChipType.filter,
              selected: selected == 'all',
              onPressed: () => setState(() => _controllers['match_mode']?.text = 'all'),
            ),
          ],
        ),
        Text(
          'All matches is limited to eight confident results inside the selected area.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _aiMatchChoice() {
    final selected = _text(_step['match_mode'], 'best');
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Which match?', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(child: M3EChip(label: 'Best', type: M3EChipType.filter, selected: selected == 'best', onPressed: () => setState(() => _step['match_mode'] = 'best'))),
            const SizedBox(width: 6),
            Expanded(child: M3EChip(label: 'First', type: M3EChipType.filter, selected: selected == 'first', onPressed: () => setState(() => _step['match_mode'] = 'first'))),
          ],
        ),
        const SizedBox(height: 4),
        Text('The AI checks the selected region before tapping.', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
      ],
    );
  }

  Future<void> _pickPointTarget() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      await MilaNative.pickScreenPoint();
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not open the point picker');
    }
  }

  Future<void> _pickVisibleTarget() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      Map<String, dynamic> request = <String, dynamic>{};
      if (_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) {
        request = await MilaNative.pickScreenArea(purpose: 'color', title: 'Pick colour');
      } else if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) {
        request = await MilaNative.pickScreenArea(purpose: 'image', title: 'Pick image');
      } else if (_type.contains('ocr') || _type == 'find_text' || _type == 'text_recognition' ||
          (_type == 'tap' && _tapMode == 'text')) {
        request = await MilaNative.pickScreenArea(purpose: 'text', title: 'Pick text');
      } else if (_aiScreenTypes.contains(_type)) {
        request = await MilaNative.pickScreenArea(purpose: 'area', title: 'Pick AI search area');
      } else if (_type == 'swipe' || _type == 'drag' || _type == 'multi_swipe') {
        request = await MilaNative.pickScreenGesture(title: 'Draw swipe path');
      } else if (_type == 'area_click' || _type == 'random_tap' ||
          (_type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area'))) {
        request = await MilaNative.pickScreenArea(purpose: 'area', title: 'Pick area');
      } else {
        await MilaNative.pickAccessibilityNode();
        return;
      }
      if (request['requiresAccessibility'] == true && mounted) {
        await _ensureAccessibilityAccess(context);
      }
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not open Pick');
    }
  }

  void _setJumpMode(String mode) {
    final controller = _controllers['jump_mode'];
    if (controller == null) return;
    setState(() {
      controller.text = mode;
      _error = null;
    });
  }

  Widget _tapModeSelector() {
    const modes = <(String, String)>[
      ('single', 'Tap'),
      ('double', 'Double tap'),
      ('hold', 'Long press'),
      ('repeat', 'Repeat taps'),
      ('button', 'Button'),
      ('text_control', 'Text control'),
      ('text', 'Text on screen'),
      ('image', 'Image'),
      ('color', 'Colour'),
      ('area', 'Area'),
      ('random_area', 'Random area'),
    ];
    return DropdownButtonFormField<String>(
      initialValue: modes.any((mode) => mode.$1 == _tapMode) ? _tapMode : 'single',
      decoration: const InputDecoration(
        labelText: 'Tap style',
        prefixIcon: Icon(Icons.touch_app_rounded),
        isDense: true,
      ),
      items: modes.map((mode) => DropdownMenuItem<String>(value: mode.$1, child: Text(mode.$2))).toList(),
      onChanged: (value) => setState(() {
        if (value == null) return;
        final previousMode = _tapMode;
        final durationController = _controllers['duration_ms'];
        final currentDuration = int.tryParse(durationController?.text.trim() ?? '');
        final previousDefault = MilaActionEditorModel.defaultDurationForMode(previousMode);
        final nextDefault = MilaActionEditorModel.defaultDurationForMode(value);
        _tapMode = value;
        if (currentDuration == null ||
            currentDuration == previousDefault ||
            (value == 'hold' && currentDuration < 350)) {
          durationController?.text = nextDefault.toString();
        }
        if (value == 'repeat') {
          if ((_controllers['count']?.text.trim() ?? '').isEmpty) _controllers['count']?.text = '3';
          if ((_controllers['interval_ms']?.text.trim() ?? '').isEmpty) _controllers['interval_ms']?.text = '90';
        }
        _error = null;
      }),
    );
  }

  Widget _tapDurationControl() {
    final maximum = _tapMode == 'hold' ? 5000 : 1000;
    final minimum = _tapMode == 'hold' ? 350 : 1;
    final fallback = MilaActionEditorModel.defaultDurationForMode(_tapMode);
    final duration = _int(_controllers['duration_ms']?.text, fallback).clamp(minimum, maximum).toDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          const Expanded(child: Text('Press duration')),
          Text('${duration.round()} ms'),
        ]),
        Slider(
          value: duration,
          min: minimum.toDouble(),
          max: maximum.toDouble(),
          divisions: maximum > 1000 ? 99 : 49,
          onChanged: (value) => setState(() {
            _controllers['duration_ms']?.text = value.round().toString();
          }),
        ),
      ],
    );
  }

  Widget _pasteModeSelector() {
    final selected = _controllers['jump_mode']?.text.trim() ?? 'sequential';
    const modes = <(String, String)>[
      ('sequential', '1 → 2 → 3'),
      ('random', 'Random'),
      ('jump1', 'Jump1 · 1, 3, 5…'),
      ('jump2', 'Jump2 · 2, 4, 6…'),
    ];
    return Wrap(spacing: 7, runSpacing: 7, children: modes.map((mode) => M3EChip(
      label: mode.$2, type: M3EChipType.filter, selected: selected == mode.$1,
      onPressed: () => _setJumpMode(mode.$1),
    )).toList());
  }


  Future<void> _resetTextGroupProgress() async {
    final groupId = _controllers['target']?.text.trim() ?? '';
    if (groupId.isEmpty) {
      _showMessage(context, 'Choose a saved text group first');
      return;
    }
    try {
      await MilaNative.resetTextGroupCursor(widget.taskId, groupId);
      if (mounted) _showMessage(context, 'Saved text-group progress reset');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not reset progress: ' + error.toString());
    }
  }

  Future<void> _chooseTextGroup() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final groups = _mapList(data['textGroups']);
      if (groups.isEmpty) {
        _showMessage(context, 'Create a text group in Automation tools first');
        return;
      }
      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose text group'),
          children: groups.map((group) => SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, group),
            child: M3EListItem(
              headline: _text(group['name'], 'Text group'),
              supportingText: _mapList(group['items']).length.toString() + ' items',
            ),
          )).toList(),
        ),
      );
      if (selected == null || !mounted) return;
      final id = _text(selected['id'], _text(selected['name']));
      _controllers['target']?.text = id;
      if (mounted) _showMessage(context, 'Text list selected');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not load text groups: ' + error.toString());
    }
  }

  Future<void> _chooseSubtask() async {
    try {
      final data = await MilaNative.dashboard();
      if (!mounted) return;
      final currentId = _text(_step['id']);
      final tasks = _mapList(data['tasks'])
          .where((task) =>
              _text(task['id']).isNotEmpty &&
              _text(task['id']) != widget.taskId &&
              _text(task['id']) != currentId &&
              task['enabled'] != false)
          .toList()
        ..sort((a, b) => _text(a['name']).toLowerCase().compareTo(
              _text(b['name']).toLowerCase(),
            ));
      if (tasks.isEmpty) {
        _showMessage(context, 'Create another automation first');
        return;
      }

      final selected = await showDialog<Map<String, dynamic>>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: const Text('Choose automation'),
          children: tasks.map((task) => M3EListItem(
            headline: _text(task['name'], 'Automation'),
            supportingText: _mapList(task['steps']).length.toString() + ' steps',
            leading: const Icon(Icons.playlist_play_rounded),
            onTap: () => Navigator.pop(dialogContext, task),
          )).toList(growable: false),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() {
        _controllers['task_id']?.text = _text(selected['id']);
        _controllers['task_name']?.text = _text(selected['name']);
        _error = null;
      });
    } catch (error) {
      if (mounted) {
        _showMessage(context, 'Could not load saved automations: ' + error.toString());
      }
    }
  }

  Future<void> _chooseRecognitionResource() async {
    if (_recognitionAssets.isEmpty) {
      _showMessage(context, 'Save a recognition resource first');
      return;
    }
    final asset = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Choose recognition resource'),
        children: _recognitionAssets.map((item) => SimpleDialogOption(
          onPressed: () => Navigator.pop(dialogContext, item),
          child: M3EListItem(
            headline: _text(item['name'], 'Recognition resource'),
            supportingText: _text(item['kind']) + ' · ' + _text(item['asset_group'], 'Default'),
          ),
        )).toList(),
      ),
    );
    if (asset == null) return;
    final kind = _text(asset['kind']);
    final value = _text(asset['value']);
    if (kind == 'image') _controllers['image_uri']?.text = value;
    else if (kind == 'color') _controllers['color']?.text = value;
    else {
      _controllers['target']?.text = value;
      _controllers['view_id']?.text = _text(asset['view_id']);
      _controllers['description']?.text = _text(asset['description']);
    }
  }

  Future<void> _saveRecognitionResource() async {
    final type = _type;
    final mode = type == 'tap' ? _tapMode : type;
    String kind = 'button';
    String value = _controllers['target']?.text.trim() ?? '';
    if (type.contains('image') || mode == 'image') {
      kind = 'image';
      value = _controllers['image_uri']?.text.trim() ?? '';
    } else if (type.contains('color') || mode == 'color') {
      kind = 'color';
      value = _controllers['color']?.text.trim() ?? '';
    } else if (value.isEmpty) {
      value = _controllers['view_id']?.text.trim() ?? '';
    }
    if (value.isEmpty) {
      _showMessage(context, 'Enter a button, color or image reference first');
      return;
    }
    final name = TextEditingController();
    String selectedGroup = _recognitionGroups.first;
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Save recognition resource'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Resource name')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: selectedGroup,
                  items: _recognitionGroups.map((group) => DropdownMenuItem(value: group, child: Text(group))).toList(),
                  onChanged: (value) => setDialogState(() => selectedGroup = value ?? selectedGroup),
                  decoration: const InputDecoration(labelText: 'Resource group'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (save == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveRecognitionAsset(name.text.trim(), kind, value, selectedGroup);
      await _reloadRecognitionAssets();
      _showMessage(context, 'Recognition resource saved');
    }
    name.dispose();
  }

  Widget? _friendlyTimingPreset() {
    if (_type == 'wait' || _type == 'delay') {
      final current = _int(_controllers['duration_ms']?.text, 1000);
      final selected = current <= 1000 ? '1 s' : current <= 2000 ? '2 s' : current <= 5000 ? '5 s' : '10 s';
      return _choiceRow('Wait time', const ['1 s', '2 s', '5 s', '10 s'], selected, (value) {
        const milliseconds = <String, String>{'1 s': '1000', '2 s': '2000', '5 s': '5000', '10 s': '10000'};
        _controllers['duration_ms']?.text = milliseconds[value]!;
        setState(() {});
      });
    }
    final isClick = _type.contains('tap') || _type.contains('click') || _type.contains('press') || _type == 'swipe' || _type == 'drag';
    if (!isClick) return null;
    final intervalKey = _type == 'repeat_click' || _type == 'area_click' || (_type == 'tap' && (_tapMode == 'repeat' || _tapMode == 'area'))
        ? 'interval_ms' : 'delay_ms';
    final current = _int(_controllers[intervalKey]?.text, 90);
    final selected = current <= 60 ? 'Fast' : current >= 150 ? 'Slow' : 'Normal';
    return _choiceRow('Speed', const ['Fast', 'Normal', 'Slow'], selected, (value) {
      const milliseconds = <String, String>{'Fast': '45', 'Normal': '90', 'Slow': '180'};
      _controllers[intervalKey]?.text = milliseconds[value]!;
      setState(() {});
    });
  }

  Widget _choiceRow(String title, List<String> options, String selected, ValueChanged<String> onSelected) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, runSpacing: 7, children: options.map((value) => M3EChip(
          label: value, type: M3EChipType.filter, selected: selected == value, onPressed: () => onSelected(value),
        )).toList()),
      ],
    );
  }


  Widget? _friendlyMatchPreset() {
    if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) {
      final raw = num.tryParse(_controllers['threshold']?.text ?? '') ?? 0.82;
      final selected = raw < 0.75 ? 'Flexible' : raw < 0.9 ? 'Balanced' : 'Exact';
      return _choiceRow('Match', const ['Flexible', 'Balanced', 'Exact'], selected, (value) {
        const values = <String, String>{'Flexible': '0.68', 'Balanced': '0.82', 'Exact': '0.94'};
        _controllers['threshold']?.text = values[value]!;
        setState(() {});
      });
    }
    if (_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) {
      final raw = _int(_controllers['tolerance']?.text, 20);
      final selected = raw >= 35 ? 'Similar' : raw >= 12 ? 'Balanced' : 'Exact';
      return _choiceRow('Colour match', const ['Similar', 'Balanced', 'Exact'], selected, (value) {
        const values = <String, String>{'Similar': '45', 'Balanced': '20', 'Exact': '6'};
        _controllers['tolerance']?.text = values[value]!;
        setState(() {});
      });
    }
    if (_type.contains('text') || _type.contains('ocr') || (_type == 'tap' && (_tapMode == 'text' || _tapMode == 'text_control'))) {
      final raw = (_controllers['match_mode']?.text ?? 'contains').toLowerCase();
      final selected = raw == 'exact' ? 'Exact' : raw == 'any' ? 'Any text' : 'Contains';
      return _choiceRow('Text match', const ['Contains', 'Exact', 'Any text'], selected, (value) {
        const values = <String, String>{'Contains': 'contains', 'Exact': 'exact', 'Any text': 'any'};
        _controllers['match_mode']?.text = values[value]!;
        setState(() {});
      });
    }
    return null;
  }


  Widget? _friendlyUiChangeScope() {
    if (_type != 'wait_ui_change') return null;
    final scope = _controllers['ui_change_scope']?.text.trim().toLowerCase() ?? 'any';
    const labels = <String, String>{
      'any': 'Any change',
      'content': 'Content',
      'window': 'Window',
      'interaction': 'Interaction',
    };
    final selected = labels[scope] == null ? 'Any change' : labels[scope]!;
    return _choiceRow(
      'Wait for',
      labels.values.toList(growable: false),
      selected,
      (value) {
        final entry = labels.entries.firstWhere((item) => item.value == value);
        _controllers['ui_change_scope']?.text = entry.key;
        setState(() {});
      },
    );
  }

  Widget? _friendlyScanRatePreset() {
    final imageWait = _type == 'wait_image' || _type == 'wait_image_gone';
    final aiWait = _type == 'ai_wait_for' || _type == 'ai_wait_until_gone';
    if (!imageWait && !aiWait) return null;

    final rates = aiWait
        ? const <String, int>{
            '0.2/sec': 5000,
            '0.5/sec': 2000,
            '1/sec': 1000,
            '2/sec': 500,
          }
        : const <String, int>{
            '0.5/sec': 2000,
            '1/sec': 1000,
            '2/sec': 500,
            '3/sec': 333,
            '5/sec': 200,
          };
    final pollMs = _int(_controllers['poll_ms']?.text, aiWait ? 1000 : 333);
    final selected = rates.entries.reduce((a, b) =>
      (a.value - pollMs).abs() <= (b.value - pollMs).abs() ? a : b).key;
    return _choiceRow(aiWait ? 'AI check rate' : 'Scan rate', rates.keys.toList(growable: false), selected, (value) {
      _controllers['poll_ms']?.text = rates[value]!.toString();
      setState(() {});
    });
  }

  Widget? _friendlyTapCountPreset() {
    final repeatTap = _type == 'repeat_click' || (_type == 'tap' && _tapMode == 'repeat');
    final areaTap = _type == 'area_click' || (_type == 'tap' && _tapMode == 'area');
    if (!repeatTap && !areaTap && _type != 'loop') return null;
    final raw = int.tryParse(_controllers['count']?.text ?? '') ?? 1;
    const options = <int>[1, 3, 5, 10];
    final selected = options.contains(raw) ? raw : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(_type == 'loop' ? 'Repeat' : 'Taps per target',
          style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, children: options.map((value) => M3EChip(
          label: value.toString(), type: M3EChipType.filter, selected: selected == value,
          onPressed: () => setState(() => _controllers['count']?.text = value.toString()),
        )).toList()),
      ],
    );
  }


  Widget _stepDestination(String key, String label) {
    final current = int.tryParse(_controllers[key]?.text ?? '');
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('Continue normally')),
      ...widget.availableSteps.asMap().entries
          .where((entry) => _text(entry.value['id']) != _text(_step['id']))
          .map((entry) {
        final stepType = _text(entry.value['type'], 'Step');
        final stepLabel = _label(stepType);
        return DropdownMenuItem<int?>(
          value: entry.key,
          child: Text('Step ' + (entry.key + 1).toString() + ' · ' + stepLabel,
              overflow: TextOverflow.ellipsis),
        );
      }),
    ];
    return DropdownButtonFormField<int?>(
      initialValue: current,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: (value) => setState(() {
        if (value == null) {
          _controllers[key]?.clear();
        } else {
          _controllers[key]?.text = value.toString();
        }
      }),
    );
  }

  Widget _groupDestination() {
    final groups = widget.availableSteps
        .map((step) => _text(step['group_name']).trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final current = _controllers['group_name']?.text.trim() ?? '';
    return DropdownButtonFormField<String>(
      initialValue: groups.contains(current) ? current : null,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Action group'),
      items: groups.map((name) => DropdownMenuItem<String>(
        value: name,
        child: Text(name, overflow: TextOverflow.ellipsis),
      )).toList(),
      onChanged: (value) => setState(() {
        _controllers['group_name']?.text = value ?? '';
      }),
    );
  }

  Widget _friendlyLoopCountPreset() {
    final current = _int(_controllers['count']?.text, 3);
    const options = <int>[2, 3, 5, 10];
    final selected = options.contains(current) ? current : 3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Repeat steps', style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 7),
        Wrap(spacing: 7, children: options.map((value) => M3EChip(
          label: value.toString(), type: M3EChipType.filter, selected: selected == value,
          onPressed: () => setState(() => _controllers['count']?.text = value.toString()),
        )).toList()),
      ],
    );
  }


  Widget _stepOutcomeSettings() {
    const failureOptions = <String, String>{
      'continue': 'Continue',
      'stop': 'Stop',
      'retry': 'Retry',
      'jump': 'Jump to',
    };
    var selectedFailure = failureOptions.containsKey(_controllers['on_fail']?.text)
        ? _controllers['on_fail']!.text
        : 'continue';
    var retryCount = int.tryParse(_controllers['retry_count']?.text ?? '') ?? 1;
    return StatefulBuilder(
      builder: (context, setOutcomeState) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('If success', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          _stepDestination('success_to_step', 'Next step'),
          const SizedBox(height: 14),
          const Text('If failed', style: TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            initialValue: selectedFailure,
            decoration: const InputDecoration(labelText: 'When a step fails'),
            items: failureOptions.entries.map((entry) => DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value),
            )).toList(),
            onChanged: (value) {
              if (value == null) return;
              setOutcomeState(() => selectedFailure = value);
              _controllers['on_fail']?.text = value;
              setState(() {});
            },
          ),
          if (selectedFailure == 'retry') ...[
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: <int>[1, 2, 3, 5, 10].contains(retryCount) ? retryCount : 1,
              decoration: const InputDecoration(labelText: 'Retry times'),
              items: const [1, 2, 3, 5, 10].map((value) => DropdownMenuItem(
                value: value,
                child: Text(value.toString()),
              )).toList(),
              onChanged: (value) {
                if (value == null) return;
                setOutcomeState(() => retryCount = value);
                _controllers['retry_count']?.text = value.toString();
              },
            ),
          ],
          if (selectedFailure == 'jump') ...[
            const SizedBox(height: 8),
            _stepDestination('fail_to_step', 'Jump to'),
          ],
        ],
      ),
    );
  }

  void _save() {
    final changed = _copyMap(_step);
    changed['type'] = _type;
    for (final key in _fieldKeys) {
      final value = _controllers[key]?.text ?? '';
      if (_jsonKeys.contains(key)) {
        try {
          if (value.trim().isNotEmpty) changed[key] = jsonDecode(value);
          else changed.remove(key);
        } catch (_) {
          setState(() => _error = 'The ' + key + ' field must contain valid JSON');
          return;
        }
      } else if (_numberKeys.contains(key)) {
        if (value.trim().isEmpty) {
          changed.remove(key);
        } else {
          final parsed = num.tryParse(value.trim());
          if (parsed == null) {
            setState(() => _error = 'Enter a valid number for ' + key);
            return;
          }
          changed[key] = parsed;
        }
      } else if (value.trim().isNotEmpty) {
        changed[key] = value;
      } else {
        changed.remove(key);
      }
    }
    for (final key in _boolKeys) {
      changed[key] = _switchValues[key] ?? false;
    }
    for (final entry in _extraFields.entries) {
      if (_fieldKeys.contains(entry.key) ||
          _boolKeys.contains(entry.key) ||
          entry.key == 'id' ||
          entry.key == 'type') {
        continue;
      }
      changed[entry.key] = entry.value;
    }
    if (_type == 'repeat_click' || (_type == 'tap' && _tapMode == 'repeat')) {
      if (_text(changed['target']).trim().isEmpty &&
          !_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'Pick a target first');
        return;
      }
      final count = changed['count'];
      final duration = changed['duration_ms'];
      final interval = changed['interval_ms'];
      final offset = changed['random_offset'] ?? 0;
      if (count is! num || count < 1 || count > 100 ||
          duration is! num || duration < 40 || duration > 60000 ||
          interval is! num || interval < 20 || interval > 5000 ||
          offset is! num || offset < 0 || offset > 300) {
        setState(() => _error = 'Check click count (1–100), duration (40–60000 ms), interval (20–5000 ms) and offset (0–300 px)');
        return;
      }
    }
    if (_type == 'area_click' || _type == 'random_tap' || (_type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area'))) {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) ||
          (changed['x2'] as num) <= (changed['x'] as num) ||
          (changed['y2'] as num) <= (changed['y'] as num)) {
        setState(() => _error = 'Select a valid rectangle with right > left and bottom > top');
        return;
      }
      if (_type == 'area_click' || (_type == 'tap' && _tapMode == 'area')) {
        final count = changed['count'];
        final duration = changed['duration_ms'];
        final interval = changed['interval_ms'];
        final offset = changed['random_offset'] ?? 0;
        if (count is! num || count < 1 || count > 100 ||
            duration is! num || duration < 40 || duration > 60000 ||
            interval is! num || interval < 20 || interval > 5000 ||
            offset is! num || offset < 0 || offset > 300) {
          setState(() => _error = 'Check area tap count (1–100), duration (40–60000 ms), interval (20–5000 ms) and offset (0–300 px)');
          return;
        }
      }
    }
    if (_type == 'tap') {
      final hasPickedTarget = switch (_tapMode) {
        'image' => _text(changed['image_uri']).trim().isNotEmpty,
        'color' => _text(changed['color']).trim().isNotEmpty,
        'area' || 'random_area' => _hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']),
        _ => _text(changed['target']).trim().isNotEmpty ||
            _hasCoordinates(changed, const <String>['x', 'y']),
      };
      if (!hasPickedTarget) {
        setState(() => _error = _tapMode == 'image'
            ? 'Pick an image first'
            : _tapMode == 'color'
                ? 'Pick a colour first'
                : _tapMode == 'text'
                    ? 'Choose the screen text to tap'
                    : _tapMode == 'area' || _tapMode == 'random_area'
                        ? 'Pick an area first'
                        : 'Pick a target first');
        return;
      }
    }
    if (_type == 'swipe') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) &&
          (changed['points'] is! List || (changed['points'] as List).length < 2)) {
        setState(() => _error = 'Pick a swipe path');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 400) < 100) {
        setState(() => _error = 'Swipe duration must be at least 100 ms');
        return;
      }
    }
    if (_type == 'paste_text_group' || _type == 'paste_text_group_all') {
      final target = _text(changed['target']).trim();
      if (target.isEmpty) {
        setState(() => _error = 'Choose a saved text group first');
        return;
      }
      final mode = _text(changed['jump_mode'], 'sequential').trim().toLowerCase();
      changed['jump_mode'] = const <String>{
        'sequential', 'random', 'jump1', 'jump2',
      }.contains(mode) ? mode : 'sequential';
      changed.remove('cursor_variable');
      changed.remove('sequential');
      changed.remove('jump_enabled');
      changed.remove('jump_count');
      changed.remove('random_selection');
    }
    if (_aiScreenTypes.contains(_type)) {
      if (_text(changed['ai_prompt']).trim().isEmpty) {
        setState(() => _error = 'Describe what AI should look for');
        return;
      }
      if (changed['allow_ai_screen_upload'] != true) {
        setState(() => _error = 'Allow screen sharing for this AI step before saving');
        return;
      }
      if (_type == 'ai_read_value' && _text(changed['var_name']).trim().isEmpty) {
        setState(() => _error = 'Choose a variable to store the value');
        return;
      }
    }
    if (_type == 'send_broadcast' && changed['allow_broadcast'] != true) {
      setState(() => _error = 'Enable broadcast consent before saving this action');
      return;
    }
    if (_type == 'intent_uri' && changed['allow_intent_uri'] != true) {
      setState(() => _error = 'Review and approve this Intent URI before saving');
      return;
    }
    if ((_type == 'request_get' || _type == 'online_recognition') && changed['allow_network'] != true) {
      setState(() => _error = 'Enable network consent before saving this action');
      return;
    }
    if (_type == 'microtask') {
      final steps = changed['microtask_steps'];
      if (steps is! List || steps.isEmpty) {
        setState(() => _error = 'Add at least one action to this group');
        return;
      }
    }
    if (_type == 'conditional_branch_group') {
      final branches = changed['branches'];
      if (branches is! List || branches.isEmpty) {
        setState(() => _error = 'Add at least one condition');
        return;
      }
      for (final branch in branches.whereType<Map>()) {
        if (_text(branch['target']).trim().isEmpty) {
          setState(() => _error = 'Pick or enter a condition target');
          return;
        }
        if (branch['actions'] is! List || (branch['actions'] as List).isEmpty) {
          setState(() => _error = 'Add at least one action to each condition');
          return;
        }
      }
    }
    if (_type == 'tap') {
      changed['tap_mode'] = _tapMode;
      changed['type'] = MilaActionEditorModel.executionType(_type, _tapMode);
    }
    widget.onSaved(changed);
  }

  Widget _sequenceEditor(String key, String title) {
    return _NestedActionSequenceEditor(
      key: ValueKey<String>('sequence-' + _text(_step['id']) + '-' + key),
      title: title,
      taskId: widget.taskId,
      catalog: widget.catalog,
      recognitionAssets: _recognitionAssets,
      recognitionGroups: _recognitionGroups,
      initial: _mapList(_step[key]),
      defaultValues: _defaultValuesForNested,
      labelFor: _label,
      iconFor: _actionIconForEditor,
      onChanged: (updated) {
        setState(() {
          _step[key] = updated;
          _controllers[key]?.text = _pretty(updated);
        });
      },
    );
  }

  Widget _branchEditor() {
    return _NestedBranchEditor(
      key: ValueKey<String>('branches-' + _text(_step['id'])),
      taskId: widget.taskId,
      catalog: widget.catalog,
      recognitionAssets: _recognitionAssets,
      recognitionGroups: _recognitionGroups,
      initial: _mapList(_step['branches']),
      defaultValues: _defaultValuesForNested,
      labelFor: _label,
      iconFor: _actionIconForEditor,
      onChanged: (branches) {
        setState(() {
          _step['branches'] = branches;
          _controllers['branches']?.text = _pretty(branches);
        });
      },
    );
  }

  Map<String, dynamic> _defaultValuesForNested(String type) {
    switch (type) {
      case 'tap':
        return <String, dynamic>{'duration_ms': 65};
      case 'double_tap':
        return <String, dynamic>{'duration_ms': 45};
      case 'long_press':
        return <String, dynamic>{'duration_ms': 600};
      case 'swipe':
        return <String, dynamic>{'duration_ms': 400};
      case 'repeat_click':
        return <String, dynamic>{'count': 3, 'duration_ms': 45, 'interval_ms': 90};
      default:
        return <String, dynamic>{};
    }
  }

  IconData _actionIconForEditor(String type) {
    if (type.contains('tap') || type.contains('click') || type.contains('press')) {
      return Icons.touch_app_rounded;
    }
    if (type.contains('swipe') || type.contains('scroll')) return Icons.swipe_rounded;
    if (type.contains('text') || type.contains('paste') || type.contains('input')) {
      return Icons.text_fields_rounded;
    }
    if (type.contains('image') || type.contains('color') || type.contains('ocr')) {
      return Icons.center_focus_strong_rounded;
    }
    if (type.contains('wait') || type.contains('time')) return Icons.timer_outlined;
    if (type.contains('jump') || type.contains('loop') || type.startsWith('if_')) {
      return Icons.alt_route_rounded;
    }
    return Icons.bolt_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final variableActions = const <String>{
      'set_variable',
      'math_variable',
      'text_variable',
      'random_number',
      'set_variables',
    }.contains(_type);
    final needsPicker = !_aiScreenTypes.contains(_type) &&
        (_type.contains('tap') || _type.contains('click') ||
            _type.contains('press') || _type.contains('swipe') ||
            _type.contains('drag') || _type.contains('scroll') ||
            _type.contains('image') || (_type == 'tap' && _tapMode == 'image') ||
            _type.contains('color') || (_type == 'tap' && _tapMode == 'color') ||
            _type.contains('ocr') || _type.contains('text') ||
            _type.contains('button') || _type.contains('node') ||
            _type == 'find_text' || _type == 'text_recognition');
    final hasSelectedPoint = _controllers['x']?.text.trim().isNotEmpty == true &&
        _controllers['y']?.text.trim().isNotEmpty == true;
    final hasSelectedArea = hasSelectedPoint &&
        _controllers['x2']?.text.trim().isNotEmpty == true &&
        _controllers['y2']?.text.trim().isNotEmpty == true;
    final tapAreaMode = _type == 'tap' && (_tapMode == 'area' || _tapMode == 'random_area');
    final selectedTargetLabel = _type == 'tap' && _tapMode == 'image'
        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'Pick an image')
        : _type == 'tap' && _tapMode == 'color'
            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'Pick a colour')
            : _type == 'tap' && _tapMode == 'text'
                ? (_controllers['target']?.text.trim().isNotEmpty == true ? _controllers['target']!.text : 'Pick text')
                : tapAreaMode
                    ? (hasSelectedArea ? 'Area selected' : 'Pick an area')
                    : _controllers['target']?.text.trim().isNotEmpty == true
                        ? _controllers['target']!.text
                        : _type == 'area_click' || _type == 'random_tap'
                            ? (hasSelectedArea ? 'Area selected' : 'Pick an area')
                            : _type == 'swipe' || _type == 'drag'
                                ? (hasSelectedArea ? 'Path selected' : 'Pick a path')
                                : hasSelectedPoint
                                    ? 'Screen target selected'
                                    : (_type.contains('image') || (_type == 'tap' && _tapMode == 'image'))
                                        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'No image selected')
                                        : (_type.contains('color') || (_type == 'tap' && _tapMode == 'color'))
                                            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'No colour selected')
                                            : 'Pick a target';
    final hasSelectedTarget = tapAreaMode || _type == 'area_click' || _type == 'random_tap'
        ? hasSelectedArea
        : hasSelectedPoint ||
            _controllers['target']?.text.trim().isNotEmpty == true ||
            _controllers['image_uri']?.text.trim().isNotEmpty == true ||
            _controllers['color']?.text.trim().isNotEmpty == true;

    final friendlyTiming = _friendlyTimingPreset();
    final friendlyMatch = _friendlyMatchPreset();
    final friendlyCount = _friendlyTapCountPreset();
    final friendlyScanRate = _friendlyScanRatePreset();
    final friendlyUiChangeScope = _friendlyUiChangeScope();
    final imageUri = _controllers['image_uri']?.text.trim() ?? '';
    final colorValue = _controllers['color']?.text.trim() ?? '';
    final hasColorSample = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colorValue);
    final selectedColor = hasColorSample
        ? Color(int.parse('FF' + colorValue.substring(1), radix: 16))
        : null;
    final isTextMatch = const <String>{
      'if_text', 'tap_text', 'wait_text', 'if_ocr_text',
      'tap_ocr_text', 'find_text', 'text_recognition',
    }.contains(_type) || (_type == 'tap' && (_tapMode == 'text' || _tapMode == 'text_control'));
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
              if (_aiScreenTypes.contains(_type)) ...[
                M3ETextField(
                  key: const ValueKey<String>('ai-screen-prompt'),
                  controller: _controllers['ai_prompt'],
                  label: 'What should AI look for?',
                  placeholder: 'Describe the visible item or screen state',
                  leading: const Icon(Icons.auto_awesome_rounded),
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty
                            ? 'Custom search area selected'
                            : 'Search the full screen',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                    ),
                    M3EButton.outlined(
                      onPressed: _pickVisibleTarget,
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: Text(_step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty ? 'Change area' : 'Pick area'),
                    ),
                    if (_step['recognition_region'] is Map && (_step['recognition_region'] as Map).isNotEmpty)
                      M3EIconButton(
                        tooltip: 'Clear search area',
                        icon: const Icon(Icons.close_rounded),
                        variant: M3EIconButtonVariant.standard,
                        onPressed: () => setState(() {
                          _step.remove('recognition_region');
                          _controllers['recognition_region']?.text = '{}';
                        }),
                      ),
                  ],
                ),
                if (_type == 'ai_read_value') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['var_name']),
                ],
                if (_type == 'ai_find_tap' ||
                    _type == 'ai_find_double_tap' ||
                    _type == 'ai_find_long_press' ||
                    _type == 'ai_find_scroll_down' ||
                    _type == 'ai_find_scroll_up' ||
                    _type == 'ai_find_tap_all') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['expected_result']),
                ],
                if (_type == 'ai_find_tap' ||
                    _type == 'ai_find_double_tap' ||
                    _type == 'ai_find_long_press' ||
                    _type == 'ai_find_scroll_down' ||
                    _type == 'ai_find_scroll_up') ...[
                  const SizedBox(height: 10),
                  _aiMatchChoice(),
                ],
                if (_type == 'ai_wait_for' || _type == 'ai_wait_until_gone') ...[
                  const SizedBox(height: 10),
                  ..._fields(const <String>['timeout_ms']),
                ],
                const SizedBox(height: 8),
                M3ECard(
                  variant: M3ECardVariant.filled,
                  expanded: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        Icons.screen_share_outlined,
                        color: Theme.of(context).colorScheme.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Share screen with AI',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      M3ESwitch(
                        value: _switchValues['allow_ai_screen_upload'] ?? false,
                        semanticLabel: 'Allow screen sharing for this step',
                        onChanged: (value) => setState(() => _switchValues['allow_ai_screen_upload'] = value),
                      ),
                    ],
                  ),
                ),
              ],
              if (_type == 'tap') ...[
                _tapModeSelector(),
                if (MilaActionEditorModel.needsDuration(_tapMode)) ...[
                  const SizedBox(height: 8),
                  _tapDurationControl(),
                ],
              ],
              if (_type == 'tap' && _tapMode == 'image') ...[
                const SizedBox(height: 10),
                _imageTapMatchSelector(),
              ],
              if (needsPicker) ...[
                M3ECard(
                  variant: hasSelectedTarget ? M3ECardVariant.filled : M3ECardVariant.outlined,
                  expanded: true,
                  padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
                  child: Row(children: [
                    Icon((_type.contains('image') || (_type == 'tap' && _tapMode == 'image'))
                      ? Icons.image_outlined
                      : (_type.contains('color') || (_type == 'tap' && _tapMode == 'color'))
                        ? Icons.palette_outlined
                        : _type.contains('text') || _type.contains('ocr') ? Icons.text_fields_rounded : Icons.touch_app_rounded,
                      color: Theme.of(context).colorScheme.primary, size: 21),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      Text(selectedTargetLabel, maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(hasSelectedTarget ? 'Target selected' : 'Choose a live screen target',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ])),
                    FilledButton.icon(
                      onPressed: _pickVisibleTarget,
                      icon: const Icon(Icons.center_focus_strong_rounded),
                      label: Text(hasSelectedTarget ? 'Change' : 'Pick'),
                    ),
                    if (_type == 'tap' || _type == 'double_tap' || _type == 'long_press' ||
                        _type == 'repeat_click' || _type == 'multi_tap')
                      M3EIconButton(
                        tooltip: 'Pick exact point',
                        variant: M3EIconButtonVariant.standard,
                        onPressed: _pickPointTarget,
                        icon: const Icon(Icons.add_location_alt_rounded),
                      ),
                  ]),
                ),
              ],
              if (friendlyTiming != null) ...[
                const SizedBox(height: 12),
                friendlyTiming,
              ],
              if (friendlyMatch != null) ...[
                const SizedBox(height: 12),
                friendlyMatch,
              ],
              if (friendlyScanRate != null) ...[
                const SizedBox(height: 12),
                friendlyScanRate,
              ],
              if (friendlyUiChangeScope != null) ...[
                const SizedBox(height: 12),
                friendlyUiChangeScope,
              ],
              if (friendlyCount != null) ...[
                const SizedBox(height: 12),
                friendlyCount,
              ],
              if (_type == 'wait_ui_change') ...[
                ..._fields(const <String>['target_package', 'timeout_ms']),
              ],
              if (_type == 'wait_image' || _type == 'wait_image_gone') ...[
                ..._fields(const <String>['timeout_ms', 'recognition_precision']),
              ],
              if (_type == 'wait_color' || _type == 'wait_color_gone' ||
                  _type == 'wait_text_gone') ...[
                ..._fields(const <String>['timeout_ms', 'poll_ms']),
              ],
              if (isTextMatch) ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['target'], label: 'Text to find', placeholder: 'Visible text to match', leading: const Icon(Icons.text_fields_rounded), minLines: 1, maxLines: 3),
              ],
              if (_type == 'paste_text') ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['target'], label: 'Text to paste', placeholder: 'Text to insert', leading: const Icon(Icons.content_paste_rounded), minLines: 2, maxLines: 5),
              ],
              if (_type == 'set_text') ...[
                const SizedBox(height: 10),
                M3ETextField(controller: _controllers['value'], label: 'Text to enter', placeholder: 'Text to type into the selected field', leading: const Icon(Icons.text_fields_rounded), minLines: 2, maxLines: 5),
              ],
              if (_type == 'run_subtask') ...[
                OutlinedButton.icon(
                  onPressed: _chooseSubtask,
                  icon: const Icon(Icons.playlist_play_rounded),
                  label: const Text('Choose automation'),
                ),
                if (_controllers['task_name']?.text.trim().isNotEmpty == true)
                  M3EListItem(
                    headline: _controllers['task_name']!.text,
                    supportingText: 'Automation selected',
                    leading: const Icon(Icons.check_circle_rounded),
                  ),
              ],
              if (_type == 'jump') ...[
                const SizedBox(height: 8),
                _stepDestination('target', 'Jump to'),
              ],
              if (_type == 'jump_group') ...[
                const SizedBox(height: 8),
                _groupDestination(),
              ],
              if (_type == 'loop') ...[
                const SizedBox(height: 8),
                _friendlyLoopCountPreset(),
                ..._switches(const <String>['infinite']),
              ],
              if ((_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) && imageUri.startsWith('file:')) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.file(
                    File.fromUri(Uri.parse(imageUri)),
                    height: 108,
                    width: double.infinity,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox(
                      height: 72,
                      child: Center(child: Icon(Icons.broken_image_outlined)),
                    ),
                  ),
                ),
              ],
              if ((_type.contains('color') || (_type == 'tap' && _tapMode == 'color')) && selectedColor != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: selectedColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Text('Colour selected', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ],
              if (_type == 'microtask') ...[
                const SizedBox(height: 8),
                _sequenceEditor('microtask_steps', 'Actions in this group'),
              ],
              if (_type == 'loop') ...[
                const SizedBox(height: 8),
                _sequenceEditor('microtask_steps', 'Actions to repeat'),
              ],
              if (_type == 'conditional_branch_group') ...[
                const SizedBox(height: 8),
                _branchEditor(),
                _sequenceEditor('else_actions', 'Otherwise'),
              ],
              if (_type == 'paste_text_group' || _type == 'paste_text_group_all') ...[
                Row(
                  children: [
                    Expanded(child: M3EButton.outlined(onPressed: _chooseTextGroup, icon: const Icon(Icons.list_alt_rounded), child: const Text('Choose text list'))),
                    M3EIconButton(tooltip: 'Reset progress', onPressed: _resetTextGroupProgress, icon: const Icon(Icons.restart_alt_rounded), variant: M3EIconButtonVariant.standard),
                  ],
                ),
                const SizedBox(height: 8),
                _pasteModeSelector(),
                ..._switches(const <String>['skip_on_failure']),
              ],
              if (_type.contains('image') || _type.contains('color') ||
                  (_type == 'tap' && (_tapMode == 'image' || _tapMode == 'color'))) ...[
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_type.contains('image') || (_type == 'tap' && _tapMode == 'image')) ...[
                      OutlinedButton.icon(
                        onPressed: _pickImageTemplate,
                        icon: const Icon(Icons.image_outlined),
                        label: const Text('From device'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _pickImageSearchArea,
                        icon: const Icon(Icons.crop_free_rounded),
                        label: const Text('Search area'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _chooseRecognitionResource,
                      icon: const Icon(Icons.bookmark_outline_rounded),
                      label: const Text('Saved target'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveRecognitionResource,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save target'),
                    ),
                  ],
                ),
              ],
              if (variableActions) ...[
                ..._fields(const <String>['var_name', 'value']),
                ..._switches(const <String>['variable_persistent', 'use_variable_options']),
              ],
              if (_type == 'request_get' || _type == 'online_recognition')
                Row(children: [
                  const Expanded(child: Text('Allow this action to connect')),
                  M3ESwitch(value: _switchValues['allow_network'] ?? false, semanticLabel: 'Allow this action to connect',
                    onChanged: (value) => setState(() => _switchValues['allow_network'] = value)),
                ]),
              M3ECard(
                variant: M3ECardVariant.outlined,
                expanded: true,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                child: Material(color: Colors.transparent, child: ExpansionTile(tilePadding: EdgeInsets.zero, title: const Text('On success / failure'), children: [_stepOutcomeSettings()])),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
    );
    final screenHeight = MediaQuery.of(context).size.height;
    final editorMaxHeight = (screenHeight - 220).clamp(260.0, 560.0).toDouble();
    return M3ECard(
      variant: M3ECardVariant.filled,
      expanded: true,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: editorMaxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              fit: FlexFit.loose,
              child: SingleChildScrollView(
                key: const ValueKey<String>('action-editor-form-scroll'),
                controller: _formScrollController,
                child: form,
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Done'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


class _ActionTypePickerSheet extends StatefulWidget {
  const _ActionTypePickerSheet({
    required this.catalog,
    required this.labelFor,
    required this.iconFor,
    required this.searchFieldKey,
    required this.heightFactor,
    required this.title,
  });

  final List<Map<String, dynamic>> catalog;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final Key searchFieldKey;
  final double heightFactor;
  final String title;

  @override
  State<_ActionTypePickerSheet> createState() => _ActionTypePickerSheetState();
}

class _ActionTypePickerSheetState extends State<_ActionTypePickerSheet> {
  late final TextEditingController _search;
  String _category = 'Quick';

  static const Set<String> _tapVariants = <String>{
    'double_tap', 'long_press', 'repeat_click',
    'tap_button', 'tap_text', 'tap_ocr_text', 'tap_image', 'tap_color',
    'area_click', 'random_tap',
  };
  static const Set<String> _quick = <String>{
    'tap', 'swipe', 'wait', 'paste_text_group', 'set_text',
    'if_image', 'if_ocr_text', 'jump', 'loop', 'launch_app',
  };
  static const List<String> _categories = <String>[
    'Quick', 'Touch', 'Screen', 'Text', 'AI', 'Timing', 'Flow', 'Device', 'Apps', 'Values', 'All',
  ];

  @override
  void initState() {
    super.initState();
    _search = TextEditingController();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final filtered = widget.catalog.where((item) {
      final type = _text(item['type']);
      if (_tapVariants.contains(type)) return false;
      final label = _text(item['label']).toLowerCase();
      final category = _text(item['category']);
      final matches = query.isEmpty || label.contains(query) || type.toLowerCase().contains(query);
      if (!matches) return false;
      if (query.isNotEmpty || _category == 'All') return true;
      if (_category == 'Quick') return _quick.contains(type);
      return category.toLowerCase() == _category.toLowerCase();
    }).toList(growable: false);
    final scheme = Theme.of(context).colorScheme;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * widget.heightFactor,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(widget.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              M3ETextField(key: widget.searchFieldKey, controller: _search, onChanged: (_) => setState(() {}), textInputAction: TextInputAction.search, placeholder: 'Search actions', leading: const Icon(Icons.search_rounded), showClearButton: true),
              const SizedBox(height: 10),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final category = _categories[index];
                    return M3EChip(label: category, type: M3EChipType.filter, selected: _category == category, onPressed: () => setState(() => _category = category));
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: filtered.isEmpty
                    ? Center(child: Text(query.isEmpty ? 'No actions here' : 'No matching actions'))
                    : GridView.builder(
                        padding: const EdgeInsets.only(top: 2, bottom: 4),
                        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          childAspectRatio: 2.8,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final type = _text(item['type']);
                          return M3ECard(
                            variant: M3ECardVariant.filled,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            onPressed: () => Navigator.of(context).pop(type),
                            child: Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    color: scheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(widget.iconFor(type), color: scheme.onSecondaryContainer, size: 19),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    widget.labelFor(type),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Icon(Icons.add_rounded, size: 17, color: scheme.primary),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NestedActionSequenceEditor extends StatefulWidget {
  const _NestedActionSequenceEditor({
    super.key,
    required this.title,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.defaultValues,
    required this.labelFor,
    required this.iconFor,
    required this.onChanged,
  });

  final String title;
  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> initial;
  final Map<String, dynamic> Function(String type) defaultValues;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<_NestedActionSequenceEditor> createState() =>
      _NestedActionSequenceEditorState();
}

class _NestedActionSequenceEditorState
    extends State<_NestedActionSequenceEditor> {
  late List<Map<String, dynamic>> _steps;

  @override
  void initState() {
    super.initState();
    _steps = widget.initial.map(_copyMap).toList(growable: true);
  }

  @override
  void didUpdateWidget(covariant _NestedActionSequenceEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initial, widget.initial)) {
      _steps = widget.initial.map(_copyMap).toList(growable: true);
    }
  }

  void _emit() {
    widget.onChanged(_steps.map(_copyMap).toList(growable: false));
  }

  Future<String?> _chooseType() {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _ActionTypePickerSheet(
        catalog: widget.catalog,
        labelFor: widget.labelFor,
        iconFor: widget.iconFor,
        searchFieldKey: const ValueKey<String>('nested-action-library-search'),
        heightFactor: .68,
        title: 'Add action',
      ),
    );
  }

  void _add(String type) {
    final now = DateTime.now().microsecondsSinceEpoch;
    final next = <String, dynamic>{
      'id': 'nested-' + now.toString() + '-' + _steps.length.toString(),
      'type': type,
      'enabled': true,
      ...widget.defaultValues(type),
    };
    setState(() => _steps.add(next));
    _emit();
  }

  void _move(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _steps.length) return;
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= _steps.length) return;
    setState(() {
      final item = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, item);
    });
    _emit();
  }

  void _remove(int index) {
    if (index < 0 || index >= _steps.length) return;
    setState(() => _steps.removeAt(index));
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Text(
                  _steps.length.toString(),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
            if (_steps.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No actions',
                  style: TextStyle(color: scheme.onSurfaceVariant),
                  textAlign: TextAlign.center,
                ),
              )
            else
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: _steps.length,
                onReorder: _move,
                itemBuilder: (context, index) {
                  final step = _steps[index];
                  final id = _text(step['id'], 'nested-$index');
                  final type = _text(step['type'], 'tap');
                  return M3ECard(
                    key: ValueKey<String>('nested-' + id),
                    variant: M3ECardVariant.outlined,
                    expanded: true,
                    padding: EdgeInsets.zero,
                    child: Material(color: Colors.transparent, child: ExpansionTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: scheme.primaryContainer,
                        child: Text(
                          (index + 1).toString(),
                          style: TextStyle(
                            color: scheme.onPrimaryContainer,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      title: Row(
                        children: [
                          Icon(widget.iconFor(type), size: 17, color: scheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              widget.labelFor(type),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ReorderableDragStartListener(
                            index: index,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 5),
                              child: Icon(Icons.drag_indicator_rounded),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: 'Remove',
                            onPressed: () => _remove(index),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                        ],
                      ),
                      children: [
                        _ActionStepEditor(
                          key: ValueKey<String>(
                            'nested-editor-' + id + '-' + jsonEncode(step),
                          ),
                          taskId: widget.taskId,
                          catalog: widget.catalog,
                          recognitionAssets: widget.recognitionAssets,
                          recognitionGroups: widget.recognitionGroups,
                          availableSteps: _steps,
                          initial: _copyMap(step),
                          initialType: type,
                          onSaved: (updated) {
                            setState(() => _steps[index] = _copyMap(updated));
                            _emit();
                          },
                        ),
                      ],
                    )),
                  );
                },
              ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              onPressed: () async {
                final type = await _chooseType();
                if (type != null && mounted) _add(type);
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add action'),
            ),
          ],
        ),
      ),
    );
  }
}


class _NestedBranchEditor extends StatefulWidget {
  const _NestedBranchEditor({
    super.key,
    required this.taskId,
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.defaultValues,
    required this.labelFor,
    required this.iconFor,
    required this.onChanged,
  });

  final String taskId;
  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final List<Map<String, dynamic>> initial;
  final Map<String, dynamic> Function(String type) defaultValues;
  final String Function(String type) labelFor;
  final IconData Function(String type) iconFor;
  final ValueChanged<List<Map<String, dynamic>>> onChanged;

  @override
  State<_NestedBranchEditor> createState() => _NestedBranchEditorState();
}

class _NestedBranchEditorState extends State<_NestedBranchEditor> {
  late List<Map<String, dynamic>> _branches;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

  @override
  void initState() {
    super.initState();
    _branches = widget.initial.map(_copyMap).toList(growable: true);
  }

  @override
  void didUpdateWidget(covariant _NestedBranchEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.initial, widget.initial)) {
      _branches = widget.initial.map(_copyMap).toList(growable: true);
    }
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(_branches.map(_copyMap).toList(growable: false));
  }

  void _addBranch() {
    final next = <String, dynamic>{
      'id': 'condition-' + DateTime.now().microsecondsSinceEpoch.toString(),
      'label': 'Condition ' + (_branches.length + 1).toString(),
      'condition': '',
      'type': 'text',
      'target': '',
      'actions': <dynamic>[],
    };
    setState(() => _branches.add(next));
    _emit();
  }

  void _removeBranch(int index) {
    if (index < 0 || index >= _branches.length) return;
    setState(() => _branches.removeAt(index));
    _emit();
  }

  Future<void> _pickTarget(int index) async {
    if (index < 0 || index >= _branches.length) return;
    final branch = _branches[index];
    final type = _text(branch['type'], 'text');
    final completer = Completer<String?>();
    await _selectionSubscription?.cancel();
    _selectionSubscription = MilaNative.selections.listen((event) {
      final name = _text(event['event']);
      if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
        completer.complete(
          _text(event['node_text']).trim().isNotEmpty
              ? _text(event['node_text'])
              : _text(event['node_label']),
        );
      } else if (name == 'com.mila.agent.SCREEN_TEXT_PICKED') {
        completer.complete(_text(event['text']));
      } else if (name == 'com.mila.agent.SCREEN_IMAGE_PICKED') {
        completer.complete(_text(event['image_uri']));
      } else if (name == 'com.mila.agent.SCREEN_COLOR_PICKED') {
        completer.complete(_text(event['color']));
      } else if (name == 'com.mila.agent.SCREEN_PICK_FAILED') {
        completer.completeError(StateError(_text(event['message'], 'Pick failed')));
      }
    });
    try {
      if (type == 'button') {
        await MilaNative.pickAccessibilityNode();
      } else if (type == 'text' || type == 'image' || type == 'color') {
        await MilaNative.pickScreenArea(
          purpose: type,
          title: type == 'text'
              ? 'Pick text'
              : type == 'image'
                  ? 'Pick image'
                  : 'Pick colour',
        );
      } else {
        return;
      }
      final target = await completer.future.timeout(const Duration(minutes: 2));
      if (target == null || target.trim().isEmpty || !mounted) return;
      setState(() {
        _branches[index]['target'] = target.trim();
        _branches[index]['condition'] = target.trim();
        if (type == 'image') _branches[index]['image_uri'] = target.trim();
        if (type == 'color') _branches[index]['color'] = target.trim();
      });
      _emit();
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not pick this condition: $error');
    } finally {
      await _selectionSubscription?.cancel();
      _selectionSubscription = null;
    }
  }

  void _updateBranch(int index, String key, dynamic value) {
    if (index < 0 || index >= _branches.length) return;
    setState(() {
      _branches[index][key] = value;
      if (key == 'target') _branches[index]['condition'] = value;
    });
    _emit();
  }

  Color? _branchColor(String value) {
    final hex = value.trim().replaceFirst('#', '');
    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(hex)) return null;
    return Color(int.parse('FF' + hex, radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: M3ECard(
        variant: M3ECardVariant.filled,
        expanded: true,
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('Conditions', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
                Text(
                  _branches.length.toString(),
                  style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12),
                ),
              ],
            ),
            if (_branches.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'No conditions',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
              ),
            for (var index = 0; index < _branches.length; index++)
              M3ECard(
                key: ValueKey<String>(_text(_branches[index]['id'], 'condition-$index')),
                variant: M3ECardVariant.outlined,
                expanded: true,
                padding: EdgeInsets.zero,
                child: Material(color: Colors.transparent, child: ExpansionTile(
                  leading: CircleAvatar(
                    radius: 15,
                    backgroundColor: scheme.tertiaryContainer,
                    child: Text(
                      (index + 1).toString(),
                      style: TextStyle(
                        color: scheme.onTertiaryContainer,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  title: Text(
                    _text(_branches[index]['label'], 'Condition ' + (index + 1).toString()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    _text(_branches[index]['type']) == 'image'
                        ? (_text(_branches[index]['image_uri']).isEmpty
                            ? 'Pick an image'
                            : 'Image selected')
                        : _text(_branches[index]['type']) == 'color'
                            ? (_branchColor(_text(_branches[index]['color'])) == null
                                ? 'Pick a colour'
                                : 'Colour selected')
                            : _text(_branches[index]['target'], 'Choose what to check'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove condition',
                    onPressed: () => _removeBranch(index),
                    icon: const Icon(Icons.close_rounded),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<String>(
                            initialValue: const <String>[
                                      'text', 'button', 'image', 'color', 'app',
                                    ].contains(_text(_branches[index]['type']))
                                ? _text(_branches[index]['type'])
                                : 'text',
                            decoration: const InputDecoration(labelText: 'When'),
                            items: const [
                              DropdownMenuItem(value: 'text', child: Text('Text appears')),
                              DropdownMenuItem(value: 'button', child: Text('Button appears')),
                              DropdownMenuItem(value: 'image', child: Text('Image appears')),
                              DropdownMenuItem(value: 'color', child: Text('Colour appears')),
                              DropdownMenuItem(value: 'app', child: Text('App is open')),
                            ],
                            onChanged: (value) {
                              if (value != null) _updateBranch(index, 'type', value);
                            },
                          ),
                          const SizedBox(height: 8),
                          if (_text(_branches[index]['type']) == 'image')
                            M3EListItem(
                              leading: _text(_branches[index]['image_uri']).startsWith('file:')
                                  ? ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: Image.file(
                                        File.fromUri(Uri.parse(_text(_branches[index]['image_uri']))),
                                        width: 42,
                                        height: 42,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined),
                                      ),
                                    )
                                  : const Icon(Icons.image_outlined),
                              headline: _text(_branches[index]['image_uri']).isEmpty
                                  ? 'No image selected'
                                  : 'Image selected',
                            )
                          else if (_text(_branches[index]['type']) == 'color')
                            M3EListItem(
                              leading: Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  color: _branchColor(_text(_branches[index]['color'])) ??
                                      scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: scheme.outlineVariant),
                                ),
                              ),
                              headline: _branchColor(_text(_branches[index]['color'])) == null
                                  ? 'No colour selected'
                                  : 'Colour selected',
                            )
                          else
                            TextFormField(
                              key: ValueKey<String>(
                                'branch-target-$index-' + _text(_branches[index]['target']),
                              ),
                              initialValue: _text(_branches[index]['target']),
                              onChanged: (value) => _updateBranch(index, 'target', value),
                              decoration: InputDecoration(
                                labelText: _text(_branches[index]['type']) == 'app'
                                    ? 'App package or name'
                                    : 'What to look for',
                              ),
                            ),
                          if (_text(_branches[index]['type']) != 'app') ...[
                            const SizedBox(height: 6),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedButton.icon(
                                onPressed: () => _pickTarget(index),
                                icon: const Icon(Icons.center_focus_strong_rounded),
                                label: const Text('Pick'),
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          _NestedActionSequenceEditor(
                            key: ValueKey<String>(
                              'branch-actions-' + _text(_branches[index]['id'], index.toString()),
                            ),
                            title: 'Then',
                            taskId: widget.taskId,
                            catalog: widget.catalog,
                            recognitionAssets: widget.recognitionAssets,
                            recognitionGroups: widget.recognitionGroups,
                            initial: _mapList(_branches[index]['actions']),
                            defaultValues: widget.defaultValues,
                            labelFor: widget.labelFor,
                            iconFor: widget.iconFor,
                            onChanged: (actions) {
                              setState(() => _branches[index]['actions'] = actions);
                              _emit();
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                )),
              ),
            OutlinedButton.icon(
              onPressed: _addBranch,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add condition'),
            ),
          ],
        ),
      ),
    );
  }
}

class _TriggerEditorDialog extends StatefulWidget {
  const _TriggerEditorDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_TriggerEditorDialog> createState() => _TriggerEditorDialogState();
}

class _TriggerEditorDialogState extends State<_TriggerEditorDialog> {
  late String _mode;
  late TextEditingController _hour;
  late TextEditingController _minute;
  late TextEditingController _days;
  late TextEditingController _interval;
  late TextEditingController _package;
  late TextEditingController _title;
  late TextEditingController _body;
  late TextEditingController _date;
  bool _queueUnlock = true;
  bool _enabled = true;

  @override
  void initState() {
    super.initState();
    final item = widget.initial ?? <String, dynamic>{};
    _mode = _text(item['mode'], 'daily');
    _hour = TextEditingController(text: _text(item['hour'], '9'));
    _minute = TextEditingController(text: _text(item['minute'], '0'));
    _days = TextEditingController(text: _mapList(item['days']).map((e) => _text(e)).join(','));
    _interval = TextEditingController(text: (_int(item['interval_ms'], 3600000) ~/ 60000).toString());
    _package = TextEditingController(text: _text(item['package']));
    _title = TextEditingController(text: _text(item['title_contains']));
    _body = TextEditingController(text: _text(item['body_contains']));
    _date = TextEditingController(text: _text(item['at']));
    _queueUnlock = _bool(item['run_after_unlock'], true);
    _enabled = _bool(item['enabled'], true);
  }

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    _days.dispose();
    _interval.dispose();
    _package.dispose();
    _title.dispose();
    _body.dispose();
    _date.dispose();
    super.dispose();
  }

  void _save() {
    final value = <String, dynamic>{
      'mode': _mode,
      'enabled': _enabled,
      'run_after_unlock': _queueUnlock,
    };
    if (_mode == 'daily' || _mode == 'weekly') {
      value['hour'] = _int(_hour.text, 9).clamp(0, 23);
      value['minute'] = _int(_minute.text, 0).clamp(0, 59);
      if (_mode == 'weekly') {
        value['days'] = _days.text.split(',').map((e) => int.tryParse(e.trim())).whereType<int>().where((e) => e >= 1 && e <= 7).toSet().toList();
      }
    } else if (_mode == 'interval') {
      value['interval_ms'] = _int(_interval.text, 60).clamp(1, 10080) * 60000;
      value['start_at'] = widget.initial?['start_at'] ?? DateTime.now().millisecondsSinceEpoch;
    } else if (_mode == 'app') {
      value['package'] = _package.text.trim();
    } else if (_mode == 'notification') {
      value['package'] = _package.text.trim();
      value['title_contains'] = _title.text.trim();
      value['body_contains'] = _body.text.trim();
    } else if (_mode == 'once') {
      final parsed = DateTime.tryParse(_date.text.trim());
      if (parsed == null) {
        _showMessage(context, 'Enter a valid one-time date in ISO format');
        return;
      }
      value['at'] = parsed.millisecondsSinceEpoch;
    }
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add trigger' : 'Edit trigger'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: _mode,
                items: const [
                  DropdownMenuItem(value: 'daily', child: Text('Daily at a time')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly at a time')),
                  DropdownMenuItem(value: 'once', child: Text('One-time date and time')),
                  DropdownMenuItem(value: 'interval', child: Text('Repeat every N minutes')),
                  DropdownMenuItem(value: 'app', child: Text('When an app opens')),
                  DropdownMenuItem(value: 'notification', child: Text('When a notification arrives')),
                ],
                onChanged: (value) => setState(() => _mode = value ?? _mode),
                decoration: const InputDecoration(labelText: 'Trigger type'),
              ),
              const SizedBox(height: 10),
              if (_mode == 'daily' || _mode == 'weekly') ...[
                _simpleField('Hour · 0–23', _hour, number: true),
                _simpleField('Minute · 0–59', _minute, number: true),
                if (_mode == 'weekly') _simpleField('Days · 1=Sun to 7=Sat · comma separated', _days),
              ],
              if (_mode == 'interval') _simpleField('Interval · minutes', _interval, number: true),
              if (_mode == 'app') _simpleField('App package', _package),
              if (_mode == 'notification') ...[
                _simpleField('Source package · optional', _package),
                _simpleField('Notification title contains', _title),
                _simpleField('Notification text contains', _body),
              ],
              if (_mode == 'once') _simpleField('Date and time · ISO format', _date),
              M3EListItem(
                headline: 'Queue until the phone is unlocked',
                supportingText: 'Hold this trigger until the device is unlocked.',
                trailing: M3ESwitch(
                  value: _queueUnlock,
                  semanticLabel: 'Queue until the phone is unlocked',
                  onChanged: (value) => setState(() => _queueUnlock = value),
                ),
              ),
              M3EListItem(
                headline: 'Trigger enabled',
                trailing: M3ESwitch(
                  value: _enabled,
                  semanticLabel: 'Trigger enabled',
                  onChanged: (value) => setState(() => _enabled = value),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save trigger')),
      ],
    );
  }

  Widget _simpleField(String label, TextEditingController controller, {bool number = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: TextField(
        controller: controller,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
      ),
    );
  }
}

class _FlutterToolScreen extends StatefulWidget {
  const _FlutterToolScreen({
    required this.route,
    this.initialSharedContent,
    this.initialCmmbkUri,
  });

  final String route;
  final String? initialSharedContent;
  final String? initialCmmbkUri;

  @override
  State<_FlutterToolScreen> createState() => _FlutterToolScreenState();
}

class _FlutterToolScreenState extends State<_FlutterToolScreen> {
  bool _loading = true;
  Map<String, dynamic> _data = <String, dynamic>{};
  final TextEditingController _backup = TextEditingController();
  final TextEditingController _sharedTask = TextEditingController();
  final TextEditingController _sharePassword = TextEditingController();
  final TextEditingController _remoteEndpoint = TextEditingController();
  final TextEditingController _remoteToken = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.initialSharedContent != null) {
      _sharedTask.text = widget.initialSharedContent!;
    }
    _load();
    if (widget.initialCmmbkUri != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _importIncomingCmmbk(widget.initialCmmbkUri!));
    }
  }

  @override
  void dispose() {
    _backup.dispose();
    _sharedTask.dispose();
    _sharePassword.dispose();
    _remoteEndpoint.dispose();
    _remoteToken.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (mounted) setState(() => _loading = true);
    try {
      final data = await MilaNative.dashboard();
      if (mounted) setState(() {
        _data = data;
        _remoteEndpoint.text = _text(data['remoteRecognitionEndpoint']);
      });
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not load Mila data');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _variables => _mapList(_data['variables']);
  List<Map<String, dynamic>> get _textGroups => _mapList(_data['textGroups']);
  List<Map<String, dynamic>> get _assets => _mapList(_data['recognitionAssets']);
  List<Map<String, dynamic>> get _tasks => _mapList(_data['tasks']);
  List<String> get _folders => (_data['folders'] is List ? _data['folders'] as List : <dynamic>[])
      .map((e) => _text(e)).toList();

  String get _title {
    switch (widget.route) {
      case 'variables': return 'Variables';
      case 'textGroups': return 'Text groups';
      case 'recognitionLibrary': return 'Recognition library';
      case 'foldersAndSchedules': return 'Folders and schedules';
      case 'dailyTasks': return 'Daily checklist';
      case 'backup': return 'Backup and import';
      case 'settings': return 'Settings';
      case 'permissions': return 'Android permissions';
      default: return 'Mila tools';
    }
  }

  Future<void> _editVariable([Map<String, dynamic>? variable]) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _VariableDialog(initial: variable),
    );
    if (result == null) return;
    await MilaNative.saveVariable(result);
    await _load();
  }

  Future<void> _editTextGroup([Map<String, dynamic>? group]) async {
    final name = TextEditingController(text: _text(group?['name'], 'My text group'));
    final items = TextEditingController(
      text: group?['items'] is List
          ? (group!['items'] as List).map((value) => _text(value)).join('\n')
          : '',
    );

    Future<void> importItems() async {
      try {
        final picked = await MilaNative.pickTextListFile();
        if (picked == null || !mounted) return;
        final incoming = TextListCodec.decode(
          fileName: _text(picked['fileName'], 'items.txt'),
          content: _text(picked['content']),
        );
        final existing = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        final combined = <String>[...existing, ...incoming];
        items.text = combined.join('\n');
        _showMessage(context, 'Imported ${incoming.length} items · ${combined.length} total');
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not import text list: ${error.toString()}');
        }
      }
    }

    Future<void> exportItems(String format) async {
      try {
        final values = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        final contents = TextListCodec.encode(values, format: format);
        final safeName = name.text.trim().isEmpty
            ? 'mila-text-list'
            : name.text.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-');
        await MilaNative.exportTextListFile('$safeName.$format', contents);
        if (mounted) _showMessage(context, 'Text list exported as .$format');
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not export text list: ${error.toString()}');
        }
      }
    }

    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(group == null ? 'Create text group' : 'Edit text group'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'Group name'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: items,
                  minLines: 5,
                  maxLines: 10,
                  onChanged: (_) {},
                  decoration: const InputDecoration(
                    labelText: 'One reusable text item per line',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: items,
                  builder: (context, value, _) => Text(
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} text entries',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    OutlinedButton.icon(
                      onPressed: importItems,
                      icon: const Icon(Icons.file_open_rounded, size: 17),
                      label: const Text('Import file'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => exportItems('txt'),
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('TXT'),
                    ),
                    OutlinedButton(
                      onPressed: () => exportItems('csv'),
                      child: const Text('CSV'),
                    ),
                    OutlinedButton(
                      onPressed: () => exportItems('json'),
                      child: const Text('JSON'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (save == true && name.text.trim().isNotEmpty) {
      try {
        final values = items.text
            .split('\n')
            .map((value) => value.trim())
            .where((value) => value.isNotEmpty)
            .toList();
        if (values.isEmpty) {
          _showMessage(context, 'Add at least one text line');
        } else {
          await MilaNative.saveTextGroup(name.text.trim(), values);
          await _load();
        }
      } catch (error) {
        if (mounted) {
          _showMessage(context, 'Could not save text group: ${error.toString()}');
        }
      }
    }
    name.dispose();
    items.dispose();
  }

  Future<void> _editAsset([Map<String, dynamic>? asset]) async {
    final groups = (_data['assetGroups'] is List ? _data['assetGroups'] as List : <dynamic>['Default'])
        .map((e) => _text(e)).toList();
    final name = TextEditingController(text: _text(asset?['name']));
    final value = TextEditingController(text: _text(asset?['value']));
    String kind = _text(asset?['kind'], 'button');
    String group = _text(asset?['asset_group'], 'Default');
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(asset == null ? 'Add recognition resource' : 'Edit recognition resource'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(controller: name, decoration: const InputDecoration(labelText: 'Resource name')),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: kind,
                    items: const [
                      DropdownMenuItem(value: 'button', child: Text('Button / accessibility selector')),
                      DropdownMenuItem(value: 'text', child: Text('Text')),
                      DropdownMenuItem(value: 'color', child: Text('Color')),
                      DropdownMenuItem(value: 'image', child: Text('Image template URI')),
                    ],
                    onChanged: (v) => setDialogState(() => kind = v ?? kind),
                    decoration: const InputDecoration(labelText: 'Resource type'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: value,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(labelText: 'Value / URI / selector', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    value: groups.contains(group) ? group : groups.first,
                    items: groups.map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                    onChanged: (v) => setDialogState(() => group = v ?? group),
                    decoration: const InputDecoration(labelText: 'Group'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (saved == true && name.text.trim().isNotEmpty && value.text.trim().isNotEmpty) {
      await MilaNative.saveRecognitionAsset(name.text.trim(), kind, value.text.trim(), group);
      await _load();
    }
    name.dispose();
    value.dispose();
  }

  Future<void> _newAssetGroup() async {
    final name = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create recognition group'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Group name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveAssetGroup(name.text.trim());
      await _load();
    }
    name.dispose();
  }

  Future<void> _editFolder() async {
    final name = TextEditingController();
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Create folder'),
        content: TextField(controller: name, decoration: const InputDecoration(labelText: 'Folder name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Create')),
        ],
      ),
    );
    if (result == true && name.text.trim().isNotEmpty) {
      await MilaNative.saveFolder(name.text.trim());
      await _load();
    }
    name.dispose();
  }

  Future<void> _backupExport() async {
    try {
      final content = await MilaNative.exportBackup();
      await Clipboard.setData(ClipboardData(text: content));
      if (mounted) {
        _backup.text = content;
        _showMessage(context, 'Backup JSON copied to clipboard');
      }
    } catch (_) {
      _showMessage(context, 'Could not export backup');
    }
  }

  Future<void> _backupImport() async {
    try {
      final decoded = jsonDecode(_backup.text);
      if (decoded is! Map<String, dynamic>) throw const FormatException('Backup root must be an object');
      final confirm = await _confirm(context, 'Replace current Mila data?', 'The backup restores tasks, variables, history, templates and settings');
      if (!confirm) return;
      await MilaNative.importBackup(decoded);
      await _load();
      _showMessage(context, 'Backup imported');
    } catch (error) {
      _showMessage(context, 'Import failed: ' + error.toString());
    }
  }

  Future<void> _importSharedTask() async {
    if (_sharedTask.text.trim().isEmpty) {
      _showMessage(context, 'Paste an encrypted Mila task first');
      return;
    }
    try {
      final preview = await MilaNative.previewSharedTask(_sharedTask.text.trim(), _sharePassword.text);
      final task = Map<String, dynamic>.from(preview['task'] as Map);
      final assets = _mapList(preview['recognitionAssets']);
      final groups = preview['assetGroups'] is List
          ? (preview['assetGroups'] as List).map((e) => _text(e)).toList()
          : <String>[];
      final accepted = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Review shared automation'),
          content: Text(
            'Task: ' + _text(task['name']) + '\nActions: ' + _mapList(task['steps']).length.toString()
            + '\nExternal actions requiring approval: ' + _text(preview['disabledExternalActions'], '0')
            + '\nRecognition resources: ' + assets.length.toString()
            + '\n\nThe imported task will be disabled until you review it.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Import safely')),
          ],
        ),
      );
      if (accepted != true) return;
      await MilaNative.importSharedTask(task, assets, groups);
      _sharedTask.clear();
      _sharePassword.clear();
      await _load();
      _showMessage(context, 'Shared automation imported disabled for review');
    } catch (error) {
      _showMessage(context, 'Shared task import failed: ' + error.toString());
    }
  }

  Future<void> _reviewCmmbkReport(Map<String, dynamic> report) async {
    final source = Map<String, dynamic>.from(report['sourceCounts'] as Map? ?? <String, dynamic>{});
    final converted = Map<String, dynamic>.from(report['conversionCounts'] as Map? ?? <String, dynamic>{});
    final warnings = report['warnings'] is List ? (report['warnings'] as List).map((e) => _text(e)).toList() : <String>[];
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Review reference archive'),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tasks found: ' + _text(report['taskCount'], '0')),
                Text('Source actions: ' + _text(source['actions'], '0')),
                Text('Converted actions: ' + _text(converted['converted_actions'], '0')),
                Text('Preserved unsupported actions: ' + _text(converted['preserved_unsupported_actions'], '0')),
                Text('Embedded image assets: ' + _text(converted['embedded_image_assets'], '0')),
                const SizedBox(height: 8),
                const Text('Imported tasks stay disabled until reviewed.'),
                if (warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text('Warnings', style: TextStyle(fontWeight: FontWeight.w800)),
                  ...warnings.take(20).map((warning) => Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('• ' + warning, style: const TextStyle(fontSize: 11)),
                  )),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Import for review')),
        ],
      ),
    );
    if (accepted != true) return;
    final imported = await MilaNative.importCmmbkReport(_text(report['token']));
    await _load();
    _showMessage(context, _text(imported['added'], '0') + ' reference tasks added for review');

  }

  Future<void> _importIncomingCmmbk(String uri) async {
    try {
      final report = await MilaNative.previewCmmbkUri(uri);
      if (!mounted || report.isEmpty) return;
      await _reviewCmmbkReport(report);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not open reference archive: ' + error.toString());
    }
  }

  Future<void> _importCmmbk() async {
    try {
      final report = await MilaNative.pickCmmbkArchive();
      if (report == null || !mounted) return;
      await _reviewCmmbkReport(report);
    } catch (error) {
      if (mounted) _showMessage(context, 'Reference archive import failed: ' + error.toString());
    }
  }

  Future<void> _setAppSetting(String key, dynamic value) async {
    try {
      final next = await MilaNative.setApplicationSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save setting: ' + error.toString());
    }
  }

  Future<void> _setAppearance(String key, dynamic value) async {
    try {
      final next = await MilaNative.setAppearanceSetting(key, value);
      if (mounted) setState(() => _data = next);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save appearance setting: ' + error.toString());
    }
  }

  Future<void> _saveRemoteRecognitionSettings() async {
    try {
      final endpoint = _remoteEndpoint.text.trim();
      final next = await MilaNative.saveOnlineRecognitionSettings(endpoint, _remoteToken.text);
      if (!mounted) return;
      setState(() => _data = next);
      _remoteToken.clear();
      _showMessage(context, 'Online recognition settings saved securely');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save online recognition settings: ' + error.toString());
    }
  }

  Future<void> _clearRemoteRecognitionSettings() async {
    final accepted = await _confirm(
      context,
      'Clear online recognition settings?',
      'The saved HTTPS endpoint and encrypted bearer token will be removed.',
    );
    if (!accepted) return;
    try {
      final next = await MilaNative.clearOnlineRecognitionSettings();
      if (!mounted) return;
      setState(() => _data = next);
      _remoteEndpoint.clear();
      _remoteToken.clear();
      _showMessage(context, 'Online recognition settings cleared');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not clear online recognition settings: ' + error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: M3EAppBar.top(titleText: _title, leading: Tooltip(message: 'Back', child: M3EIconButton(icon: const Icon(Icons.arrow_back_rounded), tooltip: 'Back', variant: M3EIconButtonVariant.standard, onPressed: () => Navigator.of(context).maybePop()))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(onRefresh: _load, child: _body()),
    );
  }

  Widget _body() {
    switch (widget.route) {
      case 'variables': return _variablesBody();
      case 'textGroups': return _textGroupsBody();
      case 'recognitionLibrary': return _recognitionBody();
      case 'foldersAndSchedules': return _foldersBody();
      case 'dailyTasks': return _dailyBody();
      case 'backup': return _backupBody();
      case 'settings': return _settingsBody();
      case 'permissions': return _permissionsBody();
      default: return const Center(child: Text('Tool screen not found'));
    }
  }

  Widget _variablesBody() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Reusable values for your automation steps.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        M3EButton.filled(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          child: const Text('New variable'),
        ),
        const SizedBox(height: 12),
        if (_variables.isEmpty)
          const _EmptyCard(
            icon: Icons.tune_rounded,
            title: 'No variables',
            detail: 'Create a variable to reuse values between actions',
          )
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < _variables.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final item = _variables[index];
                    return M3EListItem(
                      headline: _text(item['name']),
                      supportingText: _text(item['type'], 'string') + ' · ' + _text(item['value']),
                      leading: Icon(Icons.data_object_rounded, color: scheme.primary),
                      onTap: () => _editVariable(item),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Variable actions',
                        onSelected: (value) async {
                          if (value == 'edit') await _editVariable(item);
                          if (value == 'reset') {
                            await MilaNative.resetVariable(_text(item['name']));
                            await _load();
                          }
                          if (value == 'delete') {
                            final ok = await _confirm(context, 'Delete variable?', _text(item['name']));
                            if (ok) {
                              await MilaNative.deleteVariable(_text(item['name']));
                              await _load();
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'reset', child: Text('Reset to default')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _textGroupsBody() {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Store separate message lines and paste them sequentially, randomly or by jump pattern.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        M3EButton.filled(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          child: const Text('Create text group'),
        ),
        const SizedBox(height: 12),
        if (_textGroups.isEmpty)
          const _EmptyCard(
            icon: Icons.text_fields_rounded,
            title: 'No text groups',
            detail: 'Saved message groups will appear here',
          )
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < _textGroups.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final group = _textGroups[index];
                    final count = _mapList(group['items']).length;
                    return M3EListItem(
                      headline: _text(group['name']),
                      supportingText: '$count separate messages',
                      leading: Icon(Icons.library_books_outlined, color: scheme.primary),
                      onTap: () => _editTextGroup(group),
                      trailing: PopupMenuButton<String>(
                        tooltip: 'Text group actions',
                        onSelected: (value) async {
                          if (value == 'edit') await _editTextGroup(group);
                          if (value == 'delete') {
                            final ok = await _confirm(context, 'Delete text group?', _text(group['name']));
                            if (ok) {
                              await MilaNative.deleteTextGroup(_text(group['id']));
                              await _load();
                            }
                          }
                        },
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Edit')),
                          PopupMenuItem(value: 'delete', child: Text('Delete')),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _recognitionBody() {
    final groups = (_data['assetGroups'] is List ? _data['assetGroups'] as List : <dynamic>['Default']).map((e) => _text(e)).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Reusable button selectors, text, color and image recognition resources.'),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: FilledButton.icon(onPressed: _newAssetGroup, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('New group'))),
            const SizedBox(width: 8),
            Expanded(child: FilledButton.icon(onPressed: () => _editAsset(), icon: const Icon(Icons.add_rounded), label: const Text('New resource'))),
          ],
        ),
        const SizedBox(height: 12),
        ...groups.map((group) {
          final items = _assets.where((item) => _text(item['asset_group'], 'Default').toLowerCase() == group.toLowerCase()).toList();
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: M3ECard(
              variant: M3ECardVariant.filled,
              expanded: true,
              padding: EdgeInsets.zero,
              child: Material(color: Colors.transparent, child: ExpansionTile(
                leading: Icon(Icons.folder_copy_outlined, color: Theme.of(context).colorScheme.primary),
                title: Text(group, style: Theme.of(context).textTheme.titleMedium),
                subtitle: Text(items.length.toString() + ' resources'),
                children: [
                  for (var index = 0; index < items.length; index++) ...[
                    if (index > 0) const M3EDivider(),
                    Builder(builder: (context) {
                      final asset = items[index];
                      return M3EListItem(
                        headline: _text(asset['name']),
                        supportingText: _text(asset['kind']) + ' · ' + _text(asset['value']),
                        leading: Icon(
                          _text(asset['kind']) == 'image'
                              ? Icons.image_outlined
                              : _text(asset['kind']) == 'color'
                                  ? Icons.palette_outlined
                                  : Icons.touch_app_outlined,
                        ),
                        onTap: () => _editAsset(asset),
                        trailing: PopupMenuButton<String>(
                          tooltip: 'Resource actions',
                          onSelected: (value) async {
                            if (value == 'edit') await _editAsset(asset);
                            if (value == 'delete') {
                              await MilaNative.deleteRecognitionAsset(_text(asset['id']));
                              await _load();
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      );
                    }),
                  ],
                  if (items.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'No resources in this group',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  if (group != 'Default')
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: M3EButton.text(
                          onPressed: () async {
                            final newName = TextEditingController(text: group);
                            final changed = await showDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title: const Text('Rename recognition group'),
                                content: TextField(
                                  controller: newName,
                                  decoration: const InputDecoration(labelText: 'New name'),
                                ),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
                                  FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Rename')),
                                ],
                              ),
                            );
                            if (changed == true && newName.text.trim().isNotEmpty) {
                              await MilaNative.renameAssetGroup(group, newName.text.trim());
                              await _load();
                            }
                            newName.dispose();
                          },
                          child: const Text('Rename group'),
                        ),
                      ),
                    ),
                ],
              )),
            ),
          );
        }),
        if (_assets.isEmpty) const _EmptyCard(icon: Icons.center_focus_strong_rounded, title: 'No recognition resources', detail: 'Create resources to reuse selectors and matching values'),
      ],
    );
  }

  Widget _foldersBody() {
    final tasks = _tasks;
    final scheduled = tasks.where((task) => _mapList(task['triggers']).isNotEmpty).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FilledButton.icon(onPressed: _editFolder, icon: const Icon(Icons.create_new_folder_outlined), label: const Text('Create folder')),
        const SizedBox(height: 10),
        const Text('Folders'),
        ..._folders.map((folder) => M3ECard(
          variant: M3ECardVariant.filled,
          expanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: M3EListItem(
            leading: const Icon(Icons.folder_outlined),
            headline: folder,
            supportingText: tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations',
            trailing: PopupMenuButton<String>(
              tooltip: 'Folder actions',
              onSelected: (value) async {
                if (value == 'run') {
                  final result = await MilaNative.runFolder(folder);
                  _showMessage(context, _text(result['started'], '0') + ' automations started or queued');
                }
                if (value == 'delete') {
                  final ok = await _confirm(context, 'Delete folder?', 'Automations are kept; only the folder label is removed');
                  if (ok) {
                    await MilaNative.deleteFolder(folder);
                    await _load();
                  }
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'run', child: Text('Run enabled tasks in folder')),
                PopupMenuItem(value: 'delete', child: Text('Delete folder')),
              ],
            ),
          ),
        )),
        const SizedBox(height: 14),
        const Text('Scheduled automations', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (scheduled.isEmpty) const _EmptyCard(icon: Icons.schedule_rounded, title: 'No schedules', detail: 'Add a trigger inside an automation to schedule it')
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < scheduled.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final task = scheduled[index];
                    return M3EListItem(
                      headline: _text(task['name']),
                      supportingText: _mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join(' · '),
                      leading: const Icon(Icons.schedule_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task))),
                      ).then((_) => _load()),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  String _triggerLabel(Map<String, dynamic> trigger) {
    final mode = _text(trigger['mode'], 'trigger');
    if (mode == 'daily' || mode == 'weekly') return mode + ' · ' + _text(trigger['hour'], '9').padLeft(2, '0') + ':' + _text(trigger['minute'], '0').padLeft(2, '0');
    if (mode == 'interval') return 'Every ' + (_int(trigger['interval_ms']) ~/ 60000).toString() + ' minutes';
    if (mode == 'app') return 'App · ' + _text(trigger['package']);
    if (mode == 'notification') return 'Notification · ' + _text(trigger['title_contains']);
    return mode;
  }

  Widget _dailyBody() {
    final daily = _tasks.where((task) => _bool(task['daily_required'])).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(daily.length.toString() + ' automations marked as daily'),
        const SizedBox(height: 10),
        if (daily.isEmpty) const _EmptyCard(icon: Icons.checklist_rounded, title: 'Nothing on the checklist', detail: 'Edit an automation and enable its daily requirement')
        else
          M3ECard(
            variant: M3ECardVariant.filled,
            expanded: true,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                for (var index = 0; index < daily.length; index++) ...[
                  if (index > 0) const M3EDivider(),
                  Builder(builder: (context) {
                    final task = daily[index];
                    final enabled = _bool(task['enabled'], true);
                    return M3EListItem(
                      headline: _text(task['name']),
                      supportingText: enabled ? 'Enabled' : 'Disabled',
                      leading: const Icon(Icons.checklist_rounded),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task))),
                      ).then((_) => _load()),
                      trailing: M3EButton.tonal(
                        onPressed: enabled ? () async {
                          final result = await MilaNative.run(_text(task['id']));
                          _showMessage(context, _text(result['message'], 'Run requested'));
                        } : null,
                        child: const Text('Run'),
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        const Text('Password-protected task sharing', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        TextField(
          controller: _sharedTask,
          minLines: 3,
          maxLines: 6,
          decoration: const InputDecoration(
            labelText: 'Encrypted Mila task text',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _sharePassword,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Share password',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _importSharedTask,
          child: const Text('Decrypt, review and import task'),
        ),
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _importCmmbk,
          icon: const Icon(Icons.archive_outlined),
          label: const Text('Choose CMmBK archive and review import'),
        ),
        const SizedBox(height: 18),
        const Text('Full Mila data backup', style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: () async {
            try {
              final value = await MilaNative.exportBackup();
              _backup.text = value;
              await Clipboard.setData(ClipboardData(text: value));
              _showMessage(context, 'Backup copied to clipboard');
              setState(() {});
            } catch (_) {
              _showMessage(context, 'Could not export backup');
            }
          },
          icon: const Icon(Icons.copy_all_rounded),
          label: const Text('Export and copy backup JSON'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _backup,
          minLines: 8,
          maxLines: 18,
          decoration: const InputDecoration(
            labelText: 'Backup JSON · paste an existing Mila backup here',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: _backupImport,
          child: const Text('Import backup and replace current data'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          onPressed: () async {
            final data = await Clipboard.getData('text/plain');
            if (data?.text != null) setState(() => _backup.text = data!.text!);
          },
          child: const Text('Paste from clipboard'),
        ),
      ],
    );
  }

  Widget _settingsBody() {
    final settings = Map<String, dynamic>.from(_data['applicationSettings'] is Map ? _data['applicationSettings'] as Map : <String, dynamic>{});
    final appearance = Map<String, dynamic>.from(_data['appearanceSettings'] is Map ? _data['appearanceSettings'] as Map : <String, dynamic>{});
    final boolSettings = <String, String>{
      'show_panel_text': 'Show labels beside floating controls',
      'show_duration': 'Show action durations in the sequence editor',
      'show_repeat': 'Show repeat counts in the sequence editor',
      'show_preview': 'Show preview-only labels in the sequence editor',
      'show_performance': 'Show live performance timer and action count',
      'failure_screenshot_default': 'Save failure screenshots when capture is active',
      'record_actions_enabled': 'Enable accessibility-event action recording',
      'raw_touch_recording_enabled': 'Capture raw touch paths while recording',
      'action_delay_enabled': 'Apply post-action delays',
      'batch_duration_edit_enabled': 'Enable batch duration editing',
    };
    final numberSettings = <String, String>{
      'default_action_delay_ms': 'Default action delay · ms',
      'default_swipe_duration_ms': 'Default gesture duration · ms',
      'default_random_offset_px': 'Default random tap offset · pixels',
      'default_task_max_runtime_seconds': 'Default task runtime limit · seconds',
      'default_task_max_action_executions': 'Default action attempt limit',
      'default_repeat_click_count': 'Default repeat-click count',
      'default_random_wait_min_ms': 'Default random wait minimum · ms',
      'default_random_wait_max_ms': 'Default random wait maximum · ms',
      'gesture_trail_opacity': 'Gesture trail opacity · percent',
      'point_size_dp': 'Gesture point size · dp',
    };
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Automation defaults', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ...numberSettings.entries.map((entry) => _SettingNumberTile(
          label: entry.value,
          value: _int(settings[entry.key], entry.key == 'default_action_delay_ms' ? 250 : 0),
          onSave: (value) => _setAppSetting(entry.key, value),
        )),
        const SizedBox(height: 8),
        ...boolSettings.entries.map((entry) => M3EListItem(
          headline: entry.value,
          trailing: M3ESwitch(
            value: _bool(settings[entry.key]),
            semanticLabel: entry.value,
            onChanged: (value) => _setAppSetting(entry.key, value),
          ),
        )),
        M3EListItem(
          headline: 'Reset persistent variables before the first automation run each day',
          supportingText: 'Clear persistent values once per day before the first task.',
          trailing: M3ESwitch(
            value: _bool(_data['dailyPersistentResetEnabled']),
            semanticLabel: 'Reset persistent variables daily',
            onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
          ),
        ),
        M3EListItem(
          headline: 'Show gesture trails',
          trailing: M3ESwitch(
            value: _bool(_data['gestureTrailsEnabled']),
            semanticLabel: 'Show gesture trails',
            onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
          ),
        ),
        DropdownButtonFormField<String>(
          value: _text(settings['recognition_precision'], _text(_data['recognitionPrecision'], 'balanced')),
          items: const [
            DropdownMenuItem(value: 'fast', child: Text('Fast recognition')),
            DropdownMenuItem(value: 'balanced', child: Text('Balanced recognition')),
            DropdownMenuItem(value: 'accurate', child: Text('Accurate recognition')),
          ],
          onChanged: (value) => _setAppSetting('recognition_precision', value ?? 'balanced'),
          decoration: const InputDecoration(labelText: 'Visual recognition quality'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(settings['task_sort_mode'], _text(_data['taskSortMode'], 'order')),
          items: const [
            DropdownMenuItem(value: 'order', child: Text('Custom order')),
            DropdownMenuItem(value: 'name', child: Text('Name A–Z')),
            DropdownMenuItem(value: 'priority', child: Text('Priority')),
            DropdownMenuItem(value: 'favorites', child: Text('Favorites first')),
          ],
          onChanged: (value) => _setAppSetting('task_sort_mode', value ?? 'order'),
          decoration: const InputDecoration(labelText: 'Automation sorting'),
        ),
        const SizedBox(height: 24),
        const Text('Appearance and floating panel', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          value: _text(appearance['panel_size'], 'medium'),
          items: const [
            DropdownMenuItem(value: 'small', child: Text('Small floating panel')),
            DropdownMenuItem(value: 'medium', child: Text('Medium floating panel')),
            DropdownMenuItem(value: 'large', child: Text('Large floating panel')),
          ],
          onChanged: (value) => _setAppearance('panel_size', value ?? 'medium'),
          decoration: const InputDecoration(labelText: 'Floating panel size'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(appearance['panel_orientation'], 'horizontal'),
          items: const [
            DropdownMenuItem(value: 'horizontal', child: Text('Horizontal controls')),
            DropdownMenuItem(value: 'vertical', child: Text('Vertical controls')),
          ],
          onChanged: (value) => _setAppearance('panel_orientation', value ?? 'horizontal'),
          decoration: const InputDecoration(labelText: 'Floating panel orientation'),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          value: _text(appearance['palette'], 'mila_violet'),
          items: _mapList(_data['paletteOptions']).map((palette) {
            final id = _text(palette['id']);
            return DropdownMenuItem(value: id, child: Text(_text(palette['label'], id)));
          }).toList(),
          onChanged: (value) => _setAppearance('palette', value ?? 'mila_violet'),
          decoration: const InputDecoration(labelText: 'Color palette'),
        ),
        const SizedBox(height: 10),
        M3EListItem(
          headline: 'Lock floating controls in place',
          supportingText: 'Prevent the floating panel from being dragged.',
          trailing: M3ESwitch(
            value: _bool(appearance['panel_drag_locked']),
            semanticLabel: 'Lock floating controls in place',
            onChanged: (value) => _setAppearance('panel_drag_locked', value),
          ),
        ),
        _SettingNumberTile(
          label: 'Floating panel horizontal offset · dp',
          value: _int(appearance['panel_x_dp'], 14),
          onSave: (value) => _setAppearance('panel_x_dp', value.clamp(0, 1200)),
        ),
        _SettingNumberTile(
          label: 'Floating panel vertical offset · dp',
          value: _int(appearance['panel_y_dp'], 180),
          onSave: (value) => _setAppearance('panel_y_dp', value.clamp(0, 3000)),
        ),
        OutlinedButton(
          onPressed: () async {
            await _setAppearance('panel_x_dp', 14);
            await _setAppearance('panel_y_dp', 180);
            await MilaNative.refreshFloating();
          },
          child: const Text('Reset floating panel position'),
        ),
        _SettingTextTile(
          label: 'Custom background color · hex',
          value: _text(appearance['custom_background'], '#F7F7FC'),
          onSave: (value) => _setAppearance('custom_background', value),
        ),
        _SettingTextTile(
          label: 'Custom accent color · hex',
          value: _text(appearance['custom_accent'], '#6860D2'),
          onSave: (value) => _setAppearance('custom_accent', value),
        ),
        const SizedBox(height: 24),
        const Text('Online recognition', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _remoteEndpoint,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'HTTPS recognition endpoint',
            hintText: 'https://your-service.example/recognize',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _remoteToken,
          obscureText: true,
          decoration: InputDecoration(
            labelText: _bool(_data['remoteRecognitionTokenConfigured'])
                ? 'Bearer token · saved · leave blank to keep'
                : 'Bearer token · optional',
            border: const OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _saveRemoteRecognitionSettings,
          child: const Text('Save online recognition settings'),
        ),
        OutlinedButton(
          onPressed: _clearRemoteRecognitionSettings,
          child: const Text('Clear remote recognition settings'),
        ),
        const SizedBox(height: 24),
        const Text('Automation keep-alive wallpaper', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await MilaNative.pickKeepAliveWallpaper();
              await _load();
            } catch (error) {
              _showMessage(context, 'Could not prepare wallpaper image: ' + error.toString());
            }
          },
          icon: const Icon(Icons.wallpaper_rounded),
          label: const Text('Choose image and preview wallpaper'),
        ),
        OutlinedButton(
          onPressed: () => MilaNative.openSystemSettings('wallpaper'),
          child: const Text('Open Android live wallpaper settings'),
        ),
        const SizedBox(height: 18),
        const Text('Data and maintenance', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () async {
            final ok = await _confirm(context, 'Clear run history?', 'Lifetime totals remain available');
            if (ok) {
              await MilaNative.clearHistory();
              await _load();
            }
          },
          child: const Text('Clear run history'),
        ),
        OutlinedButton(
          onPressed: () async {
            final ok = await _confirm(context, 'Reset action counters?', 'Named counter values are reset');
            if (ok) await MilaNative.resetCounters();
          },
          child: const Text('Reset action counters'),
        ),
      ],
    );
  }

  Widget _permissionsBody() {
    final access = _bool(_data['accessibilityEnabled']);
    final notifications = _bool(_data['notificationListenerEnabled']);
    final capture = _bool(_data['screenCaptureRunning']);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _PermissionTile(
          title: 'Accessibility service',
          detail: access ? 'Enabled' : 'Required to interact with apps and replay actions',
          enabled: access,
          button: 'Open accessibility settings',
          onPressed: () => MilaNative.openSystemSettings('accessibility'),
        ),
        _PermissionTile(
          title: 'Notification access',
          detail: notifications ? 'Enabled' : 'Required for notification triggers',
          enabled: notifications,
          button: 'Open notification settings',
          onPressed: () => MilaNative.openSystemSettings('notifications'),
        ),
        _PermissionTile(
          title: 'Screen recognition',
          detail: capture ? 'Capture session active' : 'User approval is required for OCR, image and color actions',
          enabled: capture,
          button: capture ? 'Stop screen capture' : 'Request screen capture',
          onPressed: () async {
            if (capture) {
              await MilaNative.stopScreenCapture();
            } else {
              await MilaNative.startScreenCapture();
            }
            await _load();
          },
        ),
        _PermissionTile(
          title: 'Battery and background behavior',
          detail: 'Review Android power restrictions to help scheduled automations run reliably',
          enabled: false,
          button: 'Battery optimization settings',
          onPressed: () => MilaNative.openSystemSettings('battery'),
        ),
        _PermissionTile(
          title: 'Application details',
          detail: 'Android app information, notifications and other permissions',
          enabled: false,
          button: 'Open app settings',
          onPressed: () => MilaNative.openSystemSettings('application'),
        ),
        _PermissionTile(
          title: 'Xiaomi / Redmi auto-start',
          detail: 'On supported Xiaomi and Redmi devices, allow Mila to start automatically when scheduled tasks need to run.',
          enabled: false,
          button: 'Open auto-start settings',
          onPressed: () => MilaNative.openSystemSettings('autostart'),
        ),
        const SizedBox(height: 10),
        Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _VariableDialog extends StatefulWidget {
  const _VariableDialog({this.initial});

  final Map<String, dynamic>? initial;

  @override
  State<_VariableDialog> createState() => _VariableDialogState();
}

class _VariableDialogState extends State<_VariableDialog> {
  late final TextEditingController _name;
  late final TextEditingController _value;
  late final TextEditingController _default;
  late String _type;
  late bool _persistent;
  late bool _dailyReset;
  late bool _resetOnRun;
  String? _error;

  @override
  void initState() {
    super.initState();
    final item = widget.initial ?? <String, dynamic>{};
    _name = TextEditingController(text: _text(item['name']));
    _value = TextEditingController(text: _text(item['value']));
    _default = TextEditingController(text: _text(item['default_value']));
    _type = _text(item['type'], 'string');
    _persistent = _bool(item['persistent'], true);
    _dailyReset = _bool(item['daily_reset']);
    _resetOnRun = _bool(item['reset_on_run']);
  }

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    _default.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'New variable' : 'Edit variable'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: _name, decoration: const InputDecoration(labelText: 'Variable name')),
              const SizedBox(height: 8),
              TextField(controller: _value, decoration: const InputDecoration(labelText: 'Current value')),
              const SizedBox(height: 8),
              TextField(controller: _default, decoration: const InputDecoration(labelText: 'Default value')),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                value: _type,
                items: const [
                  DropdownMenuItem(value: 'string', child: Text('String')),
                  DropdownMenuItem(value: 'number', child: Text('Number')),
                  DropdownMenuItem(value: 'boolean', child: Text('Boolean')),
                  DropdownMenuItem(value: 'json', child: Text('JSON')),
                ],
                onChanged: (value) => setState(() => _type = value ?? _type),
                decoration: const InputDecoration(labelText: 'Value type'),
              ),
              M3EListItem(
                headline: 'Persistent variable',
                supportingText: 'Keep the current value between sessions.',
                trailing: M3ESwitch(
                  value: _persistent,
                  semanticLabel: 'Persistent variable',
                  onChanged: (value) => setState(() => _persistent = value),
                ),
              ),
              M3EListItem(
                headline: 'Reset to default each day',
                trailing: M3ESwitch(
                  value: _dailyReset,
                  semanticLabel: 'Reset to default each day',
                  onChanged: (value) => setState(() => _dailyReset = value),
                ),
              ),
              M3EListItem(
                headline: 'Reset before every automation run',
                trailing: M3ESwitch(
                  value: _resetOnRun,
                  semanticLabel: 'Reset before every automation run',
                  onChanged: (value) => setState(() => _resetOnRun = value),
                ),
              ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty) {
              setState(() => _error = 'Enter a variable name');
              return;
            }
            Navigator.pop(context, <String, dynamic>{
              'name': _name.text.trim(),
              'value': _value.text,
              'default_value': _default.text,
              'type': _type,
              'persistent': _persistent,
              'daily_reset': _dailyReset,
              'reset_on_run': _resetOnRun,
              'updated_at': DateTime.now().millisecondsSinceEpoch,
            });
          },
          child: const Text('Save variable'),
        ),
      ],
    );
  }
}

class _SettingNumberTile extends StatefulWidget {
  const _SettingNumberTile({required this.label, required this.value, required this.onSave});

  final String label;
  final int value;
  final ValueChanged<int> onSave;

  @override
  State<_SettingNumberTile> createState() => _SettingNumberTileState();
}

class _SettingNumberTileState extends State<_SettingNumberTile> {
  late final TextEditingController _controller = TextEditingController(text: widget.value.toString());

  @override
  void didUpdateWidget(covariant _SettingNumberTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.text = widget.value.toString();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: Text(widget.label, style: const TextStyle(fontSize: 12))),
          const SizedBox(width: 8),
          SizedBox(
            width: 94,
            child: TextField(
              controller: _controller,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(isDense: true, border: OutlineInputBorder()),
            ),
          ),
          IconButton(
            tooltip: 'Save',
            onPressed: () {
              final value = int.tryParse(_controller.text);
              if (value == null) {
                _showMessage(context, 'Enter a valid number');
              } else {
                widget.onSave(value);
              }
            },
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

class _SettingTextTile extends StatefulWidget {
  const _SettingTextTile({required this.label, required this.value, required this.onSave});

  final String label;
  final String value;
  final ValueChanged<String> onSave;

  @override
  State<_SettingTextTile> createState() => _SettingTextTileState();
}

class _SettingTextTileState extends State<_SettingTextTile> {
  late final TextEditingController _controller = TextEditingController(text: widget.value);

  @override
  void didUpdateWidget(covariant _SettingTextTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(child: TextField(controller: _controller, decoration: InputDecoration(labelText: widget.label))),
          IconButton(
            onPressed: () => widget.onSave(_controller.text.trim()),
            icon: const Icon(Icons.check_rounded),
          ),
        ],
      ),
    );
  }
}

class _PermissionTile extends StatelessWidget {
  const _PermissionTile({
    required this.title,
    required this.detail,
    required this.enabled,
    required this.button,
    required this.onPressed,
  });

  final String title;
  final String detail;
  final bool enabled;
  final String button;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: M3ECard(
        variant: enabled ? M3ECardVariant.filled : M3ECardVariant.outlined,
        expanded: true,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? scheme.primary : scheme.onSurfaceVariant,
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            const SizedBox(height: 12),
            M3EButton.outlined(onPressed: onPressed, child: Text(button)),
          ],
        ),
      ),
    );
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onRun,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
    required this.onShare,
    required this.onDuplicate,
    this.showControls = true,
    this.showMenu = true,
  });

  final Map<String, dynamic> task;
  final VoidCallback onRun;
  final bool showControls;
  final bool showMenu;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback onDuplicate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = _bool(task['enabled'], true);
    final steps = _mapList(task['steps']);
    return M3ECard(
      variant: enabled ? M3ECardVariant.filled : M3ECardVariant.outlined,
      expanded: true,
      padding: const EdgeInsets.fromLTRB(13, 12, 7, 12),
      onPressed: onEdit,
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: enabled ? scheme.primaryContainer : scheme.surfaceContainerHighest,
              borderRadius: const BorderRadius.all(Radius.circular(17)),
            ),
            child: Icon(Icons.ads_click_rounded, color: enabled ? scheme.onPrimaryContainer : scheme.onSurfaceVariant, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_text(task['name'], 'Untitled automation'),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Text('${steps.length} ${steps.length == 1 ? 'step' : 'steps'}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(width: 7),
                    Container(width: 3, height: 3, decoration: BoxDecoration(color: scheme.outline, shape: BoxShape.circle)),
                    const SizedBox(width: 7),
                    Text(enabled ? 'Enabled' : 'Off',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: enabled ? scheme.primary : scheme.onSurfaceVariant, fontWeight: FontWeight.w600,
                      )),
                    if (_bool(task['favorite'])) ...[
                      const SizedBox(width: 7),
                      Icon(Icons.favorite_rounded, size: 14, color: scheme.tertiary),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (showControls)
            M3EIconButton(
              tooltip: enabled ? 'Run' : 'Task disabled',
              onPressed: enabled ? onRun : null,
              icon: const Icon(Icons.play_arrow_rounded),
              variant: M3EIconButtonVariant.tonal,
            ),
          if (showMenu)
            PopupMenuButton<String>(
              tooltip: 'Task options',
              onSelected: (value) {
                if (value == 'edit') onEdit();
                if (value == 'toggle') onToggle(!enabled);
                if (value == 'duplicate') onDuplicate();
                if (value == 'share') onShare();
                if (value == 'delete') onDelete();
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit')),
                PopupMenuItem(value: 'toggle', child: Text(enabled ? 'Turn off' : 'Turn on')),
                const PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                const PopupMenuItem(value: 'share', child: Text('Share')),
                const PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
              icon: const Icon(Icons.more_vert_rounded),
            ),
          if (!showMenu && !showControls)
            Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }

}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
    required this.icon,
    required this.title,
    required this.detail,
    this.buttonLabel,
    this.onPressed,
  });

  final IconData icon;
  final String title;
  final String detail;
  final String? buttonLabel;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return M3ECard(
      variant: M3ECardVariant.outlined,
      expanded: true,
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(icon, size: 34, color: scheme.primary),
          const SizedBox(height: 10),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 5),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (buttonLabel != null && onPressed != null) ...[
            const SizedBox(height: 14),
            M3EButton.filled(onPressed: onPressed, child: Text(buttonLabel!)),
          ],
        ],
      ),
    );
  }
}

class _ToolItem {
  const _ToolItem(this.icon, this.title, this.detail, this.onTap);
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
}

Future<bool> _confirm(BuildContext context, String title, String detail) async {
  return await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: Text(detail),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Continue')),
      ],
    ),
  ) == true;
}

void _showJsonDetail(BuildContext context, String title, Map<String, dynamic> value) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 500,
        height: 420,
        child: SingleChildScrollView(
          child: SelectableText(_pretty(value), style: const TextStyle(fontSize: 11)),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
      ],
    ),
  );
}

String _duration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  if (seconds >= 3600) return (seconds ~/ 3600).toString() + 'h ' + ((seconds % 3600) ~/ 60).toString() + 'm';
  if (seconds >= 60) return (seconds ~/ 60).toString() + 'm ' + (seconds % 60).toString() + 's';
  return seconds.toString() + 's';
}

String _dateLabel(DateTime date) {
  final local = date.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return day + '/' + month + ' ' + hour + ':' + minute;
}

IconData _statusIcon(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return Icons.check_rounded;
    case 'failed':
    case 'error': return Icons.error_outline_rounded;
    case 'stopped': return Icons.stop_rounded;
    case 'queued': return Icons.schedule_rounded;
    default: return Icons.bolt_rounded;
  }
}
