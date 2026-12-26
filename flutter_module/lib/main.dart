import 'action_history.dart';
import 'text_list_codec.dart';
import 'overlay.dart' show milaOverlayMain;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'task_preflight.dart';
import 'mila_database.dart';
import 'task_models.dart';
import 'task_interpreter.dart';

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

  @override
  Widget build(BuildContext context) {
    final scheme = ColorScheme.fromSeed(
      seedColor: const Color(0xFF6750A4),
      brightness: Brightness.light,
    );
    const shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mila Agent',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        scaffoldBackgroundColor: scheme.surface,
        visualDensity: VisualDensity.standard,
        appBarTheme: AppBarTheme(
          backgroundColor: scheme.surface,
          foregroundColor: scheme.onSurface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 1,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: scheme.onSurface,
            fontSize: 22,
            fontWeight: FontWeight.w600,
          ),
        ),
        cardTheme: CardThemeData(
          color: scheme.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          height: 80,
          backgroundColor: scheme.surfaceContainer,
          indicatorColor: scheme.secondaryContainer,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          labelTextStyle: WidgetStateProperty.resolveWith((states) {
            final selected = states.contains(WidgetState.selected);
            return TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            );
          }),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: shape,
            visualDensity: VisualDensity.standard,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            minimumSize: const Size(48, 48),
            shape: shape,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 44),
            shape: shape,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: scheme.outlineVariant),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: scheme.primary, width: 2),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: scheme.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(28)),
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
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
        ),
      ),
      home: const _FlutterLaunchEventHost(child: _MainWorkspace()),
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
      } else if (type == 'com.mila.agent.FLOATING_CONTROL') {
        _handleFloatingControl(
          _text(event['control']),
          _text(event['task_id']),
        );
      }
    });
  }

  Future<void> _handleFloatingControl(String control, String taskId) async {
    try {
      switch (control) {
        case 'run':
          if (taskId.trim().isEmpty) {
            _showMessage(context, 'Choose an automation first');
            return;
          }
          final preflight = await MilaNative.preflightTask(taskId);
          if (preflight['canRun'] != true) {
            final issues = preflight['issues'] is List
                ? (preflight['issues'] as List)
                    .whereType<Map>()
                    .where((issue) => issue['blocking'] == true)
                    .map((issue) => _text(issue['message']))
                    .where((message) => message.isNotEmpty)
                    .toList()
                : <String>[];
            final accessIssue = (preflight['issues'] as List? ?? const [])
                .whereType<Map>()
                .any((issue) => issue['code'] == 'accessibility_access');
            final notificationIssue = (preflight['issues'] as List? ?? const [])
                .whereType<Map>()
                .any((issue) => issue['code'] == 'notification_access');
            final fix = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Check automation'),
                content: Text(issues.isEmpty
                    ? 'Fix this automation before running it.'
                    : issues.join('\n')),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(dialogContext, false),
                    child: const Text('Cancel'),
                  ),
                  if (accessIssue || notificationIssue)
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Enable'),
                    ),
                ],
              ),
            );
            if (fix == true) {
              await MilaNative.openSystemSettings(
                accessIssue ? 'accessibility' : 'notifications',
              );
            }
            return;
          }
          if (preflight['requiresScreenCapture'] == true &&
              preflight['screenCaptureRunning'] != true) {
            final consent = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Screen access needed'),
                content: const Text(
                  'Mila needs Android screen access for this recognition step.',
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
            if (consent != true) return;
            final permission = await MilaNative.requestScreenCapture();
            if (permission['granted'] != true) {
              _showMessage(context, _text(permission['message'], 'Screen access was not granted'));
              return;
            }
          }
          final response = await MilaNative.run(taskId);
          if (mounted) {
            _showMessage(
              context,
              _text(response['message'], 'Automation finished'),
            );
          }
          break;
        case 'pause':
          await MilaNative.pauseRun();
          break;
        case 'resume':
          await MilaNative.resumeRun();
          break;
        case 'stop':
          await MilaNative.stopRun();
          break;
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not control the automation: $error');
    }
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
                    itemBuilder: (context, index) => ListTile(
                      dense: true,
                      title: Text(widget.choices[index]),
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
  String _query = '';
  String _historyStatus = 'All';
  bool _automationFavoritesOnly = false;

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
    } catch (error) {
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
          appBar: AppBar(title: const Text('Task history')),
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

      final report = TaskPreflight.inspect(
        task,
        accessibilityEnabled: _bool(current['accessibilityEnabled']),
        notificationListenerEnabled: _bool(current['notificationListenerEnabled']),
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
        final permission = await MilaNative.requestScreenCapture();
        if (!_bool(permission['granted'])) {
          _showMessage(context, _text(permission['message'], 'Screen access was not granted'));
          return;
        }
      }

      final response = await MilaNative.run(_text(task['id']));
      final message = _text(response['message'], 'Automation finished');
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
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                Icons.ads_click_rounded,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              const <String>['Home', 'Automation', 'AI Chat', 'Settings'][_tab],
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800),
            ),
          ],
        ),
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
          const SizedBox(width: 5),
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
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.touch_app_outlined), selectedIcon: Icon(Icons.touch_app_rounded), label: 'Automation'),
          NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome_rounded), label: 'AI Chat'),
          NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
        ],
      ),
    );
  }

  Widget _homePage() {
    final tasks = _tasks;
    final recent = tasks.take(4).toList();
    final enabled = _bool(_data['accessibilityEnabled']);
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        children: [
          if (!enabled)
            Card(
              color: Theme.of(context).colorScheme.secondaryContainer,
              child: ListTile(
                dense: true,
                leading: Icon(
                  Icons.accessibility_new_rounded,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
                title: const Text('Accessibility is off', style: TextStyle(fontWeight: FontWeight.w700)),
                trailing: TextButton(
                  onPressed: () => MilaNative.openSystemSettings('accessibility'),
                  child: const Text('Enable'),
                ),
              ),
            ),
          Row(
            children: [
              _stat('Tasks', tasks.length.toString(), Icons.touch_app_rounded),
              const SizedBox(width: 8),
              _stat('Runs', _text(_data['totalExecutions'], '0'), Icons.play_circle_outline_rounded),
              const SizedBox(width: 8),
              _stat('Time', _duration(_int(_data['totalRuntimeMs'])), Icons.timer_outlined),
            ],
          ),
          const SizedBox(height: 18),
          _sectionHeader('Recent tasks', 'All', () => setState(() => _tab = 1)),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
                child: Row(
                  children: [
                    Icon(
                      Icons.playlist_add_rounded,
                      size: 25,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('No tasks yet', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _tab = 1),
                      child: const Text('Create'),
                    ),
                  ],
                ),
              ),
            )
          else
            ...recent.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _TaskCard(
                  task: task,
                  onRun: () => _run(task),
                  showControls: false,
                  showMenu: false,
                  onEdit: () => _openBuilder(task),
                  onToggle: (value) => _setTaskEnabled(task, value),
                  onDelete: () => _deleteTask(task),
                  onShare: () => _shareTask(task),
                  onDuplicate: () => _duplicateTask(task),
                ),
              ),
            ),
          const SizedBox(height: 10),
          _sectionHeader('Activity', 'All', _openTaskHistory),
          const SizedBox(height: 8),
          if (_history.isEmpty)
            Card(
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.history_rounded, color: Color(0xFF817D95)),
                title: const Text('No recent activity', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            )
          else
            ..._history.take(4).map((item) => Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                leading: Icon(
                  _text(item['status']) == 'success'
                      ? Icons.check_circle_rounded
                      : Icons.history_rounded,
                  color: _text(item['status']) == 'success'
                      ? Theme.of(context).colorScheme.tertiary
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                title: Text(
                  _text(item['message'], 'Task run'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(_text(item['status'], 'info')),
                onTap: _openTaskHistory,
              ),
            )),
        ],
      ),
    );
  }

  Widget _stat(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 11, 8, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(height: 7),
              Text(value, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF77738E))),
            ],
          ),
        ),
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
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(
            children: [
              const Spacer(),
              PopupMenuButton<String>(
                tooltip: 'Automation tools',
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
                  const PopupMenuItem(value: 'history', child: Text('Task history')),
                  const PopupMenuItem(value: 'textGroups', child: Text('Text groups')),
                  const PopupMenuItem(value: 'folders', child: Text('Folders and schedules')),
                  const PopupMenuItem(value: 'backup', child: Text('Import and export')),
                  const PopupMenuItem(value: 'daily', child: Text('Daily checklist')),
                  const PopupMenuItem(value: 'record', child: Text('Record actions')),
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'sort:order', child: Text(sortMode == 'order' ? '✓ Custom order' : 'Custom order')),
                  PopupMenuItem(value: 'sort:name', child: Text(sortMode == 'name' ? '✓ Name A–Z' : 'Name A–Z')),
                  PopupMenuItem(value: 'sort:priority', child: Text(sortMode == 'priority' ? '✓ Priority' : 'Priority')),
                  PopupMenuItem(value: 'sort:favorites', child: Text(sortMode == 'favorites' ? '✓ Favourites first' : 'Favourites first')),
                ],
                icon: const Icon(Icons.more_horiz_rounded),
              ),
              FilledButton.icon(
                onPressed: () => _openBuilder(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add task'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('All tasks'),
                selected: !_automationFavoritesOnly,
                onSelected: (_) => setState(() => _automationFavoritesOnly = false),
              ),
              ChoiceChip(
                avatar: const Icon(Icons.favorite_rounded, size: 15),
                label: const Text('Favourites'),
                selected: _automationFavoritesOnly,
                onSelected: (_) => setState(() => _automationFavoritesOnly = true),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SearchBar(
            controller: _search,
            hintText: 'Search',
            leading: const Icon(Icons.search_rounded),
            onChanged: (value) => setState(() => _query = value),
            trailing: [
              if (_query.isNotEmpty)
                IconButton(
                  tooltip: 'Clear',
                  onPressed: () {
                    _search.clear();
                    setState(() => _query = '');
                  },
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            _EmptyCard(
              icon: Icons.search_off_rounded,
              title: _query.isEmpty ? 'No automations yet' : 'No matches found',
              detail: _query.isEmpty ? 'Your saved tasks will appear here' : 'Try another automation name',
              buttonLabel: _query.isEmpty ? 'Add task' : null,
              onPressed: _query.isEmpty ? () => _openBuilder() : null,
            )
          else
            ...filtered.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _TaskCard(
                  task: task,
                  onRun: () => _run(task),
                  onEdit: () => _openBuilder(task),
                  onToggle: (value) => _setTaskEnabled(task, value),
                  onDelete: () => _deleteTask(task),
                  onShare: () => _shareTask(task),
                  onDuplicate: () => _duplicateTask(task),
                ),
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
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(
            children: [
              const Expanded(child: Text('Execution history', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              IconButton(
                tooltip: 'Clear history',
                onPressed: _history.isEmpty ? null : () async {
                  final ok = await _confirm(context, 'Clear execution history?', 'Lifetime totals are kept separately');
                  if (ok) {
                    await MilaNative.clearHistory();
                    await _refresh();
                  }
                },
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search run history',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 9),
          DropdownButtonFormField<String>(
            value: _historyStatus,
            items: const ['All', 'success', 'failed', 'stopped', 'queued', 'info']
                .map((value) => DropdownMenuItem(value: value, child: Text(value)))
                .toList(),
            onChanged: (value) => setState(() => _historyStatus = value ?? 'All'),
            decoration: const InputDecoration(labelText: 'Outcome', border: OutlineInputBorder()),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            const _EmptyCard(
              icon: Icons.history_rounded,
              title: 'No matching runs',
              detail: 'Automation results appear here after you run a task',
            )
          else
            ...filtered.take(250).map((item) {
              final status = _text(item['status'], 'info');
              final color = _statusColor(status);
              final time = item['time'] is num
                  ? DateTime.fromMillisecondsSinceEpoch((item['time'] as num).toInt())
                  : null;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: color.withValues(alpha: 0.12),
                    child: Icon(_statusIcon(status), color: color),
                  ),
                  title: Text(_text(item['message'], 'Automation event'), maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text((time == null ? '' : _dateLabel(time) + '  ·  ') + status),
                  onTap: () => _showJsonDetail(context, 'Run details', item),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _settingsPage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        _toolGroup('Automation', [
          _ToolItem(Icons.tune_rounded, 'Variables', '', () => _openTool('variables')),
          _ToolItem(Icons.text_fields_rounded, 'Text groups', '', () => _openTool('textGroups')),
          _ToolItem(Icons.center_focus_strong_rounded, 'Recognition library', '', () => _openTool('recognitionLibrary')),
          _ToolItem(Icons.folder_open_rounded, 'Folders and schedules', '', () => _openTool('foldersAndSchedules')),
          _ToolItem(Icons.checklist_rounded, 'Daily checklist', '', () => _openTool('dailyTasks')),
        ]),
        const SizedBox(height: 12),
        _toolGroup('App', [
          _ToolItem(Icons.open_in_full_rounded, 'Floating panel', '', _floating),
          _ToolItem(Icons.backup_rounded, 'Backup and import', '', () => _openTool('backup')),
          _ToolItem(Icons.settings_rounded, 'Automation defaults', '', () => _openTool('settings')),
          _ToolItem(Icons.security_rounded, 'Android permissions', '', () => _openTool('permissions')),
        ]),
        _toolGroup('About', [
          _ToolItem(
            Icons.info_outline_rounded,
            'About Mila',
            '',
            () => showAboutDialog(
              context: context,
              applicationName: 'Mila Agent',
              applicationVersion: '2.10.23',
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              children: [
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEAE7FF),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: const Icon(Icons.ads_click_rounded, size: 34, color: Color(0xFF6558CC)),
                ),
                const SizedBox(height: 14),
                const Text('Mila Agent', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                const Text('Screen automation and task runner', style: TextStyle(color: Color(0xFF77738E))),
                const SizedBox(height: 16),
                const Divider(),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.touch_app_outlined),
                  title: Text('User-controlled automation'),
                  subtitle: Text('Clicks, gestures, task sequences and screen recognition run locally after Android permissions are granted'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.privacy_tip_outlined),
                  title: Text('Privacy'),
                  subtitle: Text('Android permission prompts remain under your control. Mila does not silently grant permissions or bypass the lock screen'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _toolGroup(String title, List<_ToolItem> items) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 15, 16, 5),
            child: Text(
              title,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
          ...items.map(
            (item) => ListTile(
              minVerticalPadding: 8,
              leading: Icon(item.icon, color: scheme.primary),
              title: Text(item.title, style: Theme.of(context).textTheme.titleMedium),
              trailing: Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
              onTap: item.onTap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(String title, String action, VoidCallback onTap) {
    return Row(
      children: [
        Expanded(child: Text(title, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    );
  }
}

class MilaNative {
  static MilaDatabase? _localDatabase;
  static MilaTaskInterpreter? _activeInterpreter;
  static int _nativeActionSequence = 0;
  static final StreamController<MilaRunSnapshot> _runUpdates =
      StreamController<MilaRunSnapshot>.broadcast();

  static Stream<MilaRunSnapshot> get runUpdates => _runUpdates.stream;
  static bool get isTaskRunning => _activeInterpreter?.isRunning ?? false;

  static void _publishRunSnapshot(MilaRunSnapshot snapshot) {
    _runUpdates.add(snapshot);
    final isActive = snapshot.status == MilaRunStatus.running ||
        snapshot.status == MilaRunStatus.paused;
    unawaited(
      _channel.invokeMethod<void>(
        'updateDartRunState',
        <String, dynamic>{
          'running': isActive,
          'paused': snapshot.status == MilaRunStatus.paused,
          'taskId': snapshot.taskId,
          'taskName': snapshot.taskName,
          'currentStep': snapshot.currentStepId.isEmpty
              ? snapshot.message
              : snapshot.currentStepId,
          'completedActions': snapshot.completedActions,
          'failedActions': snapshot.failedActions,
          'retryCount': snapshot.retryCount,
          'elapsedMs': snapshot.elapsed.inMilliseconds,
        },
      ).catchError((Object _) {}),
    );
  }

  static Future<MilaDatabase> _database() async {
    final current = _localDatabase;
    if (current != null) {
      await current.database;
      return current;
    }
    final created = MilaDatabase();
    _localDatabase = created;
    await created.database;
    return created;
  }

  /// Allows tests and alternate hosts to inject an isolated SQLite database.
  static Future<void> configureDatabase(MilaDatabase database) async {
    final previous = _localDatabase;
    _localDatabase = database;
    if (previous != null && !identical(previous, database)) {
      await previous.close();
    }
    await database.database;
  }

  static Future<void> _mergeImportedLegacyData() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('getDashboard');
    final legacy = result ?? <String, dynamic>{};
    final database = await _database();
    await database.mergeImportedTasks(
      _mapList(legacy['tasks']),
    );
    await database.mergeImportedTextGroups(
      _mapList(legacy['textGroups']),
    );
  }

  static const MethodChannel _channel = MethodChannel('mila.agent/native');
  static const EventChannel _events = EventChannel('mila.agent/events');
  static final Stream<Map<dynamic, dynamic>> _eventStream = _events
      .receiveBroadcastStream()
      .where((value) => value is Map)
      .map((value) => Map<dynamic, dynamic>.from(value as Map))
      .asBroadcastStream();
  static Stream<Map<dynamic, dynamic>> get events => _eventStream;
  static Stream<Map<dynamic, dynamic>> get selections => _eventStream.where((value) {
    final event = _text(value['event']);
    return event == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED'
        || event == 'com.mila.agent.SCREEN_AREA_PICKED'
        || event == 'com.mila.agent.SCREEN_POINT_PICKED'
        || event == 'com.mila.agent.SCREEN_IMAGE_PICKED'
        || event == 'com.mila.agent.SCREEN_TEXT_PICKED'
        || event == 'com.mila.agent.SCREEN_COLOR_PICKED'
        || event == 'com.mila.agent.SCREEN_PICK_FAILED';
  });

  static Future<Map<String, dynamic>> getAiChatSettings() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('getAiChatSettings');
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> saveAiChatSettings(
    String endpoint,
    String model,
    String token,
  ) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'saveAiChatSettings',
      <String, dynamic>{'endpoint': endpoint, 'model': model, 'token': token},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> sendAiChatMessage(
    String prompt,
    Map<String, dynamic> task,
    List<Map<String, dynamic>> actionCatalog,
  ) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'sendAiChatMessage',
      <String, dynamic>{
        'prompt': prompt,
        'task': task,
        'actionCatalog': actionCatalog,
      },
    );
    return result ?? <String, dynamic>{};
  }

  static Future<void> submitPromptResult(String variable, String value) {
    return _channel.invokeMethod<void>('submitPromptResult', <String, dynamic>{
      'variable': variable,
      'value': value,
    });
  }

  static Future<Map<String, dynamic>> dashboard() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('getDashboard');
    final nativeData = result ?? <String, dynamic>{};
    final database = await _database();
    await database.importInitialSnapshot(nativeData);
    final combined = Map<String, dynamic>.from(nativeData);
    combined['tasks'] = await database.tasks();
    combined['textGroups'] = await database.textGroups();
    combined['history'] = await database.history();
    return combined;
  }

  static Future<Map<String, dynamic>> preflightTask(String id) async {
    final database = await _database();
    final rawTask = await database.task(id);
    if (rawTask == null) {
      return <String, dynamic>{
        'canRun': false,
        'requiresScreenCapture': false,
        'issues': <Map<String, dynamic>>[
          <String, dynamic>{'code': 'missing_task', 'message': 'Automation not found'},
        ],
      };
    }
    final status = await _channel.invokeMapMethod<String, dynamic>('getDashboard') ??
        <String, dynamic>{};
    final report = TaskPreflight.inspect(
      rawTask,
      accessibilityEnabled: _bool(status['accessibilityEnabled']),
      notificationListenerEnabled: _bool(status['notificationListenerEnabled']),
    );
    return <String, dynamic>{
      'canRun': report.canRun,
      'requiresScreenCapture': report.requiresScreenCapture,
      'screenCaptureRunning': _bool(status['screenCaptureRunning']),
      'issues': report.issues.map((issue) => <String, dynamic>{
        'code': issue.code,
        'message': issue.message,
        'stepName': issue.stepName,
        'stepIndex': issue.stepIndex,
        'blocking': issue.blocking,
      }).toList(growable: false),
    };
  }

  static Future<Map<String, dynamic>> run(String id) async {
    if (_activeInterpreter?.isRunning == true) {
      return <String, dynamic>{
        'started': false,
        'message': 'Another automation is already running',
      };
    }
    final check = await preflightTask(id);
    if (check['canRun'] != true) {
      final issues = check['issues'] is List
          ? (check['issues'] as List)
              .whereType<Map>()
              .map((issue) => _text(issue['message']))
              .where((message) => message.isNotEmpty)
              .toList()
          : <String>[];
      return <String, dynamic>{
        'started': false,
        'message': issues.isEmpty ? 'Fix this automation before running it' : issues.join('\n'),
        'issues': check['issues'] ?? const <dynamic>[],
      };
    }
    if (check['requiresScreenCapture'] == true &&
        check['screenCaptureRunning'] != true) {
      return <String, dynamic>{
        'started': false,
        'requiresScreenCapture': true,
        'message': 'Screen access is required for image, text or colour recognition',
      };
    }

    final database = await _database();
    final rawTask = await database.task(id);
    if (rawTask == null) {
      return <String, dynamic>{'started': false, 'message': 'Automation not found'};
    }
    final task = MilaTask.fromJson(rawTask);
    if (!task.enabled) {
      return <String, dynamic>{'started': false, 'message': 'This automation is disabled'};
    }

    final start = DateTime.now();
    final executor = _MilaAndroidStepExecutor();
    final interpreter = MilaTaskInterpreter(
      executor: executor,
      onUpdate: _publishRunSnapshot,
    );
    _activeInterpreter = interpreter;
    MilaRunSnapshot snapshot;
    try {
      snapshot = await interpreter.run(task);
    } finally {
      if (identical(_activeInterpreter, interpreter)) {
        _activeInterpreter = null;
      }
    }

    final completedAt = snapshot.finishedAt ?? DateTime.now();
    await database.appendRunHistory(<String, dynamic>{
      'task_id': task.id,
      'task_name': task.name,
      'status': snapshot.status.name,
      'message': snapshot.message,
      'time': start.millisecondsSinceEpoch,
      'end_time': completedAt.millisecondsSinceEpoch,
      'duration_ms': snapshot.elapsed.inMilliseconds,
      'completed_actions': snapshot.completedActions,
      'failed_actions': snapshot.failedActions,
      'retry_count': snapshot.retryCount,
      'current_step_id': snapshot.currentStepId,
    });

    return <String, dynamic>{
      'started': true,
      'status': snapshot.status.name,
      'message': snapshot.message,
      'completedActions': snapshot.completedActions,
      'failedActions': snapshot.failedActions,
      'retryCount': snapshot.retryCount,
      'durationMs': snapshot.elapsed.inMilliseconds,
    };
  }

  static Future<void> pauseRun() async {
    await _activeInterpreter?.pause();
  }

  static Future<void> resumeRun() async {
    await _activeInterpreter?.resume();
  }

  static Future<void> stopRun() async {
    await _activeInterpreter?.stop();
  }

  static Future<Map<String, dynamic>> executeSingleStep(
    Map<String, dynamic> task,
    Map<String, dynamic> step,
    String requestId,
  ) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'executeSingleStep',
      <String, dynamic>{
        'task': task,
        'step': step,
        'requestId': requestId,
      },
    );
    return result ?? <String, dynamic>{'started': false};
  }

  static Future<void> cancelSingleStep() {
    return _channel.invokeMethod<void>('cancelSingleStep');
  }

  static Future<Map<String, dynamic>> evaluateSingleBranch(
    Map<String, dynamic> branch,
    String requestId,
  ) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'evaluateSingleBranch',
      <String, dynamic>{'branch': branch, 'requestId': requestId},
    );
    return result ?? <String, dynamic>{'started': false, 'matched': false};
  }

  static Future<Map<String, dynamic>> requestScreenCapture() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('requestScreenCapture');
    return result ?? <String, dynamic>{'granted': false};
  }

  static Future<void> setEnabled(String id, bool enabled) async {
    final database = await _database();
    await database.setTaskEnabled(id, enabled);
    await _channel.invokeMethod<void>(
      'setTaskEnabled',
      <String, dynamic>{'taskId': id, 'enabled': enabled},
    );
  }

  static Future<void> deleteTask(String id) async {
    final database = await _database();
    await database.deleteTask(id);
    await _channel.invokeMethod<void>('deleteTask', <String, dynamic>{'taskId': id});
  }

  static Future<Map<String, dynamic>> duplicateTask(String id) async {
    final database = await _database();
    final duplicate = await database.duplicateTask(id);
    await _channel.invokeMethod<void>(
      'saveTask',
      <String, dynamic>{'task': duplicate},
    );
    return duplicate;
  }

  static Future<void> saveTask(Map<String, dynamic> task) async {
    final currentId = _text(task['id']).trim();
    if (currentId.isEmpty) {
      task['id'] = 'task-' + DateTime.now().microsecondsSinceEpoch.toString();
    }
    final typed = MilaTask.fromJson(task).toJson();
    task
      ..clear()
      ..addAll(typed);
    final database = await _database();
    await database.saveTask(typed);
    // Temporary platform mirror: native alarms and the existing Android
    // execution service still consume the same serialized task payload.
    await _channel.invokeMethod<void>(
      'saveTask',
      <String, dynamic>{'task': typed},
    );
  }

  static Future<void> saveVariable(Map<String, dynamic> variable) {
    return _channel.invokeMethod<void>('saveVariable', <String, dynamic>{'variable': variable});
  }

  static Future<void> deleteVariable(String name) {
    return _channel.invokeMethod<void>('deleteVariable', <String, dynamic>{'name': name});
  }

  static Future<void> resetVariable(String name) {
    return _channel.invokeMethod<void>('resetVariable', <String, dynamic>{'name': name});
  }

  static Future<void> saveTextGroup(String name, List<String> items) async {
    final database = await _database();
    await database.saveTextGroup(name, items);
    await _channel.invokeMethod<void>(
      'saveTextGroup',
      <String, dynamic>{'name': name, 'items': items},
    );
  }

  static Future<int> textGroupCursor(String taskId, String listId) async {
    final database = await _database();
    return database.textGroupCursor(taskId, listId);
  }

  static Future<void> setTextGroupCursor(
    String taskId,
    String listId,
    int nextIndex,
  ) async {
    final database = await _database();
    await database.setTextGroupCursor(taskId, listId, nextIndex);
  }

  static Future<void> resetTextGroupCursor(String taskId, String listId) async {
    final database = await _database();
    await database.resetTextGroupCursor(taskId, listId);
  }

  static Future<void> deleteTextGroup(String id) async {
    final database = await _database();
    await database.deleteTextGroup(id);
    await _channel.invokeMethod<void>(
      'deleteTextGroup',
      <String, dynamic>{'id': id},
    );
  }

  static Future<void> saveAssetGroup(String name) {
    return _channel.invokeMethod<void>('saveAssetGroup', <String, dynamic>{'name': name});
  }

  static Future<void> renameAssetGroup(String oldName, String newName) {
    return _channel.invokeMethod<void>('renameAssetGroup', <String, dynamic>{'oldName': oldName, 'newName': newName});
  }

  static Future<void> deleteAssetGroup(String name) {
    return _channel.invokeMethod<void>('deleteAssetGroup', <String, dynamic>{'name': name});
  }

  static Future<void> saveRecognitionAsset(String name, String kind, String value, String group) {
    return _channel.invokeMethod<void>('saveRecognitionAsset', <String, dynamic>{
      'name': name, 'kind': kind, 'value': value, 'group': group,
    });
  }

  static Future<void> deleteRecognitionAsset(String id) {
    return _channel.invokeMethod<void>('deleteRecognitionAsset', <String, dynamic>{'id': id});
  }

  static Future<void> moveRecognitionAsset(String assetId, String group) {
    return _channel.invokeMethod<void>('moveRecognitionAsset', <String, dynamic>{'assetId': assetId, 'group': group});
  }

  static Future<void> saveFolder(String name) {
    return _channel.invokeMethod<void>('saveFolder', <String, dynamic>{'name': name});
  }

  static Future<void> deleteFolder(String name) {
    return _channel.invokeMethod<void>('deleteFolder', <String, dynamic>{'name': name});
  }

  static Future<Map<String, dynamic>> runFolder(String name) async {
    final result = await _channel.invokeMapMethod<String, dynamic>('runFolder', <String, dynamic>{'name': name});
    return result ?? <String, dynamic>{};
  }

  static Future<void> saveActionGroupTemplate(String name, List<Map<String, dynamic>> steps) {
    return _channel.invokeMethod<void>('saveActionGroupTemplate', <String, dynamic>{'name': name, 'steps': steps});
  }

  static Future<void> deleteActionGroupTemplate(String id) {
    return _channel.invokeMethod<void>('deleteActionGroupTemplate', <String, dynamic>{'id': id});
  }

  static Future<void> clearHistory() {
    return _channel.invokeMethod<void>('clearHistory');
  }

  static Future<void> resetCounters() {
    return _channel.invokeMethod<void>('resetCounters');
  }

  static Future<String> createTaskShare(String taskId, String password) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'createTaskShare',
      <String, dynamic>{'taskId': taskId, 'password': password},
    );
    return _text(result?['encrypted']);
  }

  static Future<void> shareText(String text) {
    return _channel.invokeMethod<void>('shareText', <String, dynamic>{'text': text});
  }

  static Future<Map<String, dynamic>> previewSharedTask(String content, String password) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'previewSharedTask',
      <String, dynamic>{'content': content, 'password': password},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<void> importSharedTask(
    Map<String, dynamic> task,
    List<Map<String, dynamic>> assets,
    List<String> groups,
  ) async {
    await _channel.invokeMethod<void>('importSharedTask', <String, dynamic>{
      'task': task,
      'recognitionAssets': assets,
      'assetGroups': groups,
    });
    await _mergeImportedLegacyData();
  }

  static Future<Map<String, dynamic>?> pickCmmbkArchive() {
    return _channel.invokeMapMethod<String, dynamic>('pickCmmbkArchive');
  }

  static Future<Map<String, dynamic>?> pickTextListFile() {
    return _channel.invokeMapMethod<String, dynamic>('pickTextListFile');
  }

  static Future<void> exportTextListFile(String fileName, String content) {
    return _channel.invokeMethod<void>('exportTextListFile', <String, dynamic>{
      'fileName': fileName,
      'content': content,
    });
  }

  static Future<Map<String, dynamic>> previewCmmbkUri(String uri) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'previewCmmbkUri',
      <String, dynamic>{'uri': uri},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> importCmmbkReport(String token) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'importCmmbkReport',
      <String, dynamic>{'token': token},
    );
    await _mergeImportedLegacyData();
    return result ?? <String, dynamic>{};
  }

  static Future<String> exportBackup() async {
    return await _channel.invokeMethod<String>('exportBackup') ?? '';
  }

  static Future<void> importBackup(Map<String, dynamic> backup) async {
    await _channel.invokeMethod<void>(
      'importBackup',
      <String, dynamic>{'backup': backup},
    );
    await _mergeImportedLegacyData();
  }

  static Future<Map<String, dynamic>> setApplicationSetting(String key, dynamic value) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'setApplicationSetting',
      <String, dynamic>{'key': key, 'value': value},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> saveOnlineRecognitionSettings(String endpoint, String token) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'saveOnlineRecognitionSettings',
      <String, dynamic>{'endpoint': endpoint, 'token': token},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> clearOnlineRecognitionSettings() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('clearOnlineRecognitionSettings');
    return result ?? <String, dynamic>{};
  }

  static Future<Uint8List?> pickScreenColorFrame() {
    return _channel.invokeMethod<Uint8List>('pickScreenColorFrame');
  }

  static Future<String?> pickImageTemplate() {
    return _channel.invokeMethod<String>('pickImageTemplate');
  }

  static Future<Map<String, dynamic>> pickKeepAliveWallpaper() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('pickKeepAliveWallpaper');
    return result ?? <String, dynamic>{};
  }

  static Future<void> openSystemSettings(String screen) {
    return _channel.invokeMethod<void>('openSystemSettings', <String, dynamic>{'screen': screen});
  }

  static Future<Map<String, dynamic>> setAppearanceSetting(String key, dynamic value) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'setAppearanceSetting',
      <String, dynamic>{'key': key, 'value': value},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> record() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('startRecording');
    return result ?? <String, dynamic>{};
  }

  static Future<void> stopRecording() {
    return _channel.invokeMethod<void>('stopRecording');
  }

  static Future<Map<String, dynamic>> floating() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('toggleFloating');
    return result ?? <String, dynamic>{};
  }

  static Future<void> stopAutomation() {
    return _channel.invokeMethod<void>('stopAutomation');
  }

  static Future<void> pauseAutomation() {
    return _channel.invokeMethod<void>('pauseAutomation');
  }

  static Future<void> refreshFloating() {
    return _channel.invokeMethod<void>('refreshFloating');
  }

  static Future<Map<String, dynamic>> startScreenCapture() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('startScreenCapture');
    return result ?? <String, dynamic>{};
  }

  static Future<void> stopScreenCapture() {
    return _channel.invokeMethod<void>('stopScreenCapture');
  }

  static Future<void> pickAccessibilityNode() {
    return _channel.invokeMethod<void>('pickAccessibilityNode');
  }

  static Future<Map<String, dynamic>> pickScreenArea({
    String purpose = 'area',
    String title = 'Select screen area',
  }) async {
    final value = await _channel.invokeMapMethod<String, dynamic>(
      'pickScreenArea',
      <String, dynamic>{'purpose': purpose, 'title': title},
    );
    return value ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> pickScreenPoint({
    String purpose = 'point',
  }) async {
    final value = await _channel.invokeMapMethod<String, dynamic>(
      'pickScreenPoint',
      <String, dynamic>{'purpose': purpose},
    );
    return value ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> openTargetAppPicker() async {
    final value = await _channel.invokeMapMethod<String, dynamic>('openTargetAppPicker');
    return value ?? <String, dynamic>{};
  }

}

class _MilaAndroidStepExecutor implements MilaStepExecutor {
  _MilaAndroidStepExecutor();

  final Map<String, Set<int>> _randomConsumedByTaskList =
      <String, Set<int>>{};

  String _requestId() {
    MilaNative._nativeActionSequence++;
    return 'mila-' +
        DateTime.now().microsecondsSinceEpoch.toString() +
        '-' +
        MilaNative._nativeActionSequence.toString();
  }

  Map<String, dynamic> _primitiveStep(MilaStep step) {
    final payload = step.toJson();
    for (final key in <String>[
      'microtask_steps',
      'retry_actions',
      'on_success_actions',
      'on_failure_actions',
      'else_actions',
      'branches',
      'on_fail',
      'retry_count',
      'retry_delay_ms',
      'success_to_step',
      'fail_to_step',
      'success_skip',
      'fail_skip',
      'skip',
    ]) {
      payload.remove(key);
    }
    payload['enabled'] = true;
    return payload;
  }

  @override
  Future<MilaStepResult> execute(
    MilaTask task,
    MilaStep step, {
    required int attempt,
  }) async {
    if (step.type == 'paste_text_group' || step.type == 'paste_text_group_all') {
      return _pasteOneSavedText(task, step);
    }
    return _executeAndroidPrimitive(task, step);
  }

  Future<MilaStepResult> _pasteOneSavedText(
    MilaTask task,
    MilaStep step,
  ) async {
    final reference = _text(step.fields['target']).trim();
    if (reference.isEmpty) {
      return MilaStepResult.fail('Choose a saved list first');
    }

    final database = await MilaNative._database();
    final groups = await database.textGroups();
    Map<String, dynamic>? group;
    for (final candidate in groups) {
      if (_text(candidate['id']) == reference ||
          _text(candidate['name']).toLowerCase() == reference.toLowerCase()) {
        group = candidate;
        break;
      }
    }
    if (group == null) {
      return MilaStepResult.fail('Saved list not found');
    }

    final items = (group['items'] is List ? group['items'] as List : const <dynamic>[])
        .map((item) => _text(item).trim())
        .where((item) => item.isNotEmpty)
        .toList(growable: false);
    if (items.isEmpty) return MilaStepResult.fail('Saved list is empty');

    final listId = _text(group['id'], reference);
    final randomSelection = step.fields['random_selection'] == true ||
        _int(step.fields['match_index'], 0) < 0;
    final savedJumpMode = _text(step.fields['jump_mode']).trim();
    final legacyJumpEnabled = step.fields['jump_enabled'] == true;
    final legacyJumpCount = _int(step.fields['jump_count'], 1);
    final jumpMode = savedJumpMode == 'jump1' || savedJumpMode == 'jump2'
        ? savedJumpMode
        : (legacyJumpEnabled && legacyJumpCount > 0 ? 'jump2' : 'none');

    final randomKey = task.id + '::' + listId;
    final randomConsumed = _randomConsumedByTaskList.putIfAbsent(
      randomKey,
      () => <int>{},
    );
    var selectedIndex = 0;
    var storedCursor = 0;
    if (randomSelection) {
      final candidates = MilaDatabase.availableRandomTextGroupIndices(
        items.length,
        randomConsumed,
      );
      if (candidates.isEmpty) {
        return MilaStepResult.ok('All saved list items processed');
      }
      selectedIndex = candidates[math.Random.secure().nextInt(candidates.length)];
    } else {
      storedCursor = await database.textGroupCursor(task.id, listId);
      selectedIndex = MilaDatabase.textGroupSelectionIndex(
        storedCursor,
        items.length,
        jumpMode,
      );
      if (selectedIndex >= items.length) {
        return MilaStepResult.ok('Saved list completed');
      }
    }

    final selectedText = items[selectedIndex];
    final primitive = step.copyWith(
      type: 'paste_text',
      fields: <String, dynamic>{
        ...step.fields,
        'target': selectedText,
        'enabled': true,
      },
      sequences: const <String, List<MilaStep>>{},
      branches: const <MilaActionBranch>[],
    );
    final result = await _executeAndroidPrimitive(task, primitive);
    final skipFailure = step.fields['skip_on_failure'] == true;
    if (randomSelection && (result.success || skipFailure)) {
      randomConsumed.add(selectedIndex);
    } else if (!randomSelection && (result.success || skipFailure)) {
      final nextIndex = MilaDatabase.textGroupNextIndex(
        selectedIndex,
        items.length,
        jumpMode,
      );
      await database.setTextGroupCursor(task.id, listId, nextIndex);
    }
    if (!result.success && skipFailure) {
      return MilaStepResult.ok('Skipped failed list item');
    }
    return result;
  }

  Future<MilaStepResult> _executeAndroidPrimitive(
    MilaTask task,
    MilaStep step,
  ) async {
    final requestId = _requestId();
    final completion = Completer<MilaStepResult>();
    StreamSubscription<Map<dynamic, dynamic>>? subscription;

    subscription = MilaNative.events.listen((event) {
      if (_text(event['event']) != 'com.mila.agent.SINGLE_STEP_RESULT' ||
          _text(event['request_id']) != requestId ||
          completion.isCompleted) {
        return;
      }
      completion.complete(
        _bool(event['success'])
            ? MilaStepResult.ok(_text(event['message']))
            : MilaStepResult.fail(_text(event['message'], 'The action could not be completed')),
      );
    });

    try {
      final response = await MilaNative.executeSingleStep(
        task.toJson(),
        _primitiveStep(step),
        requestId,
      );
      if (!_bool(response['started'])) {
        return MilaStepResult.fail(
          _text(response['message'], 'Android could not start this action'),
        );
      }

      final configured = _int(step.fields['timeout_ms'], 0);
      final durationMs = configured > 0
          ? (configured + 30000).clamp(30000, 1800000).toInt()
          : 1800000;
      return await completion.future.timeout(
        Duration(milliseconds: durationMs),
        onTimeout: () {
          unawaited(MilaNative.cancelSingleStep());
          return MilaStepResult.fail('The Android action did not return a result');
        },
      );
    } on PlatformException catch (error) {
      return MilaStepResult.fail(error.message ?? 'Android could not perform this action');
    } finally {
      await subscription.cancel();
    }
  }

  @override
  Future<bool> matchesBranch(MilaTask task, MilaActionBranch branch) async {
    final requestId = _requestId();
    final completion = Completer<bool>();
    late final StreamSubscription<Map<dynamic, dynamic>> subscription;
    subscription = MilaNative.events.listen((event) {
      if (_text(event['event']) != 'com.mila.agent.SINGLE_BRANCH_RESULT' ||
          _text(event['request_id']) != requestId ||
          completion.isCompleted) {
        return;
      }
      completion.complete(_bool(event['matched']));
    });
    try {
      final response = await MilaNative.evaluateSingleBranch(
        branch.toJson(),
        requestId,
      );
      if (!_bool(response['started'])) return _bool(response['matched']);
      return await completion.future.timeout(
        const Duration(seconds: 30),
        onTimeout: () => false,
      );
    } on PlatformException {
      return false;
    } finally {
      await subscription.cancel();
    }
  }

  @override
  Future<MilaTask?> loadTask(String taskId) async {
    final database = await MilaNative._database();
    final raw = await database.task(taskId);
    return raw == null ? null : MilaTask.fromJson(raw);
  }

  @override
  Future<void> cancelCurrentStep() => MilaNative.cancelSingleStep();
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
      final response = await MilaNative.sendAiChatMessage(
        prompt,
        contextTask,
        widget.actionCatalog,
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
          };
          final needsTarget = targetTypes.contains(type) &&
              step['target'] == null && step['target_text'] == null && step['x'] == null;
          if (needsTarget) {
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

  @override
  Widget build(BuildContext context) {
    final configured = _bool(_settings['configured']);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              IconButton(
                tooltip: 'AI connection settings',
                onPressed: _settingsLoading ? null : _configure,
                icon: const Icon(Icons.tune_rounded),
              ),
              Icon(
                configured ? Icons.verified_rounded : Icons.cloud_off_rounded,
                color: configured ? const Color(0xFF27856F) : const Color(0xFF9D8A51),
                size: 18,
              ),
            ],
          ),
        ),
        if (!configured)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: const Text('Connect an AI model'),
                subtitle: const Text('Use your own HTTPS endpoint and API key. Local automations do not need AI.'),
                trailing: FilledButton(
                  onPressed: _settingsLoading ? null : _configure,
                  child: const Text('Set up'),
                ),
              ),
            ),
          ),
        if (widget.tasks.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: DropdownButtonFormField<String?>(
              value: _selectedTaskId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Automation to edit',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Create a new automation')),
                ...widget.tasks.map((task) => DropdownMenuItem<String?>(
                  value: _text(task['id']),
                  child: Text(_text(task['name'], 'Untitled automation'), maxLines: 1, overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (value) => setState(() => _selectedTaskId = value),
            ),
          ),
        Expanded(
          child: _messages.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.auto_awesome_rounded, size: 36, color: Color(0xFF7568D9)),
                        SizedBox(height: 12),
                        Text('Describe an automation', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                        SizedBox(height: 6),
                        Text(
                          'AI can draft or edit the same ordered actions used by Automation. Review the plan before opening it in the editor.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  itemCount: _messages.length + (_draft == null ? 0 : 1),
                  itemBuilder: (context, index) {
                    if (_draft != null && index == _messages.length) {
                      final steps = _mapList(_draft!['steps']);
                      final needsPick = steps.where((step) {
                        final type = _text(step['type']);
                        const targetTypes = <String>{
                          'tap', 'tap_text', 'tap_button', 'repeat_click', 'random_tap',
                          'area_click', 'if_image', 'tap_image', 'if_color', 'tap_color',
                          'if_ocr_text', 'tap_ocr_text',
                        };
                        return targetTypes.contains(type) &&
                            step['target'] == null && step['target_text'] == null && step['x'] == null;
                      }).length;
                      return Card(
                        margin: const EdgeInsets.only(top: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                const Icon(Icons.fact_check_outlined, color: Color(0xFF6558CC)),
                                const SizedBox(width: 8),
                                Expanded(child: Text(_text(_draft!['name']), style: const TextStyle(fontWeight: FontWeight.w800))),
                              ]),
                              const SizedBox(height: 8),
                              Text(steps.length.toString() + ' actions · ' +
                                  (needsPick == 0 ? 'targets configured' : needsPick.toString() + ' targets need picking')),
                              const SizedBox(height: 10),
                              ...steps.take(8).map((step) => ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.drag_indicator_rounded, size: 18),
                                title: Text(_text(step['type']).replaceAll('_', ' ')),
                                subtitle: Text(_text(step['target_text'], needsPick == 0 ? 'Review in editor' : 'Select target in editor')),
                              )),
                              SizedBox(
                                width: double.infinity,
                                child: FilledButton.icon(
                                  onPressed: _applyDraft,
                                  icon: const Icon(Icons.edit_note_rounded),
                                  label: const Text('Review in Automation'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final message = _messages[index];
                    final isUser = message['role'] == 'user';
                    return Align(
                      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        constraints: const BoxConstraints(maxWidth: 340),
                        margin: const EdgeInsets.only(bottom: 9),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isUser ? const Color(0xFFEAE7FF) : Theme.of(context).colorScheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(15),
                        ),
                        child: Text(message['content'] ?? ''),
                      ),
                    );
                  },
                ),
        ),
        if (_loading) const LinearProgressIndicator(minHeight: 2),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    controller: _composer,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Describe what you want to automate',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _loading ? null : _send,
                  icon: const Icon(Icons.arrow_upward_rounded),
                  tooltip: 'Send',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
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
  late final TextEditingController _successActions;
  late final TextEditingController _failureActions;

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
    _successActions = TextEditingController(text: _pretty(_task['on_task_success_actions'] ?? <dynamic>[]));
    _failureActions = TextEditingController(text: _pretty(_task['on_task_failure_actions'] ?? <dynamic>[]));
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
    _successActions.dispose();
    _failureActions.dispose();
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
    List<dynamic> successActions;
    List<dynamic> failureActions;
    try {
      successActions = jsonDecode(_successActions.text) as List<dynamic>;
      failureActions = jsonDecode(_failureActions.text) as List<dynamic>;
    } catch (_) {
      _showMessage(context, 'Task success/failure actions must be valid JSON arrays');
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
    _task['on_task_success_actions'] = successActions;
    _task['on_task_failure_actions'] = failureActions;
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
                  const Text('Task settings', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _folder,
                    decoration: const InputDecoration(
                      labelText: 'Folder',
                      prefixIcon: Icon(Icons.folder_outlined),
                    ),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enabled'),
                    value: enabled,
                    onChanged: (value) => setSheetState(() => enabled = value),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Favourite'),
                    value: favorite,
                    onChanged: (value) => setSheetState(() => favorite = value),
                  ),
                  const Divider(height: 8),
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
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Infinity'),
                    value: repeatUntilStopped,
                    onChanged: (value) => setSheetState(() => repeatUntilStopped = value),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Run once each day'),
                    value: dailyRequired,
                    onChanged: (value) => setSheetState(() => dailyRequired = value),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Notify when finished'),
                    value: notifyResult,
                    onChanged: (value) => setSheetState(() => notifyResult = value),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Save screenshot in History'),
                    value: saveScreenshot,
                    onChanged: (value) => setSheetState(() => saveScreenshot = value),
                  ),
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
      });
    }
  }

  Widget _taskSwitch(String label, bool value, ValueChanged<bool> change) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontSize: 13)),
      value: value,
      onChanged: change,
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
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _name,
          textInputAction: TextInputAction.done,
          maxLines: 1,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          decoration: const InputDecoration(
            hintText: 'Automation name',
            border: InputBorder.none,
            isDense: true,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Undo',
            onPressed: () => _stepListKey.currentState?._undo(),
            icon: const Icon(Icons.undo_rounded),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: () => _stepListKey.currentState?._redo(),
            icon: const Icon(Icons.redo_rounded),
          ),
          IconButton(
            tooltip: 'Task settings',
            onPressed: _showTaskSettings,
            icon: const Icon(Icons.tune_rounded),
          ),
          IconButton(
            tooltip: 'Save automation',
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
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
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
    for (final action in _catalog) {
      if (_text(action['type']) == type) return _text(action['label'], type);
    }
    return type.replaceAll('_', ' ');
  }

  String _summary(Map<String, dynamic> step) {
    final type = _text(step['type']).toLowerCase();
    String value;
    if (type == 'paste_text_group' || type == 'paste_text_group_all') {
      value = _text(step['target']).trim().isNotEmpty ? 'Text list selected' : 'Choose a saved list';
    } else {
      final target = _text(step['target']).trim();
      final hasPoint = step['x'] is num && step['y'] is num;
      final hasArea = hasPoint && step['x2'] is num && step['y2'] is num;
      if (target.isNotEmpty) {
        value = target;
      } else if (type == 'area_click' || type == 'random_tap') {
        value = hasArea ? 'Screen area selected' : 'Pick an area';
      } else if (type == 'swipe' || type == 'drag') {
        value = hasArea ? 'Path selected' : 'Pick a path';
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

  Future<String?> _chooseActionType() async {
    final search = TextEditingController();
    try {
      return await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (sheetContext) => StatefulBuilder(
          builder: (context, setSheetState) {
            final filtered = _catalog.where((item) {
              final label = _text(item['label']).toLowerCase();
              final type = _text(item['type']).toLowerCase();
              final query = search.text.trim().toLowerCase();
              return query.isEmpty || label.contains(query) || type.contains(query);
            }).toList();
            return SafeArea(
              child: SizedBox(
                height: MediaQuery.of(context).size.height * .78,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Add', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: search,
                        onChanged: (_) => setSheetState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Search actions',
                          prefixIcon: const Icon(Icons.search_rounded),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: filtered.isEmpty
                            ? const Center(child: Text('No matching actions'))
                            : ListView.separated(
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final item = filtered[index];
                                  final type = _text(item['type']);
                                  return ListTile(
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                    leading: CircleAvatar(
                                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                                      child: Icon(
                                        _actionIcon(type),
                                        color: Theme.of(context).colorScheme.onPrimaryContainer,
                                        size: 19,
                                      ),
                                    ),
                                    title: Text(_text(item['label'], type),
                                      style: const TextStyle(fontWeight: FontWeight.w700)),
                                    trailing: const Icon(Icons.add_circle_outline_rounded),
                                    onTap: () => Navigator.of(sheetContext).pop(type),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      search.dispose();
    }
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
            const ListTile(title: Text('Import actions from task')),
            ...candidates.map((task) => ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: Text(_text(task['name'], 'Untitled task')),
              subtitle: Text(_mapList(task['steps']).length.toString() + ' actions'),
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
            const ListTile(title: Text('Import action group')),
            ..._templates.map((item) => ListTile(
              leading: const Icon(Icons.library_add_rounded),
              title: Text(_text(item['name'], 'Action group')),
              subtitle: Text(_mapList(item['steps']).length.toString() + ' actions'),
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

  Widget _buildStepCard(
    int index,
    ColorScheme scheme, {
    bool grouped = false,
    int dragIndex = 0,
  }) {
    final step = _steps[index];
    final stepId = _text(step['id'], 'action-' + index.toString());
    final expansionController = _tileControllerFor(stepId);
    final type = _text(step['type'], 'reference_unsupported');
    final enabled = _bool(step['enabled'], true);
    final selected = _selected.contains(index);
    final trailing = <Widget>[
      Switch.adaptive(
        value: enabled,
        onChanged: (value) => setState(() {
          _recordUndo();
          step['enabled'] = value;
        }),
      ),
      if (grouped) ...[
        IconButton(
          tooltip: 'Move up',
          visualDensity: VisualDensity.compact,
          onPressed: index > 0 &&
                  _text(_steps[index - 1]['group_name']).trim() == _text(step['group_name']).trim()
              ? () => _moveGroupedStep(index, -1)
              : null,
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
        ),
        IconButton(
          tooltip: 'Move down',
          visualDensity: VisualDensity.compact,
          onPressed: index + 1 < _steps.length &&
                  _text(_steps[index + 1]['group_name']).trim() == _text(step['group_name']).trim()
              ? () => _moveGroupedStep(index, 1)
              : null,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
        ),
      ] else
        ReorderableDragStartListener(
          index: dragIndex,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.drag_indicator_rounded, color: scheme.onSurfaceVariant),
          ),
        ),
    ];
    return Card(
      key: ValueKey<String>('step-' + stepId),
      margin: EdgeInsets.only(bottom: grouped ? 6 : 8, left: grouped ? 8 : 0, right: grouped ? 8 : 0),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        controller: expansionController,
        onExpansionChanged: (expanded) {
          if (expanded) {
            final previous = _expandedStepId;
            _expandedStepId = stepId;
            if (previous != null && previous != stepId) {
              _tileControllers[previous]?.collapse();
            }
          } else if (_expandedStepId == stepId) {
            _expandedStepId = null;
          }
        },
        tilePadding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
        childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
        leading: Semantics(
          button: true,
          selected: selected,
          label: selected ? 'Deselect step ' + (index + 1).toString() : 'Select step ' + (index + 1).toString(),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: () => _toggleSelected(index),
            onLongPress: () => _toggleSelected(index),
            child: CircleAvatar(
              radius: 18,
              backgroundColor: selected ? scheme.secondaryContainer : scheme.primaryContainer,
              foregroundColor: selected ? scheme.onSecondaryContainer : scheme.onPrimaryContainer,
              child: selected
                  ? const Icon(Icons.check_rounded, size: 20)
                  : Text(
                      (index + 1).toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                    ),
            ),
          ),
        ),
        title: Row(
          children: [
            Icon(_actionIcon(type), size: 20, color: scheme.primary),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                _label(type),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: enabled ? scheme.onSurface : scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
        subtitle: Text(
          _summary(step),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: trailing),
        children: [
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
              setState(() => _steps[index] = _copyMap(updated));
              expansionController.collapse();
              _expandedStepId = null;
            },
          ),
        ],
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
    return Card(
      key: ValueKey<String>('group-' + name + '-' + firstId),
      margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: Icon(Icons.folder_copy_rounded, color: scheme.primary),
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(count.toString() + (count == 1 ? ' step' : ' steps')),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch.adaptive(
              value: allEnabled,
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
          Material(
            color: scheme.secondaryContainer,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      selectedCount.toString(),
                      style: TextStyle(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy',
                    onPressed: _copySelected,
                    icon: const Icon(Icons.copy_rounded),
                  ),
                  IconButton(
                    tooltip: 'Duplicate',
                    onPressed: _duplicateSelected,
                    icon: const Icon(Icons.control_point_duplicate_rounded),
                  ),
                  IconButton(
                    tooltip: 'Paste',
                    onPressed: _copiedSteps.isEmpty ? null : _pasteCopied,
                    icon: const Icon(Icons.content_paste_rounded),
                  ),
                  IconButton(
                    tooltip: 'Move up',
                    onPressed: () => _moveSelected(-1),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                  IconButton(
                    tooltip: 'Move down',
                    onPressed: () => _moveSelected(1),
                    icon: const Icon(Icons.arrow_downward_rounded),
                  ),
                  IconButton(
                    tooltip: 'Replace',
                    onPressed: _replaceSelected,
                    icon: const Icon(Icons.swap_horiz_rounded),
                  ),
                  IconButton(
                    tooltip: 'Enable',
                    onPressed: () => _batchSet('enabled', true),
                    icon: const Icon(Icons.check_circle_outline_rounded),
                  ),
                  IconButton(
                    tooltip: 'Disable',
                    onPressed: () => _batchSet('enabled', false),
                    icon: const Icon(Icons.do_not_disturb_on_outlined),
                  ),
                  IconButton(
                    tooltip: 'Create group',
                    onPressed: _createGroupFromSelection,
                    icon: const Icon(Icons.create_new_folder_outlined),
                  ),
                  IconButton(
                    tooltip: 'Delete',
                    onPressed: _deleteSelected,
                    icon: const Icon(Icons.delete_outline_rounded),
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
                        'Add your first step',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                )
              : ReorderableListView.builder(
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
              label: const Text('Add'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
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
  late TextEditingController _extras;
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  final Map<String, bool> _switchValues = <String, bool>{};
  String _jumpMode = 'none';
  late List<Map<String, dynamic>> _recognitionAssets;
  late List<String> _recognitionGroups;
  String? _error;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;

  static const Map<String, String> _fieldLabels = <String, String>{
    'target': 'Target · text · URL · package · task ID',
    'x': 'X / left',
    'y': 'Y / top',
    'x2': 'End X / right',
    'y2': 'End Y / bottom',
    'before_delay_ms': 'Delay before action · ms',
    'delay_ms': 'Delay after action · ms',
    'duration_ms': 'Duration · ms',
    'repeat_count': 'Action repeat count',
    'prompt_timeout_seconds': 'Manual prompt timeout · seconds',
    'min_ms': 'Minimum interval · ms',
    'max_ms': 'Maximum interval · ms',
    'count': 'Repeat / loop count',
    'var_name': 'Variable name',
    'value': 'Value · text · JSON or notification body',
    'choice_source_variable': 'Options source variable',
    'builtin_name': 'Built-in variable',
    'counter_key': 'Counter name',
    'counter_operation': 'Counter operation',
    'counter_scope': 'Counter scope · task / global',
    'counter_unit': 'Counter unit',
    'counter_amount_expression': 'Counter amount expression',
    'color': 'Color · hex or source selector',
    'tolerance': 'Color tolerance',
    'width': 'Width',
    'height': 'Height',
    'image_uri': 'Image template URI',
    'threshold': 'Image match threshold',
    'recognition_precision': 'Recognition precision',
    'recognition_script': 'Recognition script',
    'recognition_repeat_mode': 'Recognition repeat mode',
    'recognition_repeat_count': 'Recognition repeat count',
    'view_id': 'Button resource ID',
    'description': 'Accessibility content description',
    'target_package': 'Target app package',
    'target_class': 'Target widget class',
    'match_index': 'Match index',
    'match_mode': 'Match mode',
    'operator': 'Comparison operator',
    'value_type': 'Value type',
    'on_fail': 'Failure handling',
    'success_skip': 'Success skip count',
    'fail_skip': 'Failure skip count',
    'to_step': 'Jump destination step',
    'success_to_step': 'Success destination step',
    'fail_to_step': 'Failure destination step',
    'retry_count': 'Retry count',
    'retry_delay_ms': 'Retry delay · ms',
    'random_offset': 'Random offset · pixels',
    'interval_ms': 'Interval / polling · ms',
    'notification_title': 'Notification title',
    'duration_seconds': 'Duration · seconds',
    'timeout_ms': 'Timeout · ms',
    'poll_ms': 'Polling interval · ms',
    'status_var': 'HTTP status output variable',
    'http_method': 'HTTP method',
    'http_headers': 'HTTP headers · JSON object',
    'package': 'Target package',
    'group_name': 'Action group',
    'points': 'Multi-touch points · JSON array',
    'fingers': 'Multi-finger paths · JSON array',
    'recognition_region': 'Recognition region · JSON object',
    'microtask_steps': 'Inline action sequence · JSON array',
    'retry_actions': 'Retry actions · JSON array',
    'on_success_actions': 'Follow-up on success · JSON array',
    'on_failure_actions': 'Follow-up on failure · JSON array',
    'else_actions': 'Else actions · JSON array',
    'branches': 'Conditional branches · JSON array',
    'reference_warning': 'Reference warning',
    'sequential': 'Process one item per loop and save progress',
    'random_selection': 'Random message',
    'jump_enabled': 'Enable jump',
    'skip_on_failure': 'Skip failed items and continue',
  };

  static const List<String> _fieldKeys = <String>[
    'target', 'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms',
    'duration_ms', 'repeat_count', 'prompt_timeout_seconds', 'min_ms',
    'max_ms', 'count', 'var_name', 'value', 'choice_source_variable',
    'builtin_name', 'counter_key', 'counter_operation', 'counter_scope',
    'counter_unit', 'counter_amount_expression', 'color', 'tolerance',
    'width', 'height', 'image_uri', 'threshold', 'recognition_precision',
    'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count',
    'view_id', 'description', 'target_package', 'target_class', 'match_index',
    'match_mode', 'operator', 'value_type', 'on_fail', 'success_skip',
    'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count',
    'retry_delay_ms', 'random_offset', 'interval_ms', 'notification_title',
    'duration_seconds', 'timeout_ms', 'poll_ms', 'status_var', 'http_method',

    'recognition_region', 'microtask_steps', 'retry_actions',
    'on_success_actions', 'on_failure_actions', 'else_actions', 'branches',
  ];

  static const List<String> _boolKeys = <String>[
    'enabled', 'preview_only', 'allow_network', 'allow_broadcast',
    'allow_intent_uri', 'variable_persistent', 'use_variable_options',
    'save_failure_screenshot', 'sound', 'vibrate', 'is_random',
    'sequential', 'random_selection', 'jump_enabled', 'skip_on_failure',
  ];

  static const Set<String> _numberKeys = <String>{
    'x', 'y', 'x2', 'y2', 'before_delay_ms', 'delay_ms', 'duration_ms',
    'repeat_count', 'prompt_timeout_seconds', 'min_ms', 'max_ms', 'count',
    'tolerance', 'width', 'height', 'threshold', 'recognition_repeat_count',
    'match_index', 'success_skip', 'fail_skip', 'to_step', 'success_to_step',
    'fail_to_step', 'retry_count', 'retry_delay_ms', 'random_offset',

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
    _type = widget.initialType;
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
    final savedJumpMode = _text(_step['jump_mode']).trim();
    _jumpMode = savedJumpMode == 'jump1' || savedJumpMode == 'jump2'
        ? savedJumpMode
        : (_bool(_step['jump_enabled']) && _int(_step['jump_count'], 1) > 0
            ? 'jump2'
            : 'none');
    if (_switchValues['random_selection'] == true) _jumpMode = 'none';
    _switchValues['jump_enabled'] = _jumpMode != 'none';
    _selectionSubscription = MilaNative.selections.listen(_handleSelection);
    final extra = <String, dynamic>{};
    for (final entry in _step.entries) {
      if (entry.key == 'cursor_variable' || entry.key == 'jump_count') continue;
      if (!_fieldKeys.contains(entry.key) && !_boolKeys.contains(entry.key) && entry.key != 'id' && entry.key != 'type') {
        extra[entry.key] = entry.value;
      }
    }
    _extras = TextEditingController(text: _pretty(extra));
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
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      final left = _int(event['area_left']);
      final top = _int(event['area_top']);
      final right = _int(event['area_right']);
      final bottom = _int(event['area_bottom']);
      if (_type == 'area_click' || _type == 'random_tap' || _type == 'swipe' || _type == 'drag') {
        _controllers['x']?.text = left.toString();
        _controllers['y']?.text = top.toString();
        _controllers['x2']?.text = right.toString();
        _controllers['y2']?.text = bottom.toString();
        if (event['screen_width_px'] != null) _step['screen_width_px'] = _int(event['screen_width_px']);
        if (event['screen_height_px'] != null) _step['screen_height_px'] = _int(event['screen_height_px']);
      } else {
        _step['recognition_region'] = <String, dynamic>{
          'left': left,
          'top': top,
          'right': right,
          'bottom': bottom,
        };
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
    _extras.dispose();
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
      'wait_button': 'Wait for button',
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
    return keys.map((key) {
      final isJson = _jsonKeys.contains(key);
      final multiline = isJson || key == 'value' || key == 'target' || key == 'http_headers';
      final label = _actionFieldLabel(key);
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: Color(0xFF6F6A82),
              ),
            ),
            const SizedBox(height: 5),
            TextField(
              controller: _controllers[key],
              minLines: multiline ? 2 : 1,
              maxLines: multiline ? 5 : 1,
              keyboardType: _numberKeys.contains(key) ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
              decoration: InputDecoration(
                alignLabelWithHint: multiline,
                border: const OutlineInputBorder(),
              ),
            ),
          ],
        ),
      );
    }).toList();
  }

  List<Widget> _switches(Iterable<String> keys) {
    return keys.map<Widget>((key) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_fieldLabels[key] ?? key),
      value: _switchValues[key] ?? false,
      onChanged: (value) => setState(() {
        _switchValues[key] = value;
        if (key == 'random_selection' && value) {
          _jumpMode = 'none';
          _switchValues['jump_enabled'] = false;
        }
      }),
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

  Future<void> _pickVisibleTarget() async {
    if (!await _ensureAccessibilityAccess(context) || !mounted) return;
    try {
      Map<String, dynamic> request = <String, dynamic>{};
      if (_type.contains('color')) {
        request = await MilaNative.pickScreenArea(purpose: 'color', title: 'Pick colour');
      } else if (_type.contains('image')) {
        request = await MilaNative.pickScreenArea(purpose: 'image', title: 'Pick image');
      } else if (_type.contains('ocr') || _type == 'find_text' || _type == 'text_recognition') {
        request = await MilaNative.pickScreenArea(purpose: 'text', title: 'Pick text');
      } else if (_type == 'area_click' || _type == 'random_tap' || _type == 'swipe' || _type == 'drag') {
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

  String _textGroupCursorName(String groupId) {
    String slug(String value, String fallback) {
      final normalized = value.toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+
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

  String _textGroupCursorName(String groupId) {
    String slug(String value, String fallback) {
      final normalized = value.toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
          .replaceAll(RegExp(r'^_+|_+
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
            child: ListTile(
              title: Text(_text(group['name'], 'Text group')),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
            ),
          )).toList(),
        ),
      );
      if (selected == null || !mounted) return;
      final id = _text(selected['id'], _text(selected['name']));
      _controllers['target']?.text = id;
      _controllers['cursor_variable']?.text = _textGroupCursorName(id);
      if (mounted) _showMessage(context, 'Text group selected · ${_mapList(selected['items']).length} items');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not load text groups: ' + error.toString());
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
          child: ListTile(
            title: Text(_text(item['name'], 'Recognition resource')),
            subtitle: Text(_text(item['kind']) + ' · ' + _text(item['asset_group'], 'Default')),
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
    String kind = 'button';
    String value = _controllers['target']?.text.trim() ?? '';
    if (type.contains('image')) {
      kind = 'image';
      value = _controllers['image_uri']?.text.trim() ?? '';
    } else if (type.contains('color')) {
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
      final selected = current <= 1000
          ? '1 s'
          : current <= 2000
              ? '2 s'
              : current <= 5000
                  ? '5 s'
                  : '10 s';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Wait time', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '1 s', label: Text('1 s')),
              ButtonSegment(value: '2 s', label: Text('2 s')),
              ButtonSegment(value: '5 s', label: Text('5 s')),
              ButtonSegment(value: '10 s', label: Text('10 s')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const milliseconds = <String, String>{
                '1 s': '1000',
                '2 s': '2000',
                '5 s': '5000',
                '10 s': '10000',
              };
              _controllers['duration_ms']?.text = milliseconds[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    final isClick = _type.contains('tap') || _type.contains('click') ||
        _type.contains('press') || _type == 'swipe' || _type == 'drag';
    if (!isClick) return null;
    final intervalKey = _type == 'repeat_click' || _type == 'area_click'
        ? 'interval_ms'
        : 'delay_ms';
    final current = _int(_controllers[intervalKey]?.text, 90);
    final selected = current <= 60 ? 'Fast' : current >= 150 ? 'Slow' : 'Normal';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Speed', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Fast', label: Text('Fast')),
            ButtonSegment(value: 'Normal', label: Text('Normal')),
            ButtonSegment(value: 'Slow', label: Text('Slow')),
          ],
          selected: <String>{selected},
          onSelectionChanged: (values) {
            const milliseconds = <String, String>{
              'Fast': '45',
              'Normal': '90',
              'Slow': '180',
            };
            _controllers[intervalKey]?.text = milliseconds[values.first]!;
            setState(() {});
          },
        ),
      ],
    );
  }

  Widget? _friendlyMatchPreset() {
    if (_type.contains('image')) {
      final raw = num.tryParse(_controllers['threshold']?.text ?? '') ?? 0.82;
      final selected = raw < 0.75 ? 'Flexible' : raw < 0.9 ? 'Balanced' : 'Exact';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Match', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Flexible', label: Text('Flexible')),
              ButtonSegment(value: 'Balanced', label: Text('Balanced')),
              ButtonSegment(value: 'Exact', label: Text('Exact')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const thresholds = <String, String>{
                'Flexible': '0.68',
                'Balanced': '0.82',
                'Exact': '0.94',
              };
              _controllers['threshold']?.text = thresholds[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    if (_type.contains('color')) {
      final raw = _int(_controllers['tolerance']?.text, 20);
      final selected = raw >= 35 ? 'Similar' : raw >= 12 ? 'Balanced' : 'Exact';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Colour match', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Similar', label: Text('Similar')),
              ButtonSegment(value: 'Balanced', label: Text('Balanced')),
              ButtonSegment(value: 'Exact', label: Text('Exact')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const tolerances = <String, String>{
                'Similar': '45',
                'Balanced': '20',
                'Exact': '6',
              };
              _controllers['tolerance']?.text = tolerances[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    if (_type.contains('text') || _type.contains('ocr')) {
      final raw = (_controllers['match_mode']?.text ?? 'contains').toLowerCase();
      final selected = raw == 'exact' ? 'Exact' : raw == 'any' ? 'Any text' : 'Contains';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Text match', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Contains', label: Text('Contains')),
              ButtonSegment(value: 'Exact', label: Text('Exact')),
              ButtonSegment(value: 'Any text', label: Text('Any text')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const modes = <String, String>{
                'Contains': 'contains',
                'Exact': 'exact',
                'Any text': 'any',
              };
              _controllers['match_mode']?.text = modes[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    return null;
  }

  Widget? _friendlyTapCountPreset() {
    if (_type != 'repeat_click' && _type != 'area_click') return null;
    final raw = int.tryParse(_controllers['count']?.text ?? '') ?? 1;
    final options = const <int>[1, 3, 5, 10];
    final selected = options.contains(raw) ? raw : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Taps per target', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 1, label: Text('1')),
            ButtonSegment(value: 3, label: Text('3')),
            ButtonSegment(value: 5, label: Text('5')),
            ButtonSegment(value: 10, label: Text('10')),
          ],
          selected: <int>{selected},
          onSelectionChanged: (values) => setState(() {
            _controllers['count']?.text = values.first.toString();
          }),
        ),
      ],
    );
  }

  Widget _stepDestination(String key, String label) {
    final current = int.tryParse(_controllers[key]?.text ?? '');
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('Continue normally')),
      ...widget.availableSteps.asMap().entries.map((entry) {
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
    if (_type == 'paste_text_group' || _type == 'paste_text_group_all') {
      if (_switchValues['random_selection'] == true) _jumpMode = 'none';
      _switchValues['jump_enabled'] = _jumpMode != 'none';
    }
    for (final key in _boolKeys) {
      changed[key] = _switchValues[key] ?? false;
    }
    try {
      final extra = jsonDecode(_extras.text.trim().isEmpty ? '{}' : _extras.text) as Map;
      for (final entry in extra.entries) {
        if (_fieldKeys.contains(entry.key) || _boolKeys.contains(entry.key) || entry.key == 'id' || entry.key == 'type') continue;
        changed[entry.key.toString()] = entry.value;
      }
    } catch (_) {
      setState(() => _error = 'Advanced fields must be a valid JSON object');
      return;
    }
    if (_type == 'repeat_click') {
      if (!_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'A repeat click needs a numeric X and Y target');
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
    if (_type == 'area_click' || _type == 'random_tap') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) ||
          (changed['x2'] as num) <= (changed['x'] as num) ||
          (changed['y2'] as num) <= (changed['y'] as num)) {
        setState(() => _error = 'Select a valid rectangle with right > left and bottom > top');
        return;
      }
      if (_type == 'area_click') {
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
    if (_type == 'tap' || _type == 'double_tap' || _type == 'long_press') {
      if (!_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'This action needs numeric X and Y screen coordinates');
        return;
      }
    }
    if (_type == 'swipe') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2'])) {
        setState(() => _error = 'A swipe needs numeric start and end coordinates');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 0) < 100) {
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
      changed['sequential'] = true;
      changed['jump_mode'] = changed['random_selection'] == true ? 'none' : _jumpMode;
      changed['jump_enabled'] = changed['jump_mode'] != 'none';
      changed.remove('cursor_variable');
      changed.remove('jump_count');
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
      if (steps is! List || steps.isEmpty || steps.length > 500) {
        setState(() => _error = 'A microtask needs 1–500 valid action objects');
        return;
      }
    }
    widget.onSaved(changed);
  }

  @override
  Widget build(BuildContext context) {
    final basic = <String>['group_name', 'prompt_timeout_seconds'];
    // Coordinates and tap counts are controlled by the shared picker and visual presets.
    final gesture = <String>['fingers'];
    final variables = <String>['var_name', 'value', 'choice_source_variable', 'builtin_name', 'variable_persistent', 'counter_key', 'counter_operation', 'counter_scope', 'counter_unit', 'counter_amount_expression'];
    final integrations = <String>['notification_title', 'duration_seconds', 'http_method', 'http_headers', 'status_var', 'package'];
    final needsPicker = _type.contains('tap') || _type.contains('click') || _type.contains('press') ||
        _type.contains('swipe') || _type.contains('drag') || _type.contains('scroll') ||
        _type.contains('image') || _type.contains('color') || _type.contains('ocr') ||
        _type == 'find_text' || _type == 'text_recognition';
    final hasSelectedPoint = _controllers['x']?.text.trim().isNotEmpty == true &&
        _controllers['y']?.text.trim().isNotEmpty == true;
    final hasSelectedArea = hasSelectedPoint &&
        _controllers['x2']?.text.trim().isNotEmpty == true &&
        _controllers['y2']?.text.trim().isNotEmpty == true;
    final selectedTargetLabel = _controllers['target']?.text.trim().isNotEmpty == true
        ? _controllers['target']!.text
        : _type == 'area_click' || _type == 'random_tap'
            ? (hasSelectedArea ? 'Screen area selected' : 'No area selected')
            : _type == 'swipe' || _type == 'drag'
                ? (hasSelectedArea ? 'Path selected' : 'No path selected')
                : hasSelectedPoint
                    ? 'Screen target selected'
                    : _type.contains('image')
                        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'No image selected')
                        : _type.contains('color')
                            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'No colour selected')
                            : 'No target selected';
    final hasSelectedTarget = hasSelectedPoint ||
        _controllers['target']?.text.trim().isNotEmpty == true ||
        _controllers['image_uri']?.text.trim().isNotEmpty == true ||
        _controllers['color']?.text.trim().isNotEmpty == true;

    final friendlyTiming = _friendlyTimingPreset();
    final friendlyMatch = _friendlyMatchPreset();
    final friendlyCount = _friendlyTapCountPreset();
    final imageUri = _controllers['image_uri']?.text.trim() ?? '';
    final colorValue = _controllers['color']?.text.trim() ?? '';
    final hasColorSample = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colorValue);
    final selectedColor = hasColorSample
        ? Color(int.parse('FF' + colorValue.substring(1), radix: 16))
        : null;
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
              if (needsPicker) ...[
                FilledButton.tonalIcon(
                  onPressed: _pickVisibleTarget,
                  icon: const Icon(Icons.center_focus_strong_rounded),
                  label: const Text('Pick'),
                ),
                const SizedBox(height: 8),
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      _type.contains('image')
                          ? Icons.image_outlined
                          : _type.contains('color')
                              ? Icons.palette_outlined
                              : _type.contains('text') || _type.contains('ocr')
                                  ? Icons.text_fields_rounded
                                  : Icons.touch_app_rounded,
                    ),
                    title: Text(
                      selectedTargetLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: hasSelectedTarget
                        ? Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary)
                        : null,
                  ),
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
              if (friendlyCount != null) ...[
                const SizedBox(height: 12),
                friendlyCount,
              ],
              if (_type.contains('text') || _type.contains('ocr')) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _controllers['target'],
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Text to match',
                    prefixIcon: Icon(Icons.text_fields_rounded),
                  ),
                ),
              ],
              if (_type.contains('image') && imageUri.startsWith('file:')) ...[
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
              if (_type.contains('color') && selectedColor != null) ...[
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
              if (_type == 'paste_text_group' || _type == 'paste_text_group_all')
                ExpansionTile(
                  title: const Text('Paste options'),
                  initiallyExpanded: false,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _chooseTextGroup,
                            icon: const Icon(Icons.list_alt_rounded),
                            label: const Text('Choose saved list'),
                          ),
                          ..._switches(const <String>['random_selection']),
                          const SizedBox(height: 8),
                          SegmentedButton<String>(
                            segments: const <ButtonSegment<String>>[
                              ButtonSegment<String>(
                                value: 'none',
                                label: Text('In order'),
                                icon: Icon(Icons.sort_rounded),
                              ),
                              ButtonSegment<String>(
                                value: 'jump1',
                                label: Text('Jump 1'),
                                icon: Icon(Icons.filter_1_rounded),
                              ),
                              ButtonSegment<String>(
                                value: 'jump2',
                                label: Text('Jump 2'),
                                icon: Icon(Icons.filter_2_rounded),
                              ),
                            ],
                            selected: <String>{
                              _switchValues['random_selection'] == true ? 'none' : _jumpMode,
                            },
                            onSelectionChanged: _switchValues['random_selection'] == true
                                ? null
                                : (values) => setState(() {
                                      _jumpMode = values.first;
                                      _switchValues['jump_enabled'] = _jumpMode != 'none';
                                    }),
                          ),
                          if (_switchValues['random_selection'] != true && _jumpMode != 'none')
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: Text(
                                _jumpMode == 'jump1' ? '1, 3, 5, 7 …' : '2, 4, 6, 8 …',
                                style: const TextStyle(fontSize: 11, color: Color(0xFF77738E)),
                              ),
                            ),
                          ..._switches(const <String>['skip_on_failure']),
                          OutlinedButton.icon(
                            onPressed: _resetTextGroupProgress,
                            icon: const Icon(Icons.restart_alt_rounded, size: 17),
                            label: const Text('Reset progress'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ExpansionTile(
                title: const Text('More'),
                initiallyExpanded: false,
                children: [
                  ExpansionTile(title: const Text('Timing and repeat'), children: _fields(basic)),
                  ExpansionTile(title: const Text('Gesture settings'), children: _fields(gesture)),
                  ExpansionTile(title: const Text('Recognition settings'), children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_type.contains('image'))
                          OutlinedButton.icon(
                            onPressed: _pickImageTemplate,
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('From device'),
                          ),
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
                    ..._switches(['preview_only']),
                  ]),
                  ExpansionTile(title: const Text('Variables'), children: [
                    ..._fields(variables.where((key) => key != 'variable_persistent')),
                    ..._switches(['variable_persistent', 'use_variable_options']),
                  ]),
                  ExpansionTile(title: const Text('If success / If failed'), children: [
                    _stepOutcomeSettings(),
                  ]),
                  ExpansionTile(title: const Text('App and network'), children: [
                    ..._fields(integrations),
                    ..._switches(['sound', 'vibrate', 'allow_network', 'allow_broadcast', 'allow_intent_uri']),
                  ]),
                  ExpansionTile(
                    title: const Text('Advanced'),
                    children: [
                      ..._switches(['enabled', 'save_failure_screenshot']),
                    ],
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
            ],
    );
    return Card(
      margin: EdgeInsets.zero,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              form,
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Done'),
                ),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Queue until the phone is unlocked'),
                value: _queueUnlock,
                onChanged: (value) => setState(() => _queueUnlock = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Trigger enabled'),
                value: _enabled,
                onChanged: (value) => setState(() => _enabled = value),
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
        if (combined.length > TextListCodec.maxItems) {
          throw const FormatException('The combined group would exceed 500 items. Remove some entries before importing.');
        }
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
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} / 500 items',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF77738E)),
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
        } else if (values.length > TextListCodec.maxItems) {
          _showMessage(context, 'A text group can contain at most 500 items');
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
      appBar: AppBar(title: Text(_title)),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Variables are stored locally and can be used by automation actions.',
          style: TextStyle(color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New variable'),
        ),
        const SizedBox(height: 10),
        if (_variables.isEmpty) const _EmptyCard(icon: Icons.tune_rounded, title: 'No variables', detail: 'Create a variable to reuse values between actions')
        else
          ..._variables.map((item) => Card(
            child: ListTile(
              title: Text(_text(item['name'])),
              subtitle: Text(_text(item['type'], 'string') + '  ·  ' + _text(item['value'])),
              onTap: () => _editVariable(item),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
      ],
    );
  }

  Widget _textGroupsBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Save reusable text lines for paste actions.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create text group'),
        ),
        const SizedBox(height: 10),
        if (_textGroups.isEmpty) const _EmptyCard(icon: Icons.text_fields_rounded, title: 'No text groups', detail: 'Saved text groups will appear here')
        else
          ..._textGroups.map((group) => Card(
            child: ListTile(
              title: Text(_text(group['name'])),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
              onTap: () => _editTextGroup(group),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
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
          return Card(
            child: ExpansionTile(
              title: Text(group),
              subtitle: Text(items.length.toString() + ' resources'),
              children: [
                ...items.map((asset) => ListTile(
                  title: Text(_text(asset['name'])),
                  subtitle: Text(_text(asset['kind']) + ' · ' + _text(asset['value']), maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _editAsset(asset),
                  trailing: PopupMenuButton<String>(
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
                )),
                if (items.isEmpty) const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No resources in this group'),
                ),
                if (group != 'Default')
                  TextButton(
                    onPressed: () async {
                      final newName = TextEditingController(text: group);
                      final changed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Rename recognition group'),
                          content: TextField(controller: newName, decoration: const InputDecoration(labelText: 'New name')),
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
              ],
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
        ..._folders.map((folder) => Card(
          child: ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(folder),
            subtitle: Text(tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations'),
            trailing: PopupMenuButton<String>(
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
        else ...scheduled.map((task) => Card(
          child: ListTile(
            title: Text(_text(task['name'])),
            subtitle: Text(_mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join('\n')),
            isThreeLine: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
          ),
        )),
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
          ...daily.map((task) => Card(
            child: ListTile(
              title: Text(_text(task['name'])),
              subtitle: Text(_bool(task['enabled'], true) ? 'Enabled' : 'Disabled'),
              trailing: FilledButton.tonal(
                onPressed: _bool(task['enabled'], true) ? () async {
                  final result = await MilaNative.run(_text(task['id']));
                  _showMessage(context, _text(result['message'], 'Run requested'));
                } : null,
                child: const Text('Run'),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
            ),
          )),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: TextStyle(color: Color(0xFF77738E)),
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
        ...boolSettings.entries.map((entry) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.value, style: const TextStyle(fontSize: 13)),
          value: _bool(settings[entry.key]),
          onChanged: (value) => _setAppSetting(entry.key, value),
        )),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reset persistent variables before the first automation run each day'),
          value: _bool(_data['dailyPersistentResetEnabled']),
          onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show gesture trails'),
          value: _bool(_data['gestureTrailsEnabled']),
          onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lock floating controls in place'),
          value: _bool(appearance['panel_drag_locked']),
          onChanged: (value) => _setAppearance('panel_drag_locked', value),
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
        const Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Persistent variable'),
                value: _persistent,
                onChanged: (value) => setState(() => _persistent = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset to default each day'),
                value: _dailyReset,
                onChanged: (value) => setState(() => _dailyReset = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset before every automation run'),
                value: _resetOnRun,
                onChanged: (value) => setState(() => _resetOnRun = value),
              ),
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? const Color(0xFF27856F) : const Color(0xFF9D8A51),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: const TextStyle(fontSize: 12, color: Color(0xFF77738E))),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onPressed, child: Text(button)),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            onTap: onEdit,
            contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 5, 4, 5),
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: const Icon(Icons.bolt_rounded),
            ),
            title: Text(
              _text(task['name'], 'Untitled automation'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              steps.length.toString() + (steps.length == 1 ? ' step' : ' steps'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            trailing: showMenu
                ? PopupMenuButton<String>(
                    tooltip: 'Automation actions',
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                      if (value == 'share') onShare();
                      if (value == 'duplicate') onDuplicate();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      PopupMenuItem(value: 'share', child: Text('Share encrypted copy')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  )
                : const Icon(Icons.chevron_right_rounded),
          ),
          if (showControls)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 12, 10),
              child: Row(
                children: [
                  Switch.adaptive(value: enabled, onChanged: onToggle),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: enabled ? onRun : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Run'),
                  ),
                ],
              ),
            ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: const Color(0xFF8279C8)),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 5),
            Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7D7A91), fontSize: 12)),
            if (buttonLabel != null && onPressed != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onPressed, child: Text(buttonLabel!)),
            ],
          ],
        ),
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

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return const Color(0xFF27856F);
    case 'failed':
    case 'error':
    case 'stopped': return const Color(0xFFC64B69);
    case 'queued':
    case 'running': return const Color(0xFFB17A2D);
    default: return const Color(0xFF7466D6);
  }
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Queue until the phone is unlocked'),
                value: _queueUnlock,
                onChanged: (value) => setState(() => _queueUnlock = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Trigger enabled'),
                value: _enabled,
                onChanged: (value) => setState(() => _enabled = value),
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
        if (combined.length > TextListCodec.maxItems) {
          throw const FormatException('The combined group would exceed 500 items. Remove some entries before importing.');
        }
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
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} / 500 items',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF77738E)),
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
        } else if (values.length > TextListCodec.maxItems) {
          _showMessage(context, 'A text group can contain at most 500 items');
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
      appBar: AppBar(title: Text(_title)),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Variables are stored locally and can be used by automation actions.',
          style: TextStyle(color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New variable'),
        ),
        const SizedBox(height: 10),
        if (_variables.isEmpty) const _EmptyCard(icon: Icons.tune_rounded, title: 'No variables', detail: 'Create a variable to reuse values between actions')
        else
          ..._variables.map((item) => Card(
            child: ListTile(
              title: Text(_text(item['name'])),
              subtitle: Text(_text(item['type'], 'string') + '  ·  ' + _text(item['value'])),
              onTap: () => _editVariable(item),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
      ],
    );
  }

  Widget _textGroupsBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Save reusable text lines for paste actions.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create text group'),
        ),
        const SizedBox(height: 10),
        if (_textGroups.isEmpty) const _EmptyCard(icon: Icons.text_fields_rounded, title: 'No text groups', detail: 'Saved text groups will appear here')
        else
          ..._textGroups.map((group) => Card(
            child: ListTile(
              title: Text(_text(group['name'])),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
              onTap: () => _editTextGroup(group),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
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
          return Card(
            child: ExpansionTile(
              title: Text(group),
              subtitle: Text(items.length.toString() + ' resources'),
              children: [
                ...items.map((asset) => ListTile(
                  title: Text(_text(asset['name'])),
                  subtitle: Text(_text(asset['kind']) + ' · ' + _text(asset['value']), maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _editAsset(asset),
                  trailing: PopupMenuButton<String>(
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
                )),
                if (items.isEmpty) const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No resources in this group'),
                ),
                if (group != 'Default')
                  TextButton(
                    onPressed: () async {
                      final newName = TextEditingController(text: group);
                      final changed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Rename recognition group'),
                          content: TextField(controller: newName, decoration: const InputDecoration(labelText: 'New name')),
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
              ],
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
        ..._folders.map((folder) => Card(
          child: ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(folder),
            subtitle: Text(tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations'),
            trailing: PopupMenuButton<String>(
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
        else ...scheduled.map((task) => Card(
          child: ListTile(
            title: Text(_text(task['name'])),
            subtitle: Text(_mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join('\n')),
            isThreeLine: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
          ),
        )),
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
          ...daily.map((task) => Card(
            child: ListTile(
              title: Text(_text(task['name'])),
              subtitle: Text(_bool(task['enabled'], true) ? 'Enabled' : 'Disabled'),
              trailing: FilledButton.tonal(
                onPressed: _bool(task['enabled'], true) ? () async {
                  final result = await MilaNative.run(_text(task['id']));
                  _showMessage(context, _text(result['message'], 'Run requested'));
                } : null,
                child: const Text('Run'),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
            ),
          )),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: TextStyle(color: Color(0xFF77738E)),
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
        ...boolSettings.entries.map((entry) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.value, style: const TextStyle(fontSize: 13)),
          value: _bool(settings[entry.key]),
          onChanged: (value) => _setAppSetting(entry.key, value),
        )),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reset persistent variables before the first automation run each day'),
          value: _bool(_data['dailyPersistentResetEnabled']),
          onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show gesture trails'),
          value: _bool(_data['gestureTrailsEnabled']),
          onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lock floating controls in place'),
          value: _bool(appearance['panel_drag_locked']),
          onChanged: (value) => _setAppearance('panel_drag_locked', value),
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
        const Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Persistent variable'),
                value: _persistent,
                onChanged: (value) => setState(() => _persistent = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset to default each day'),
                value: _dailyReset,
                onChanged: (value) => setState(() => _dailyReset = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset before every automation run'),
                value: _resetOnRun,
                onChanged: (value) => setState(() => _resetOnRun = value),
              ),
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? const Color(0xFF27856F) : const Color(0xFF9D8A51),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: const TextStyle(fontSize: 12, color: Color(0xFF77738E))),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onPressed, child: Text(button)),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            onTap: onEdit,
            contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 5, 4, 5),
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: const Icon(Icons.bolt_rounded),
            ),
            title: Text(
              _text(task['name'], 'Untitled automation'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              steps.length.toString() + (steps.length == 1 ? ' step' : ' steps'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            trailing: showMenu
                ? PopupMenuButton<String>(
                    tooltip: 'Automation actions',
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                      if (value == 'share') onShare();
                      if (value == 'duplicate') onDuplicate();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      PopupMenuItem(value: 'share', child: Text('Share encrypted copy')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  )
                : const Icon(Icons.chevron_right_rounded),
          ),
          if (showControls)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 12, 10),
              child: Row(
                children: [
                  Switch.adaptive(value: enabled, onChanged: onToggle),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: enabled ? onRun : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Run'),
                  ),
                ],
              ),
            ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: const Color(0xFF8279C8)),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 5),
            Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7D7A91), fontSize: 12)),
            if (buttonLabel != null && onPressed != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onPressed, child: Text(buttonLabel!)),
            ],
          ],
        ),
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

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return const Color(0xFF27856F);
    case 'failed':
    case 'error':
    case 'stopped': return const Color(0xFFC64B69);
    case 'queued':
    case 'running': return const Color(0xFFB17A2D);
    default: return const Color(0xFF7466D6);
  }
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
), '');
      return normalized.isEmpty ? fallback : normalized;
    }

    final taskPart = slug(widget.taskId, 'task');
    final groupPart = slug(groupId, 'group');
    final generated = 'mila_text_' + taskPart + '_' + groupPart + '_index';
    return generated.length > 80 ? generated.substring(0, 80) : generated;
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
      if (mounted) {
        _showMessage(context, 'Could not reset progress: ' + error.toString());
      }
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
            child: ListTile(
              title: Text(_text(group['name'], 'Text group')),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
            ),
          )).toList(),
        ),
      );
      if (selected == null || !mounted) return;
      final id = _text(selected['id'], _text(selected['name']));
      _controllers['target']?.text = id;
      _controllers['cursor_variable']?.text = _textGroupCursorName(id);
      if (mounted) _showMessage(context, 'Text group selected · ${_mapList(selected['items']).length} items');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not load text groups: ' + error.toString());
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
          child: ListTile(
            title: Text(_text(item['name'], 'Recognition resource')),
            subtitle: Text(_text(item['kind']) + ' · ' + _text(item['asset_group'], 'Default')),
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
    String kind = 'button';
    String value = _controllers['target']?.text.trim() ?? '';
    if (type.contains('image')) {
      kind = 'image';
      value = _controllers['image_uri']?.text.trim() ?? '';
    } else if (type.contains('color')) {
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
      final selected = current <= 1000
          ? '1 s'
          : current <= 2000
              ? '2 s'
              : current <= 5000
                  ? '5 s'
                  : '10 s';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Wait time', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '1 s', label: Text('1 s')),
              ButtonSegment(value: '2 s', label: Text('2 s')),
              ButtonSegment(value: '5 s', label: Text('5 s')),
              ButtonSegment(value: '10 s', label: Text('10 s')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const milliseconds = <String, String>{
                '1 s': '1000',
                '2 s': '2000',
                '5 s': '5000',
                '10 s': '10000',
              };
              _controllers['duration_ms']?.text = milliseconds[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    final isClick = _type.contains('tap') || _type.contains('click') ||
        _type.contains('press') || _type == 'swipe' || _type == 'drag';
    if (!isClick) return null;
    final intervalKey = _type == 'repeat_click' || _type == 'area_click'
        ? 'interval_ms'
        : 'delay_ms';
    final current = _int(_controllers[intervalKey]?.text, 90);
    final selected = current <= 60 ? 'Fast' : current >= 150 ? 'Slow' : 'Normal';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Speed', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'Fast', label: Text('Fast')),
            ButtonSegment(value: 'Normal', label: Text('Normal')),
            ButtonSegment(value: 'Slow', label: Text('Slow')),
          ],
          selected: <String>{selected},
          onSelectionChanged: (values) {
            const milliseconds = <String, String>{
              'Fast': '45',
              'Normal': '90',
              'Slow': '180',
            };
            _controllers[intervalKey]?.text = milliseconds[values.first]!;
            setState(() {});
          },
        ),
      ],
    );
  }

  Widget? _friendlyMatchPreset() {
    if (_type.contains('image')) {
      final raw = num.tryParse(_controllers['threshold']?.text ?? '') ?? 0.82;
      final selected = raw < 0.75 ? 'Flexible' : raw < 0.9 ? 'Balanced' : 'Exact';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Match', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Flexible', label: Text('Flexible')),
              ButtonSegment(value: 'Balanced', label: Text('Balanced')),
              ButtonSegment(value: 'Exact', label: Text('Exact')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const thresholds = <String, String>{
                'Flexible': '0.68',
                'Balanced': '0.82',
                'Exact': '0.94',
              };
              _controllers['threshold']?.text = thresholds[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    if (_type.contains('color')) {
      final raw = _int(_controllers['tolerance']?.text, 20);
      final selected = raw >= 35 ? 'Similar' : raw >= 12 ? 'Balanced' : 'Exact';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Colour match', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Similar', label: Text('Similar')),
              ButtonSegment(value: 'Balanced', label: Text('Balanced')),
              ButtonSegment(value: 'Exact', label: Text('Exact')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const tolerances = <String, String>{
                'Similar': '45',
                'Balanced': '20',
                'Exact': '6',
              };
              _controllers['tolerance']?.text = tolerances[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    if (_type.contains('text') || _type.contains('ocr')) {
      final raw = (_controllers['match_mode']?.text ?? 'contains').toLowerCase();
      final selected = raw == 'exact' ? 'Exact' : raw == 'any' ? 'Any text' : 'Contains';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Text match', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'Contains', label: Text('Contains')),
              ButtonSegment(value: 'Exact', label: Text('Exact')),
              ButtonSegment(value: 'Any text', label: Text('Any text')),
            ],
            selected: <String>{selected},
            onSelectionChanged: (values) {
              const modes = <String, String>{
                'Contains': 'contains',
                'Exact': 'exact',
                'Any text': 'any',
              };
              _controllers['match_mode']?.text = modes[values.first]!;
              setState(() {});
            },
          ),
        ],
      );
    }
    return null;
  }

  Widget? _friendlyTapCountPreset() {
    if (_type != 'repeat_click' && _type != 'area_click') return null;
    final raw = int.tryParse(_controllers['count']?.text ?? '') ?? 1;
    final options = const <int>[1, 3, 5, 10];
    final selected = options.contains(raw) ? raw : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Taps per target', style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 1, label: Text('1')),
            ButtonSegment(value: 3, label: Text('3')),
            ButtonSegment(value: 5, label: Text('5')),
            ButtonSegment(value: 10, label: Text('10')),
          ],
          selected: <int>{selected},
          onSelectionChanged: (values) => setState(() {
            _controllers['count']?.text = values.first.toString();
          }),
        ),
      ],
    );
  }

  Widget _stepDestination(String key, String label) {
    final current = int.tryParse(_controllers[key]?.text ?? '');
    final items = <DropdownMenuItem<int?>>[
      const DropdownMenuItem<int?>(value: null, child: Text('Continue normally')),
      ...widget.availableSteps.asMap().entries.map((entry) {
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
    try {
      final extra = jsonDecode(_extras.text.trim().isEmpty ? '{}' : _extras.text) as Map;
      for (final entry in extra.entries) {
        if (_fieldKeys.contains(entry.key) || _boolKeys.contains(entry.key) || entry.key == 'id' || entry.key == 'type') continue;
        changed[entry.key.toString()] = entry.value;
      }
    } catch (_) {
      setState(() => _error = 'Advanced fields must be a valid JSON object');
      return;
    }
    if (_type == 'repeat_click') {
      if (!_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'A repeat click needs a numeric X and Y target');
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
    if (_type == 'area_click' || _type == 'random_tap') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2']) ||
          (changed['x2'] as num) <= (changed['x'] as num) ||
          (changed['y2'] as num) <= (changed['y'] as num)) {
        setState(() => _error = 'Select a valid rectangle with right > left and bottom > top');
        return;
      }
      if (_type == 'area_click') {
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
    if (_type == 'tap' || _type == 'double_tap' || _type == 'long_press') {
      if (!_hasCoordinates(changed, const <String>['x', 'y'])) {
        setState(() => _error = 'This action needs numeric X and Y screen coordinates');
        return;
      }
    }
    if (_type == 'swipe') {
      if (!_hasCoordinates(changed, const <String>['x', 'y', 'x2', 'y2'])) {
        setState(() => _error = 'A swipe needs numeric start and end coordinates');
        return;
      }
      if ((changed['duration_ms'] as num? ?? 0) < 100) {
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
      changed['cursor_variable'] = _textGroupCursorName(target);
      changed['sequential'] = true;
      final jump = changed['jump_count'];
      if (changed['jump_enabled'] == true) {
        final jumpCount = jump is num ? jump.toInt() : 1;
        if (jumpCount < 0 || jumpCount > 499) {
          setState(() => _error = 'Jump must be between 0 and 499');
          return;
        }
        changed['jump_count'] = jumpCount;
      } else {
        changed['jump_count'] = 0;
      }
      if (changed['random_selection'] == true) {
        changed['jump_enabled'] = false;
        changed['jump_count'] = 0;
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
      if (steps is! List || steps.isEmpty || steps.length > 500) {
        setState(() => _error = 'A microtask needs 1–500 valid action objects');
        return;
      }
    }
    widget.onSaved(changed);
  }

  @override
  Widget build(BuildContext context) {
    final basic = <String>['group_name', 'prompt_timeout_seconds'];
    // Coordinates and tap counts are controlled by the shared picker and visual presets.
    final gesture = <String>['fingers'];
    final variables = <String>['var_name', 'value', 'choice_source_variable', 'builtin_name', 'variable_persistent', 'counter_key', 'counter_operation', 'counter_scope', 'counter_unit', 'counter_amount_expression'];
    final integrations = <String>['notification_title', 'duration_seconds', 'http_method', 'http_headers', 'status_var', 'package'];
    final needsPicker = _type.contains('tap') || _type.contains('click') || _type.contains('press') ||
        _type.contains('swipe') || _type.contains('drag') || _type.contains('scroll') ||
        _type.contains('image') || _type.contains('color') || _type.contains('ocr') ||
        _type == 'find_text' || _type == 'text_recognition';
    final hasSelectedPoint = _controllers['x']?.text.trim().isNotEmpty == true &&
        _controllers['y']?.text.trim().isNotEmpty == true;
    final hasSelectedArea = hasSelectedPoint &&
        _controllers['x2']?.text.trim().isNotEmpty == true &&
        _controllers['y2']?.text.trim().isNotEmpty == true;
    final selectedTargetLabel = _controllers['target']?.text.trim().isNotEmpty == true
        ? _controllers['target']!.text
        : _type == 'area_click' || _type == 'random_tap'
            ? (hasSelectedArea ? 'Screen area selected' : 'No area selected')
            : _type == 'swipe' || _type == 'drag'
                ? (hasSelectedArea ? 'Path selected' : 'No path selected')
                : hasSelectedPoint
                    ? 'Screen target selected'
                    : _type.contains('image')
                        ? (_controllers['image_uri']?.text.trim().isNotEmpty == true ? 'Image selected' : 'No image selected')
                        : _type.contains('color')
                            ? (_controllers['color']?.text.trim().isNotEmpty == true ? 'Colour selected' : 'No colour selected')
                            : 'No target selected';
    final hasSelectedTarget = hasSelectedPoint ||
        _controllers['target']?.text.trim().isNotEmpty == true ||
        _controllers['image_uri']?.text.trim().isNotEmpty == true ||
        _controllers['color']?.text.trim().isNotEmpty == true;

    final friendlyTiming = _friendlyTimingPreset();
    final friendlyMatch = _friendlyMatchPreset();
    final friendlyCount = _friendlyTapCountPreset();
    final imageUri = _controllers['image_uri']?.text.trim() ?? '';
    final colorValue = _controllers['color']?.text.trim() ?? '';
    final hasColorSample = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(colorValue);
    final selectedColor = hasColorSample
        ? Color(int.parse('FF' + colorValue.substring(1), radix: 16))
        : null;
    final form = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
              if (needsPicker) ...[
                FilledButton.tonalIcon(
                  onPressed: _pickVisibleTarget,
                  icon: const Icon(Icons.center_focus_strong_rounded),
                  label: const Text('Pick'),
                ),
                const SizedBox(height: 8),
                Card(
                  color: Theme.of(context).colorScheme.surfaceContainerLow,
                  child: ListTile(
                    dense: true,
                    leading: Icon(
                      _type.contains('image')
                          ? Icons.image_outlined
                          : _type.contains('color')
                              ? Icons.palette_outlined
                              : _type.contains('text') || _type.contains('ocr')
                                  ? Icons.text_fields_rounded
                                  : Icons.touch_app_rounded,
                    ),
                    title: Text(
                      selectedTargetLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: hasSelectedTarget
                        ? Icon(Icons.check_circle_rounded, color: Theme.of(context).colorScheme.primary)
                        : null,
                  ),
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
              if (friendlyCount != null) ...[
                const SizedBox(height: 12),
                friendlyCount,
              ],
              if (_type.contains('text') || _type.contains('ocr')) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _controllers['target'],
                  minLines: 1,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Text to match',
                    prefixIcon: Icon(Icons.text_fields_rounded),
                  ),
                ),
              ],
              if (_type.contains('image') && imageUri.startsWith('file:')) ...[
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
              if (_type.contains('color') && selectedColor != null) ...[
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
              if (_type == 'paste_text_group' || _type == 'paste_text_group_all')
                ExpansionTile(
                  title: const Text('Paste options'),
                  initiallyExpanded: false,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _chooseTextGroup,
                            icon: const Icon(Icons.list_alt_rounded),
                            label: const Text('Choose saved list'),
                          ),
                          ..._switches(const <String>['random_selection']),
                          ..._switches(const <String>['jump_enabled']),
                          if (_switchValues['jump_enabled'] == true) ...[
                            ..._fields(const <String>['jump_count']),
                            const Text(
                              '1 Jump → 2, 4, 6, 8 …',
                              style: TextStyle(fontSize: 11, color: Color(0xFF77738E)),
                            ),
                          ],
                          ..._switches(const <String>['skip_on_failure']),
                          OutlinedButton.icon(
                            onPressed: _resetTextGroupProgress,
                            icon: const Icon(Icons.restart_alt_rounded, size: 17),
                            label: const Text('Reset progress'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ExpansionTile(
                title: const Text('More'),
                initiallyExpanded: false,
                children: [
                  ExpansionTile(title: const Text('Timing and repeat'), children: _fields(basic)),
                  ExpansionTile(title: const Text('Gesture settings'), children: _fields(gesture)),
                  ExpansionTile(title: const Text('Recognition settings'), children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (_type.contains('image'))
                          OutlinedButton.icon(
                            onPressed: _pickImageTemplate,
                            icon: const Icon(Icons.image_outlined),
                            label: const Text('From device'),
                          ),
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
                    ..._switches(['preview_only']),
                  ]),
                  ExpansionTile(title: const Text('Variables'), children: [
                    ..._fields(variables.where((key) => key != 'variable_persistent')),
                    ..._switches(['variable_persistent', 'use_variable_options']),
                  ]),
                  ExpansionTile(title: const Text('If success / If failed'), children: [
                    _stepOutcomeSettings(),
                  ]),
                  ExpansionTile(title: const Text('App and network'), children: [
                    ..._fields(integrations),
                    ..._switches(['sound', 'vibrate', 'allow_network', 'allow_broadcast', 'allow_intent_uri']),
                  ]),
                  ExpansionTile(
                    title: const Text('Advanced'),
                    children: [
                      ..._switches(['enabled', 'save_failure_screenshot']),
                    ],
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
            ],
    );
    return Card(
      margin: EdgeInsets.zero,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              form,
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Done'),
                ),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Queue until the phone is unlocked'),
                value: _queueUnlock,
                onChanged: (value) => setState(() => _queueUnlock = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Trigger enabled'),
                value: _enabled,
                onChanged: (value) => setState(() => _enabled = value),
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
        if (combined.length > TextListCodec.maxItems) {
          throw const FormatException('The combined group would exceed 500 items. Remove some entries before importing.');
        }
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
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} / 500 items',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF77738E)),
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
        } else if (values.length > TextListCodec.maxItems) {
          _showMessage(context, 'A text group can contain at most 500 items');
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
      appBar: AppBar(title: Text(_title)),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Variables are stored locally and can be used by automation actions.',
          style: TextStyle(color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New variable'),
        ),
        const SizedBox(height: 10),
        if (_variables.isEmpty) const _EmptyCard(icon: Icons.tune_rounded, title: 'No variables', detail: 'Create a variable to reuse values between actions')
        else
          ..._variables.map((item) => Card(
            child: ListTile(
              title: Text(_text(item['name'])),
              subtitle: Text(_text(item['type'], 'string') + '  ·  ' + _text(item['value'])),
              onTap: () => _editVariable(item),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
      ],
    );
  }

  Widget _textGroupsBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Save reusable text lines for paste actions.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create text group'),
        ),
        const SizedBox(height: 10),
        if (_textGroups.isEmpty) const _EmptyCard(icon: Icons.text_fields_rounded, title: 'No text groups', detail: 'Saved text groups will appear here')
        else
          ..._textGroups.map((group) => Card(
            child: ListTile(
              title: Text(_text(group['name'])),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
              onTap: () => _editTextGroup(group),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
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
          return Card(
            child: ExpansionTile(
              title: Text(group),
              subtitle: Text(items.length.toString() + ' resources'),
              children: [
                ...items.map((asset) => ListTile(
                  title: Text(_text(asset['name'])),
                  subtitle: Text(_text(asset['kind']) + ' · ' + _text(asset['value']), maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _editAsset(asset),
                  trailing: PopupMenuButton<String>(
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
                )),
                if (items.isEmpty) const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No resources in this group'),
                ),
                if (group != 'Default')
                  TextButton(
                    onPressed: () async {
                      final newName = TextEditingController(text: group);
                      final changed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Rename recognition group'),
                          content: TextField(controller: newName, decoration: const InputDecoration(labelText: 'New name')),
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
              ],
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
        ..._folders.map((folder) => Card(
          child: ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(folder),
            subtitle: Text(tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations'),
            trailing: PopupMenuButton<String>(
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
        else ...scheduled.map((task) => Card(
          child: ListTile(
            title: Text(_text(task['name'])),
            subtitle: Text(_mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join('\n')),
            isThreeLine: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
          ),
        )),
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
          ...daily.map((task) => Card(
            child: ListTile(
              title: Text(_text(task['name'])),
              subtitle: Text(_bool(task['enabled'], true) ? 'Enabled' : 'Disabled'),
              trailing: FilledButton.tonal(
                onPressed: _bool(task['enabled'], true) ? () async {
                  final result = await MilaNative.run(_text(task['id']));
                  _showMessage(context, _text(result['message'], 'Run requested'));
                } : null,
                child: const Text('Run'),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
            ),
          )),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: TextStyle(color: Color(0xFF77738E)),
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
        ...boolSettings.entries.map((entry) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.value, style: const TextStyle(fontSize: 13)),
          value: _bool(settings[entry.key]),
          onChanged: (value) => _setAppSetting(entry.key, value),
        )),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reset persistent variables before the first automation run each day'),
          value: _bool(_data['dailyPersistentResetEnabled']),
          onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show gesture trails'),
          value: _bool(_data['gestureTrailsEnabled']),
          onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lock floating controls in place'),
          value: _bool(appearance['panel_drag_locked']),
          onChanged: (value) => _setAppearance('panel_drag_locked', value),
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
        const Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Persistent variable'),
                value: _persistent,
                onChanged: (value) => setState(() => _persistent = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset to default each day'),
                value: _dailyReset,
                onChanged: (value) => setState(() => _dailyReset = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset before every automation run'),
                value: _resetOnRun,
                onChanged: (value) => setState(() => _resetOnRun = value),
              ),
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? const Color(0xFF27856F) : const Color(0xFF9D8A51),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: const TextStyle(fontSize: 12, color: Color(0xFF77738E))),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onPressed, child: Text(button)),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            onTap: onEdit,
            contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 5, 4, 5),
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: const Icon(Icons.bolt_rounded),
            ),
            title: Text(
              _text(task['name'], 'Untitled automation'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              steps.length.toString() + (steps.length == 1 ? ' step' : ' steps'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            trailing: showMenu
                ? PopupMenuButton<String>(
                    tooltip: 'Automation actions',
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                      if (value == 'share') onShare();
                      if (value == 'duplicate') onDuplicate();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      PopupMenuItem(value: 'share', child: Text('Share encrypted copy')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  )
                : const Icon(Icons.chevron_right_rounded),
          ),
          if (showControls)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 12, 10),
              child: Row(
                children: [
                  Switch.adaptive(value: enabled, onChanged: onToggle),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: enabled ? onRun : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Run'),
                  ),
                ],
              ),
            ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: const Color(0xFF8279C8)),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 5),
            Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7D7A91), fontSize: 12)),
            if (buttonLabel != null && onPressed != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onPressed, child: Text(buttonLabel!)),
            ],
          ],
        ),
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

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return const Color(0xFF27856F);
    case 'failed':
    case 'error':
    case 'stopped': return const Color(0xFFC64B69);
    case 'queued':
    case 'running': return const Color(0xFFB17A2D);
    default: return const Color(0xFF7466D6);
  }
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Queue until the phone is unlocked'),
                value: _queueUnlock,
                onChanged: (value) => setState(() => _queueUnlock = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Trigger enabled'),
                value: _enabled,
                onChanged: (value) => setState(() => _enabled = value),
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
        if (combined.length > TextListCodec.maxItems) {
          throw const FormatException('The combined group would exceed 500 items. Remove some entries before importing.');
        }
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
                    '${value.text.split('\n').where((entry) => entry.trim().isNotEmpty).length} / 500 items',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF77738E)),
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
        } else if (values.length > TextListCodec.maxItems) {
          _showMessage(context, 'A text group can contain at most 500 items');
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
      appBar: AppBar(title: Text(_title)),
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Variables are stored locally and can be used by automation actions.',
          style: TextStyle(color: Color(0xFF77738E)),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editVariable(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('New variable'),
        ),
        const SizedBox(height: 10),
        if (_variables.isEmpty) const _EmptyCard(icon: Icons.tune_rounded, title: 'No variables', detail: 'Create a variable to reuse values between actions')
        else
          ..._variables.map((item) => Card(
            child: ListTile(
              title: Text(_text(item['name'])),
              subtitle: Text(_text(item['type'], 'string') + '  ·  ' + _text(item['value'])),
              onTap: () => _editVariable(item),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
      ],
    );
  }

  Widget _textGroupsBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Save reusable text lines for paste actions.'),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: () => _editTextGroup(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Create text group'),
        ),
        const SizedBox(height: 10),
        if (_textGroups.isEmpty) const _EmptyCard(icon: Icons.text_fields_rounded, title: 'No text groups', detail: 'Saved text groups will appear here')
        else
          ..._textGroups.map((group) => Card(
            child: ListTile(
              title: Text(_text(group['name'])),
              subtitle: Text(_mapList(group['items']).length.toString() + ' items'),
              onTap: () => _editTextGroup(group),
              trailing: PopupMenuButton<String>(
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
            ),
          )),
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
          return Card(
            child: ExpansionTile(
              title: Text(group),
              subtitle: Text(items.length.toString() + ' resources'),
              children: [
                ...items.map((asset) => ListTile(
                  title: Text(_text(asset['name'])),
                  subtitle: Text(_text(asset['kind']) + ' · ' + _text(asset['value']), maxLines: 2, overflow: TextOverflow.ellipsis),
                  onTap: () => _editAsset(asset),
                  trailing: PopupMenuButton<String>(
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
                )),
                if (items.isEmpty) const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text('No resources in this group'),
                ),
                if (group != 'Default')
                  TextButton(
                    onPressed: () async {
                      final newName = TextEditingController(text: group);
                      final changed = await showDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: const Text('Rename recognition group'),
                          content: TextField(controller: newName, decoration: const InputDecoration(labelText: 'New name')),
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
              ],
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
        ..._folders.map((folder) => Card(
          child: ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: Text(folder),
            subtitle: Text(tasks.where((task) => _text(task['folder']).toLowerCase() == folder.toLowerCase()).length.toString() + ' automations'),
            trailing: PopupMenuButton<String>(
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
        else ...scheduled.map((task) => Card(
          child: ListTile(
            title: Text(_text(task['name'])),
            subtitle: Text(_mapList(task['triggers']).map((trigger) => _triggerLabel(trigger)).join('\n')),
            isThreeLine: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
          ),
        )),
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
          ...daily.map((task) => Card(
            child: ListTile(
              title: Text(_text(task['name'])),
              subtitle: Text(_bool(task['enabled'], true) ? 'Enabled' : 'Disabled'),
              trailing: FilledButton.tonal(
                onPressed: _bool(task['enabled'], true) ? () async {
                  final result = await MilaNative.run(_text(task['id']));
                  _showMessage(context, _text(result['message'], 'Run requested'));
                } : null,
                child: const Text('Run'),
              ),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => _AutomationEditorPage(task: _copyMap(task)))).then((_) => _load()),
            ),
          )),
      ],
    );
  }

  Widget _backupBody() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Mila backups include automations, variables, folders, history, action-group templates, recognition resources and settings.',
          style: TextStyle(color: Color(0xFF77738E)),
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
        ...boolSettings.entries.map((entry) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(entry.value, style: const TextStyle(fontSize: 13)),
          value: _bool(settings[entry.key]),
          onChanged: (value) => _setAppSetting(entry.key, value),
        )),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Reset persistent variables before the first automation run each day'),
          value: _bool(_data['dailyPersistentResetEnabled']),
          onChanged: (value) => _setAppSetting('daily_persistent_reset_enabled', value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Show gesture trails'),
          value: _bool(_data['gestureTrailsEnabled']),
          onChanged: (value) => _setAppSetting('gesture_trails_enabled', value),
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
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Lock floating controls in place'),
          value: _bool(appearance['panel_drag_locked']),
          onChanged: (value) => _setAppearance('panel_drag_locked', value),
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
        const Text(
          'Optional service you control or trust. Screen content is sent off-device only when an Online recognition action is run and its per-action consent is enabled. The bearer token is stored with Android Keystore-backed encryption and is not returned to Flutter.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Choose an image to preview the optional Mila live wallpaper. Android asks you to confirm before changing your Home-screen wallpaper.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
        const Text(
          'Android requires explicit user approval for accessibility and screen capture. Mila does not silently grant these permissions.',
          style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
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
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Persistent variable'),
                value: _persistent,
                onChanged: (value) => setState(() => _persistent = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset to default each day'),
                value: _dailyReset,
                onChanged: (value) => setState(() => _dailyReset = value),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reset before every automation run'),
                value: _resetOnRun,
                onChanged: (value) => setState(() => _resetOnRun = value),
              ),
              if (_error != null) Text(_error!, style: const TextStyle(color: Colors.red)),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800))),
                Icon(
                  enabled ? Icons.check_circle_rounded : Icons.info_outline_rounded,
                  color: enabled ? const Color(0xFF27856F) : const Color(0xFF9D8A51),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(detail, style: const TextStyle(fontSize: 12, color: Color(0xFF77738E))),
            const SizedBox(height: 10),
            OutlinedButton(onPressed: onPressed, child: Text(button)),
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          ListTile(
            onTap: onEdit,
            contentPadding: const EdgeInsetsDirectional.fromSTEB(14, 5, 4, 5),
            leading: CircleAvatar(
              backgroundColor: scheme.primaryContainer,
              foregroundColor: scheme.onPrimaryContainer,
              child: const Icon(Icons.bolt_rounded),
            ),
            title: Text(
              _text(task['name'], 'Untitled automation'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Text(
              steps.length.toString() + (steps.length == 1 ? ' step' : ' steps'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            trailing: showMenu
                ? PopupMenuButton<String>(
                    tooltip: 'Automation actions',
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                      if (value == 'share') onShare();
                      if (value == 'duplicate') onDuplicate();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                      PopupMenuItem(value: 'share', child: Text('Share encrypted copy')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  )
                : const Icon(Icons.chevron_right_rounded),
          ),
          if (showControls)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(14, 0, 12, 10),
              child: Row(
                children: [
                  Switch.adaptive(value: enabled, onChanged: onToggle),
                  const Spacer(),
                  FilledButton.tonalIcon(
                    onPressed: enabled ? onRun : null,
                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                    label: const Text('Run'),
                  ),
                ],
              ),
            ),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: const Color(0xFF8279C8)),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 5),
            Text(detail, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFF7D7A91), fontSize: 12)),
            if (buttonLabel != null && onPressed != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onPressed, child: Text(buttonLabel!)),
            ],
          ],
        ),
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

Color _statusColor(String status) {
  switch (status.toLowerCase()) {
    case 'success':
    case 'completed': return const Color(0xFF27856F);
    case 'failed':
    case 'error':
    case 'stopped': return const Color(0xFFC64B69);
    case 'queued':
    case 'running': return const Color(0xFFB17A2D);
    default: return const Color(0xFF7466D6);
  }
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
