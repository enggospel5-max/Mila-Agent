import 'overlay.dart' show milaOverlayMain;
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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

class MilaApp extends StatelessWidget {
  const MilaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mila Agent',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7568D9)),
        scaffoldBackgroundColor: const Color(0xFFF6F5FA),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF6F5FA),
          foregroundColor: Color(0xFF28263D),
          elevation: 0,
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: Color(0xFFEAE8F1)),
          ),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: const Color(0xFFE9E6FC),
          labelTextStyle: WidgetStateProperty.all(
            const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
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
      }
    });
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

  Future<void> _openClickerBuilder() async {
    final draft = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _AutoClickerBuilderDialog(),
    );
    if (draft == null || !mounted) return;
    final task = Map<String, dynamic>.from(draft['task'] as Map);
    try {
      await MilaNative.saveTask(task);
      await _refresh();
      if (draft['run'] == true) {
        await _run(task);
      } else if (mounted) {
        _showMessage(context, 'Auto Clicker saved');
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not save Auto Clicker: ' + error.toString());
    }
  }

  Future<void> _openBuilder([Map<String, dynamic>? task]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _AutomationEditorPage(task: task == null ? null : _copyMap(task)),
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
      final response = await MilaNative.run(_text(task['id']));
      final message = _text(response['message'], 'Run request sent');
      await _refresh();
      if (mounted) _showMessage(context, message);
    } catch (_) {
      if (mounted) _showMessage(context, 'Could not start this automation');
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
      _historyPage(),
      _morePage(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: const Color(0xFFEAE7FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.bolt_rounded, color: Color(0xFF6558CC)),
            ),
            const SizedBox(width: 10),
            const Text('Mila Agent', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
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
          NavigationDestination(icon: Icon(Icons.widgets_outlined), selectedIcon: Icon(Icons.widgets_rounded), label: 'Automations'),
          NavigationDestination(icon: Icon(Icons.history_rounded), label: 'History'),
          NavigationDestination(icon: Icon(Icons.grid_view_rounded), label: 'More'),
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
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF7466D6), Color(0xFF4F469D)],
              ),
              borderRadius: BorderRadius.circular(25),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your automation workspace',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 7),
                Text(
                  enabled ? 'Mila accessibility is connected' : 'Enable accessibility to run and record actions',
                  style: const TextStyle(color: Color(0xFFE8E5FF), fontSize: 13),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _stat('Automations', tasks.length.toString()),
                    _stat('Runs', _text(_data['totalExecutions'], '0')),
                    _stat('Runtime', _duration(_int(_data['totalRuntimeMs']))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          Row(
            children: [
              Expanded(
                child: _QuickAction(
                  icon: Icons.fiber_manual_record_rounded,
                  title: 'Record',
                  subtitle: 'Capture actions',
                  color: const Color(0xFFFFE8EC),
                  iconColor: const Color(0xFFC64B69),
                  onTap: _record,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _QuickAction(
                  icon: Icons.add_rounded,
                  title: 'New automation',
                  subtitle: 'Build a task',
                  color: const Color(0xFFEAE7FF),
                  iconColor: const Color(0xFF6558CC),
                  onTap: () => _openBuilder(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _QuickAction(
            icon: Icons.ads_click_rounded,
            title: 'Auto Clicker',
            subtitle: 'Pick screen points and run timed multi-point taps',
            color: const Color(0xFFFFF0D9),
            iconColor: const Color(0xFFB87518),
            onTap: _openClickerBuilder,
            horizontal: true,
          ),
          const SizedBox(height: 10),
          _QuickAction(
            icon: Icons.open_in_full_rounded,
            title: 'Floating controls',
            subtitle: 'Run, pause, stop and record from any screen',
            color: const Color(0xFFE3F3EF),
            iconColor: const Color(0xFF27856F),
            onTap: _floating,
            horizontal: true,
          ),
          const SizedBox(height: 21),
          _sectionHeader('Your automations', 'See all', () => setState(() => _tab = 1)),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            _EmptyCard(
              icon: Icons.bolt_rounded,
              title: 'No automations yet',
              detail: 'Create a task or record actions on your screen',
              buttonLabel: 'Create automation',
              onPressed: () => _openBuilder(),
            )
          else
            ...recent.map(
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
          if (tasks.length > recent.length)
            OutlinedButton(
              onPressed: () => setState(() => _tab = 1),
              child: const Text('View all automations'),
            ),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 19)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Color(0xFFE8E5FF), fontSize: 11)),
        ],
      ),
    );
  }

  Widget _automationsPage() {
    final filtered = _tasks.where((task) {
      final name = _text(task['name']).toLowerCase();
      return name.contains(_query.trim().toLowerCase());
    }).toList();
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(
            children: [
              const Expanded(child: Text('Automations', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))),
              FilledButton.icon(
                onPressed: () => _openBuilder(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search automations',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
            ),
          ),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            _EmptyCard(
              icon: Icons.search_off_rounded,
              title: _query.isEmpty ? 'No automations yet' : 'No matches found',
              detail: _query.isEmpty ? 'Your saved tasks will appear here' : 'Try another automation name',
              buttonLabel: _query.isEmpty ? 'Create automation' : null,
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

  Widget _morePage() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const Text('Tools and settings', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        _toolGroup('Automation tools', [
          _ToolItem(Icons.tune_rounded, 'Variables', 'Create and manage task variables', () => _openTool('variables')),
          _ToolItem(Icons.text_fields_rounded, 'Text groups', 'Reusable text and paste groups', () => _openTool('textGroups')),
          _ToolItem(Icons.center_focus_strong_rounded, 'Recognition library', 'Image, color and text resources', () => _openTool('recognitionLibrary')),
          _ToolItem(Icons.folder_open_rounded, 'Folders and schedules', 'Organize and schedule automations', () => _openTool('foldersAndSchedules')),
          _ToolItem(Icons.checklist_rounded, 'Daily checklist', 'Review automations marked for daily use', () => _openTool('dailyTasks')),
        ]),
        const SizedBox(height: 12),
        _toolGroup('Device and app', [
          _ToolItem(Icons.backup_rounded, 'Backup and import', 'Export or restore your Mila data', () => _openTool('backup')),
          _ToolItem(Icons.settings_rounded, 'Settings', 'Automation defaults and display options', () => _openTool('settings')),
          _ToolItem(Icons.security_rounded, 'Android permissions', 'Accessibility, notifications and screen capture', () => _openTool('permissions')),
        ]),
        const SizedBox(height: 12),
        _toolGroup('More controls', [
          _ToolItem(Icons.ads_click_rounded, 'Auto Clicker', 'Build a multi-point click sequence', _openClickerBuilder),
          _ToolItem(Icons.fiber_manual_record_rounded, 'Record actions', 'Capture a new automation', _record),
          _ToolItem(Icons.open_in_full_rounded, 'Floating controls', 'Show the controller over other apps', _floating),
        ]),
      ],
    );
  }

  Widget _toolGroup(String title, List<_ToolItem> items) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: Color(0xFF77738E))),
            const SizedBox(height: 5),
            ...items.map(
              (item) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFF0EEFA),
                  child: Icon(item.icon, color: const Color(0xFF6558CC)),
                ),
                title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(item.detail, style: const TextStyle(fontSize: 11)),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: item.onTap,
              ),
            ),
          ],
        ),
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
        || event == 'com.mila.agent.SCREEN_POINT_PICKED';
  });

  static Future<void> submitPromptResult(String variable, String value) {
    return _channel.invokeMethod<void>('submitPromptResult', <String, dynamic>{
      'variable': variable,
      'value': value,
    });
  }

  static Future<Map<String, dynamic>> dashboard() async {
    final result = await _channel.invokeMapMethod<String, dynamic>('getDashboard');
    return result ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> run(String id) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'runTask',
      <String, dynamic>{'taskId': id},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<void> setEnabled(String id, bool enabled) {
    return _channel.invokeMethod<void>(
      'setTaskEnabled',
      <String, dynamic>{'taskId': id, 'enabled': enabled},
    );
  }

  static Future<void> deleteTask(String id) {
    return _channel.invokeMethod<void>('deleteTask', <String, dynamic>{'taskId': id});
  }

  static Future<Map<String, dynamic>> duplicateTask(String id) async {
    final result = await _channel.invokeMapMethod<String, dynamic>(
      'duplicateTask',
      <String, dynamic>{'taskId': id},
    );
    return result ?? <String, dynamic>{};
  }

  static Future<void> saveTask(Map<String, dynamic> task) {
    return _channel.invokeMethod<void>('saveTask', <String, dynamic>{'task': task});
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

  static Future<void> saveTextGroup(String name, List<String> items) {
    return _channel.invokeMethod<void>('saveTextGroup', <String, dynamic>{'name': name, 'items': items});
  }

  static Future<void> deleteTextGroup(String id) {
    return _channel.invokeMethod<void>('deleteTextGroup', <String, dynamic>{'id': id});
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
  ) {
    return _channel.invokeMethod<void>('importSharedTask', <String, dynamic>{
      'task': task,
      'recognitionAssets': assets,
      'assetGroups': groups,
    });
  }

  static Future<Map<String, dynamic>?> pickCmmbkArchive() {
    return _channel.invokeMapMethod<String, dynamic>('pickCmmbkArchive');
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
    return result ?? <String, dynamic>{};
  }

  static Future<String> exportBackup() async {
    return await _channel.invokeMethod<String>('exportBackup') ?? '';
  }

  static Future<void> importBackup(Map<String, dynamic> backup) {
    return _channel.invokeMethod<void>('importBackup', <String, dynamic>{'backup': backup});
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

  static Future<void> pickScreenArea() {
    return _channel.invokeMethod<void>('pickScreenArea');
  }

  static Future<void> pickScreenPoint({String slot = 'point'}) {
    return _channel.invokeMethod<void>(
      'pickScreenPoint',
      <String, dynamic>{'slot': slot},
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
  late final TextEditingController _batchDelay;
  late final TextEditingController _batchDuration;
  late final TextEditingController _batchGroup;

  final Set<int> _selected = <int>{};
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
    _batchDelay = TextEditingController(text: '250');
    _batchDuration = TextEditingController(text: '400');
    _batchGroup = TextEditingController(text: '');
    _favorite = _bool(_task['favorite']);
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
    _batchDelay.dispose();
    _batchDuration.dispose();
    _batchGroup.dispose();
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
          if (mounted) _addAction(widget.initialActionType);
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

  Future<void> _addAction([String? initialType]) async {
    final type = initialType ?? await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final search = TextEditingController();
        String selected = _catalog.isEmpty ? 'tap' : _text(_catalog.first['type'], 'tap');
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final filtered = _catalog.where((item) {
              final label = _text(item['label']).toLowerCase();
              final key = _text(item['type']).toLowerCase();
              final query = search.text.trim().toLowerCase();
              return query.isEmpty || label.contains(query) || key.contains(query);
            }).toList();
            return AlertDialog(
              title: const Text('Choose action'),
              content: SizedBox(
                width: 500,
                height: 460,
                child: Column(
                  children: [
                    TextField(
                      controller: search,
                      onChanged: (_) => setDialogState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Search 108 action types',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ListView.builder(
                        itemCount: filtered.length,
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final value = _text(item['type']);
                          return RadioListTile<String>(
                            dense: true,
                            value: value,
                            groupValue: selected,
                            title: Text(_text(item['label'], value)),
                            subtitle: Text(value, style: const TextStyle(fontSize: 10)),
                            onChanged: (next) => setDialogState(() => selected = next ?? selected),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
                FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('Continue')),
              ],
            );
          },
        );
      },
    );
    if (type == null) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ActionEditorDialog(
        catalog: _catalog,
        recognitionAssets: _recognitionAssets,
        recognitionGroups: _recognitionGroups,
        initial: <String, dynamic>{
          'id': 'step-' + DateTime.now().microsecondsSinceEpoch.toString(),
          'type': type,
          'enabled': true,
          'repeat_count': 1,
          'delay_ms': 250,
          'duration_ms': 400,
          'on_fail': 'continue',
        },
        initialType: type,
      ),
    );
    if (result != null && mounted) setState(() => _steps.add(result));
  }

  Future<void> _editAction(int index) async {
    if (index < 0 || index >= _steps.length) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ActionEditorDialog(
        catalog: _catalog,
        recognitionAssets: _recognitionAssets,
        recognitionGroups: _recognitionGroups,
        initial: _copyMap(_steps[index]),
        initialType: _text(_steps[index]['type'], 'tap'),
      ),
    );
    if (result != null && mounted) {
      setState(() => _steps[index] = result);
    }
  }

  void _moveAction(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) newIndex -= 1;
      final item = _steps.removeAt(oldIndex);
      _steps.insert(newIndex, item);
      _selected.clear();
    });
  }

  void _deleteSelected() {
    final ids = _selected.toList()..sort((a, b) => b.compareTo(a));
    setState(() {
      for (final index in ids) {
        if (index >= 0 && index < _steps.length) _steps.removeAt(index);
      }
      _selected.clear();
    });
  }

  void _batchSet(String key, dynamic value) {
    setState(() {
      for (final index in _selected) {
        if (index >= 0 && index < _steps.length) _steps[index][key] = value;
      }
      _selected.clear();
    });
  }

  Future<void> _importActions() async {
    if (_savedTasks.isEmpty) {
      _showMessage(context, 'There are no saved automations to import from');
      return;
    }
    final chosen = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) {
        Map<String, dynamic>? selected;
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Import actions from automation'),
            content: SizedBox(
              width: 440,
              height: 360,
              child: ListView(
                children: _savedTasks.where((task) => _text(task['id']) != _text(_task['id'])).map((task) {
                  return RadioListTile<String>(
                    value: _text(task['id']),
                    groupValue: _text(selected?['id']),
                    title: Text(_text(task['name'], 'Automation')),
                    subtitle: Text(_mapList(task['steps']).length.toString() + ' actions'),
                    onChanged: (_) => setDialogState(() => selected = task),
                  );
                }).toList(),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Cancel')),
              FilledButton(onPressed: () => Navigator.pop(dialogContext, selected), child: const Text('Import')),
            ],
          ),
        );
      },
    );
    if (chosen == null) return;
    final incoming = _mapList(chosen['steps']);
    setState(() {
      for (var i = 0; i < incoming.length && _steps.length < 2000; i++) {
        final copy = _copyMap(incoming[i]);
        copy['id'] = 'imported-' + DateTime.now().microsecondsSinceEpoch.toString() + '-' + i.toString();
        copy['imported_from'] = _text(chosen['id']);
        copy.putIfAbsent('group_name', () => 'Imported · ' + _text(chosen['name'], 'Automation'));
        _steps.add(copy);
      }
    });
    _showMessage(context, 'Imported ' + incoming.length.toString() + ' actions');
  }

  Future<void> _saveGroupTemplate() async {
    final name = _batchGroup.text.trim();
    if (name.isEmpty || _selected.isEmpty) {
      _showMessage(context, 'Select actions and enter a group name first');
      return;
    }
    final actions = <Map<String, dynamic>>[];
    for (final index in _selected) {
      if (index >= 0 && index < _steps.length) {
        final copy = _copyMap(_steps[index]);
        copy['group_name'] = name;
        actions.add(copy);
      }
    }
    await MilaNative.saveActionGroupTemplate(name, actions);
    if (mounted) {
      setState(() => _selected.clear());
      _showMessage(context, 'Action group template saved');
      _loadCatalog();
    }
  }

  Future<void> _importGroupTemplate() async {
    if (_templates.isEmpty) {
      _showMessage(context, 'No saved action group templates');
      return;
    }
    final template = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Import action group'),
        children: _templates.map((item) {
          return SimpleDialogOption(
            onPressed: () => Navigator.pop(context, item),
            child: ListTile(
              title: Text(_text(item['name'], 'Action group')),
              subtitle: Text(_mapList(item['steps']).length.toString() + ' actions'),
            ),
          );
        }).toList(),
      ),
    );
    if (template == null) return;
    final imported = _mapList(template['steps']);
    setState(() {
      for (final source in imported) {
        if (_steps.length >= 2000) break;
        final copy = _copyMap(source);
        copy['id'] = 'template-' + DateTime.now().microsecondsSinceEpoch.toString() + '-' + _steps.length.toString();
        copy['group_name'] = _text(template['name'], 'Imported group');
        _steps.add(copy);
      }
    });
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
    _task['repeat'] = _int(_repeat.text, 1).clamp(1, 999);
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
        title: Text(widget.task == null ? 'New automation' : 'Edit automation'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _save,
            child: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Save'),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              children: [
                _sectionCard(
                  'Task details',
                  [
                    _field('Automation name', _name),
                    _field('Folder (optional)', _folder),
                    Row(
                      children: [
                        Expanded(child: _field('Repeat count', _repeat, number: true)),
                        const SizedBox(width: 8),
                        Expanded(child: _field('Priority', _priority, number: true)),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(child: _field('Maximum runtime · seconds · 0 unlimited', _maxRuntime, number: true)),
                        const SizedBox(width: 8),
                        Expanded(child: _field('Maximum action attempts · 0 unlimited', _maxActions, number: true)),
                      ],
                    ),
                    _taskSwitch('Automation enabled', _enabled, (v) => setState(() => _enabled = v)),
                    _taskSwitch('Favorite', _favorite, (v) => setState(() => _favorite = v)),
                    _taskSwitch('Keep variable values after this task ends', _retainVariables, (v) => setState(() => _retainVariables = v)),
                    _taskSwitch('Delete temporary variables after this task ends', _resetTemporary, (v) => setState(() => _resetTemporary = v)),
                    _taskSwitch('Require this automation to run once each day', _dailyRequired, (v) => setState(() => _dailyRequired = v)),
                    _taskSwitch('Stop repeating after the first successful cycle', _stopAfterSuccess, (v) => setState(() => _stopAfterSuccess = v)),
                    _taskSwitch('Notify after completion or failure', _notifyResult, (v) => setState(() => _notifyResult = v)),
                    _taskSwitch('Save a screenshot when this run ends', _saveResultScreenshot, (v) => setState(() => _saveResultScreenshot = v)),
                  ],
                ),
                _sectionCard(
                  'Success condition',
                  [
                    DropdownButtonFormField<String>(
                      value: _successCheckType,
                      items: const [
                        DropdownMenuItem(value: 'variable', child: Text('Variable')),
                        DropdownMenuItem(value: 'page_text', child: Text('Page text')),
                        DropdownMenuItem(value: 'foreground_app', child: Text('Foreground app')),
                      ],
                      onChanged: (v) => setState(() => _successCheckType = v ?? 'variable'),
                      decoration: const InputDecoration(labelText: 'Check type'),
                    ),
                    const SizedBox(height: 10),
                    _field('Variable name / optional', _successVariable),
                    _field('Expected value / text / app package', _successValue),
                    DropdownButtonFormField<String>(
                      value: _successOperator,
                      items: const ['equals', 'not_equals', 'contains', 'not_contains', 'greater', 'less', 'greater_equal', 'less_equal']
                          .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                          .toList(),
                      onChanged: (v) => setState(() => _successOperator = v ?? 'equals'),
                      decoration: const InputDecoration(labelText: 'Comparison'),
                    ),
                    const SizedBox(height: 10),
                    _jsonField('Actions after task success · JSON array', _successActions),
                    _jsonField('Actions after task failure · JSON array', _failureActions),
                  ],
                ),
                _sectionCard(
                  'Action sequence',
                  [
                    Row(
                      children: [
                        Expanded(child: Text(_steps.length.toString() + ' actions', style: const TextStyle(fontWeight: FontWeight.w800))),
                        FilledButton.icon(
                          onPressed: _catalog.isEmpty ? null : _addAction,
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Add action'),
                        ),
                      ],
                    ),
                    if (_steps.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('Add an action to begin this automation'),
                      )
                    else
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        buildDefaultDragHandles: false,
                        itemCount: _steps.length,
                        onReorder: _moveAction,
                        itemBuilder: (context, index) {
                          final step = _steps[index];
                          final type = _text(step['type'], 'reference_unsupported');
                          final enabled = _bool(step['enabled'], true);
                          return Card(
                            key: ValueKey(_text(step['id'], index.toString())),
                            margin: const EdgeInsets.only(top: 7),
                            child: ListTile(
                              leading: ReorderableDragStartListener(
                                index: index,
                                child: const Icon(Icons.drag_handle_rounded),
                              ),
                              title: Text((index + 1).toString() + '. ' + _label(type), maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(_stepSummary(step), maxLines: 2, overflow: TextOverflow.ellipsis),
                              trailing: PopupMenuButton<String>(
                                onSelected: (value) {
                                  if (value == 'edit') _editAction(index);
                                  if (value == 'duplicate') {
                                    final copy = _copyMap(step);
                                    copy['id'] = 'copy-' + DateTime.now().microsecondsSinceEpoch.toString();
                                    setState(() => _steps.insert(index + 1, copy));
                                  }
                                  if (value == 'toggle') setState(() => step['enabled'] = !enabled);
                                  if (value == 'delete') setState(() => _steps.removeAt(index));
                                  if (value == 'select') setState(() {
                                    if (_selected.contains(index)) { _selected.remove(index); } else { _selected.add(index); }
                                  });
                                  if (value == 'preview') _showJsonDetail(context, _label(type), step);
                                },
                                itemBuilder: (_) => const [
                                  PopupMenuItem(value: 'edit', child: Text('Edit action')),
                                  PopupMenuItem(value: 'preview', child: Text('Preview action data')),
                                  PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                                  PopupMenuItem(value: 'select', child: Text('Select for batch edit')),
                                  PopupMenuItem(value: 'toggle', child: Text('Enable / disable')),
                                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                                ],
                              ),
                              onTap: () => _editAction(index),
                              tileColor: !enabled ? const Color(0xFFF4F3F7) : null,
                            ),
                          );
                        },
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        OutlinedButton(
                          onPressed: () => setState(() {
                            _selected
                              ..clear()
                              ..addAll(List<int>.generate(_steps.length, (i) => i));
                          }),
                          child: const Text('Select all'),
                        ),
                        OutlinedButton(
                          onPressed: () => setState(() => _selected.clear()),
                          child: const Text('Clear selection'),
                        ),
                        OutlinedButton(
                          onPressed: _selected.isEmpty ? null : () => _batchSet('enabled', true),
                          child: const Text('Enable selected'),
                        ),
                        OutlinedButton(
                          onPressed: _selected.isEmpty ? null : () => _batchSet('enabled', false),
                          child: const Text('Disable selected'),
                        ),
                        OutlinedButton(
                          onPressed: _selected.isEmpty ? null : _deleteSelected,
                          child: const Text('Delete selected'),
                        ),
                      ],
                    ),
                    if (_selected.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _field('Batch delay · milliseconds', _batchDelay, number: true),
                      FilledButton.tonal(
                        onPressed: () => _batchSet('delay_ms', _int(_batchDelay.text, 250).clamp(0, 60000)),
                        child: const Text('Apply delay to selected'),
                      ),
                      const SizedBox(height: 8),
                      _field('Batch duration · milliseconds', _batchDuration, number: true),
                      FilledButton.tonal(
                        onPressed: () => _batchSet('duration_ms', _int(_batchDuration.text, 400).clamp(0, 600000)),
                        child: const Text('Apply duration to selected'),
                      ),
                      _field('Action group name', _batchGroup),
                      FilledButton.tonal(
                        onPressed: () => _batchSet('group_name', _batchGroup.text.trim()),
                        child: const Text('Apply group to selected'),
                      ),
                      OutlinedButton(
                        onPressed: _saveGroupTemplate,
                        child: const Text('Save selected actions as reusable template'),
                      ),
                    ],
                    OutlinedButton.icon(
                      onPressed: _importActions,
                      icon: const Icon(Icons.file_download_outlined),
                      label: const Text('Import actions from another automation'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _importGroupTemplate,
                      icon: const Icon(Icons.library_add_outlined),
                      label: const Text('Import saved action group template'),
                    ),
                  ],
                ),
                _sectionCard(
                  'Schedules and triggers',
                  [
                    if (_triggers.isEmpty)
                      const Text('No triggers configured')
                    else
                      ..._triggers.asMap().entries.map((entry) {
                        final index = entry.key;
                        final trigger = entry.value;
                        return Card(
                          child: ListTile(
                            title: Text(_triggerLabel(trigger)),
                            subtitle: Text(_bool(trigger['enabled'], true) ? 'Enabled' : 'Disabled'),
                            trailing: PopupMenuButton<String>(
                              onSelected: (value) {
                                if (value == 'edit') _editTrigger(index);
                                if (value == 'toggle') setState(() => trigger['enabled'] = !_bool(trigger['enabled'], true));
                                if (value == 'delete') setState(() => _triggers.removeAt(index));
                              },
                              itemBuilder: (_) => const [
                                PopupMenuItem(value: 'edit', child: Text('Edit')),
                                PopupMenuItem(value: 'toggle', child: Text('Enable / disable')),
                                PopupMenuItem(value: 'delete', child: Text('Remove')),
                              ],
                            ),
                            onTap: () => _editTrigger(index),
                          ),
                        );
                      }),
                    OutlinedButton.icon(
                      onPressed: _addTrigger,
                      icon: const Icon(Icons.add_alarm_rounded),
                      label: const Text('Add schedule or trigger'),
                    ),
                  ],
                ),
              ],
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

class _ScreenColorPickerDialog extends StatefulWidget {
  const _ScreenColorPickerDialog({required this.pngBytes});

  final Uint8List pngBytes;

  @override
  State<_ScreenColorPickerDialog> createState() => _ScreenColorPickerDialogState();
}

class _ScreenColorPickerDialogState extends State<_ScreenColorPickerDialog> {
  ui.Image? _image;
  ByteData? _pixels;
  Color? _sampledColor;
  String? _sampledHex;
  String? _error;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  Future<void> _decode() async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(widget.pngBytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final pixels = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (!mounted) {
        image.dispose();
        return;
      }
      if (pixels == null) {
        image.dispose();
        setState(() => _error = 'Could not read the captured image');
        return;
      }
      setState(() {
        _image = image;
        _pixels = pixels;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not decode the captured image');
    } finally {
      codec?.dispose();
    }
  }

  void _sample(Offset position, Size size) {
    final image = _image;
    final pixels = _pixels;
    if (image == null || pixels == null) return;
    final scale = math.min(size.width / image.width, size.height / image.height);
    final renderedWidth = image.width * scale;
    final renderedHeight = image.height * scale;
    final left = (size.width - renderedWidth) / 2;
    final top = (size.height - renderedHeight) / 2;
    final x = ((position.dx - left) / scale).floor();
    final y = ((position.dy - top) / scale).floor();
    if (x < 0 || y < 0 || x >= image.width || y >= image.height) {
      setState(() {
        _sampledColor = null;
        _sampledHex = null;
      });
      return;
    }
    final offset = (y * image.width + x) * 4;
    final red = pixels.getUint8(offset);
    final green = pixels.getUint8(offset + 1);
    final blue = pixels.getUint8(offset + 2);
    final color = Color.fromARGB(255, red, green, blue);
    final hex = '#${red.toRadixString(16).padLeft(2, '0')}${green.toRadixString(16).padLeft(2, '0')}${blue.toRadixString(16).padLeft(2, '0')}'.toUpperCase();
    setState(() {
      _sampledColor = color;
      _sampledHex = hex;
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _image;
    return AlertDialog(
      title: const Text('Pick a screen color'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Tap a pixel in the captured screen to sample its color. The screenshot stays on this device.',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (image == null && _error == null)
              const SizedBox(height: 260, child: Center(child: CircularProgressIndicator()))
            else if (_error != null)
              SizedBox(height: 260, child: Center(child: Text(_error!)))
            else
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = math.min(520.0, constraints.maxWidth);
                  return SizedBox(
                    width: width,
                    height: 300,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => _sample(
                        details.localPosition,
                        Size(width, 300),
                      ),
                      child: Image.memory(widget.pngBytes, fit: BoxFit.contain),
                    ),
                  );
                },
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: _sampledColor ?? Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.black26),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    _sampledHex ?? 'No color selected',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: _sampledHex == null ? null : () => Navigator.pop(context, _sampledHex),
          child: const Text('Use color'),
        ),
      ],
    );
  }
}

class _ActionEditorDialog extends StatefulWidget {
  const _ActionEditorDialog({
    required this.catalog,
    required this.recognitionAssets,
    required this.recognitionGroups,
    required this.initial,
    required this.initialType,
  });

  final List<Map<String, dynamic>> catalog;
  final List<Map<String, dynamic>> recognitionAssets;
  final List<String> recognitionGroups;
  final Map<String, dynamic> initial;
  final String initialType;

  @override
  State<_ActionEditorDialog> createState() => _ActionEditorDialogState();
}

class _ActionEditorDialogState extends State<_ActionEditorDialog> {
  late Map<String, dynamic> _step;
  late String _type;
  late TextEditingController _extras;
  final Map<String, TextEditingController> _controllers = <String, TextEditingController>{};
  final Map<String, bool> _switchValues = <String, bool>{};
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
    'http_headers', 'package', 'group_name', 'points', 'fingers',
    'recognition_region', 'microtask_steps', 'retry_actions',
    'on_success_actions', 'on_failure_actions', 'else_actions', 'branches',
  ];

  static const List<String> _boolKeys = <String>[
    'enabled', 'preview_only', 'allow_network', 'allow_broadcast',
    'allow_intent_uri', 'variable_persistent', 'use_variable_options',
    'save_failure_screenshot', 'sound', 'vibrate', 'is_random',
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
      _switchValues[key] = _bool(_step[key], key == 'enabled' || key == 'variable_persistent');
    }
    _selectionSubscription = MilaNative.selections.listen(_handleSelection);
    final extra = <String, dynamic>{};
    for (final entry in _step.entries) {
      if (!_fieldKeys.contains(entry.key) && !_boolKeys.contains(entry.key) && entry.key != 'id' && entry.key != 'type') {
        extra[entry.key] = entry.value;
      }
    }
    _extras = TextEditingController(text: _pretty(extra));
  }

  void _handleSelection(Map<dynamic, dynamic> event) {
    final name = _text(event['event']);
    if (name == 'com.mila.agent.ACCESSIBILITY_NODE_PICKED') {
      final mappings = <String, String>{
        'node_text': 'target',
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
    } else if (name == 'com.mila.agent.SCREEN_AREA_PICKED') {
      final region = <String, dynamic>{
        'left': _int(event['area_left']),
        'top': _int(event['area_top']),
        'right': _int(event['area_right']),
        'bottom': _int(event['area_bottom']),
      };
      _controllers['recognition_region']?.text = _pretty(region);
      if (mounted) setState(() => _error = null);
    } else if (name == 'com.mila.agent.SCREEN_POINT_PICKED') {
      final endPoint = _text(event['point_slot']) == 'end';
      final xKey = endPoint ? 'x2' : 'x';
      final yKey = endPoint ? 'y2' : 'y';
      _controllers[xKey]?.text = _text(event['screen_x']);
      _controllers[yKey]?.text = _text(event['screen_y']);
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
    for (final item in widget.catalog) {
      if (_text(item['type']) == type) return _text(item['label'], type);
    }
    return type.replaceAll('_', ' ');
  }

  List<Widget> _fields(Iterable<String> keys) {
    return keys.map((key) {
      final isJson = _jsonKeys.contains(key);
      final multiline = isJson || key == 'value' || key == 'target' || key == 'http_headers';
      return Padding(
        padding: const EdgeInsets.only(bottom: 9),
        child: TextField(
          controller: _controllers[key],
          minLines: multiline ? 2 : 1,
          maxLines: multiline ? 5 : 1,
          keyboardType: _numberKeys.contains(key) ? const TextInputType.numberWithOptions(decimal: true, signed: true) : TextInputType.text,
          decoration: InputDecoration(
            labelText: _fieldLabels[key] ?? key,
            alignLabelWithHint: multiline,
            border: const OutlineInputBorder(),
          ),
        ),
      );
    }).toList();
  }

  List<Widget> _switches(Iterable<String> keys) {
    return keys.map<Widget>((key) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(_fieldLabels[key] ?? key),
      value: _switchValues[key] ?? false,
      onChanged: (value) => setState(() => _switchValues[key] = value),
    )).toList();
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

  Future<void> _pickCoordinate(String slot) async {
    try {
      await MilaNative.pickScreenPoint(slot: slot);
      if (mounted) _showMessage(context, slot == 'end'
          ? 'Tap the end point on the screen'
          : 'Tap the click point on the screen');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not open the point picker: ' + error.toString());
    }
  }

  Future<void> _pickScreenColor() async {
    try {
      final bytes = await MilaNative.pickScreenColorFrame();
      if (bytes == null || bytes.isEmpty || !mounted) return;
      final sampled = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ScreenColorPickerDialog(pngBytes: bytes),
      );
      if (sampled != null && mounted) {
        _controllers['color']?.text = sampled;
        _showMessage(context, 'Selected screen color $sampled');
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not sample the screen color: ' + error.toString());
    }
  }

  Future<void> _pickImageTemplate() async {
    try {
      final uri = await MilaNative.pickImageTemplate();
      if (uri != null && uri.isNotEmpty && mounted) {
        _controllers['image_uri']?.text = uri;
      }
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not select an image: ' + error.toString());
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
    Navigator.pop(context, changed);
  }

  @override
  Widget build(BuildContext context) {
    final basic = <String>['target', 'group_name', 'delay_ms', 'before_delay_ms', 'repeat_count', 'prompt_timeout_seconds'];
    final gesture = <String>['x', 'y', 'x2', 'y2', 'duration_ms', 'min_ms', 'max_ms', 'count', 'points', 'fingers', 'random_offset', 'interval_ms'];
    final variables = <String>['var_name', 'value', 'choice_source_variable', 'builtin_name', 'variable_persistent', 'counter_key', 'counter_operation', 'counter_scope', 'counter_unit', 'counter_amount_expression'];
    final recognition = <String>['view_id', 'description', 'target_package', 'target_class', 'match_index', 'match_mode', 'color', 'tolerance', 'width', 'height', 'image_uri', 'threshold', 'recognition_precision', 'recognition_script', 'recognition_repeat_mode', 'recognition_repeat_count', 'recognition_region'];
    final logic = <String>['operator', 'value_type', 'on_fail', 'success_skip', 'fail_skip', 'to_step', 'success_to_step', 'fail_to_step', 'retry_count', 'retry_delay_ms', 'timeout_ms', 'poll_ms'];
    final followups = <String>['microtask_steps', 'retry_actions', 'on_success_actions', 'on_failure_actions', 'else_actions', 'branches'];
    final integrations = <String>['notification_title', 'duration_seconds', 'http_method', 'http_headers', 'status_var', 'package'];

    return AlertDialog(
      title: Text('Edit action · ' + _label(_type)),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: _type,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Action type', border: OutlineInputBorder()),
                items: widget.catalog.map((item) {
                  final value = _text(item['type']);
                  return DropdownMenuItem(value: value, child: Text(_text(item['label'], value)));
                }).toList(),
                onChanged: (value) => setState(() => _type = value ?? _type),
              ),
              const SizedBox(height: 12),
              ExpansionTile(title: const Text('Target and timing'), initiallyExpanded: true, children: _fields(basic)),
              ExpansionTile(
                title: const Text('Coordinates and gesture paths'),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _pickCoordinate('start'),
                          icon: const Icon(Icons.my_location_rounded),
                          label: const Text('Pick X / Y'),
                        ),
                        if (_type == 'swipe')
                          OutlinedButton.icon(
                            onPressed: () => _pickCoordinate('end'),
                            icon: const Icon(Icons.flag_rounded),
                            label: const Text('Pick end X / Y'),
                          ),
                      ],
                    ),
                  ),
                  ..._fields(gesture),
                ],
              ),
              ExpansionTile(title: const Text('Variables and counters'), children: [
                ..._fields(variables.where((key) => key != 'variable_persistent')),
                ..._switches(['variable_persistent', 'use_variable_options']),
              ]),
              ExpansionTile(title: const Text('Button, image, color and OCR matching'), children: [
                ..._fields(recognition),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    if (_type.contains('color'))
                      OutlinedButton.icon(
                        onPressed: _pickScreenColor,
                        icon: const Icon(Icons.color_lens_outlined),
                        label: const Text('Pick color from screen'),
                      ),
                    OutlinedButton.icon(
                      onPressed: _pickImageTemplate,
                      icon: const Icon(Icons.image_outlined),
                      label: const Text('Pick image template'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _chooseRecognitionResource,
                      icon: const Icon(Icons.bookmark_outline_rounded),
                      label: const Text('Use saved resource'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _saveRecognitionResource,
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Save recognition resource'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          await MilaNative.pickAccessibilityNode();
                          if (mounted) _showMessage(context, 'Select a control on the screen');
                        } catch (_) {
                          if (mounted) _showMessage(context, 'Enable Mila accessibility access first');
                        }
                      },
                      icon: const Icon(Icons.touch_app_rounded),
                      label: const Text('Pick button or input'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          await MilaNative.pickScreenArea();
                          if (mounted) _showMessage(context, 'Draw the recognition area on the screen');
                        } catch (_) {
                          if (mounted) _showMessage(context, 'Enable Mila accessibility access first');
                        }
                      },
                      icon: const Icon(Icons.crop_free_rounded),
                      label: const Text('Pick recognition area'),
                    ),
                  ],
                ),
                ..._switches(['preview_only']),
              ]),
              ExpansionTile(title: const Text('Conditions and retries'), children: _fields(logic)),
              ExpansionTile(title: const Text('Follow-up and inline sequences'), children: _fields(followups)),
              ExpansionTile(title: const Text('App, notification and network integrations'), children: [
                ..._fields(integrations),
                ..._switches(['sound', 'vibrate', 'allow_network', 'allow_broadcast', 'allow_intent_uri']),
              ]),
              ExpansionTile(
                title: const Text('Action status and screenshot'),
                children: _switches(['enabled', 'save_failure_screenshot']),
              ),
              ExpansionTile(
                title: const Text('Advanced fields · preserve unknown reference properties'),
                children: [
                  TextField(
                    controller: _extras,
                    minLines: 4,
                    maxLines: 12,
                    decoration: const InputDecoration(
                      labelText: 'Additional JSON object',
                      alignLabelWithHint: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(_error!, style: const TextStyle(color: Colors.red)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save action')),
      ],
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
    final items = TextEditingController(text: (group?['items'] is List ? (group!['items'] as List).map((e) => _text(e)).join('\n') : ''));
    final save = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(group == null ? 'Create text group' : 'Edit text group'),
        content: SizedBox(
          width: 460,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Group name')),
              const SizedBox(height: 10),
              TextField(
                controller: items,
                minLines: 5,
                maxLines: 10,
                decoration: const InputDecoration(
                  labelText: 'One reusable text item per line',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Save')),
        ],
      ),
    );
    if (save == true && name.text.trim().isNotEmpty) {
      final values = items.text.split('\n').where((line) => line.trim().isNotEmpty).toList();
      if (values.isEmpty) {
        _showMessage(context, 'Add at least one text line');
      } else {
        await MilaNative.saveTextGroup(name.text.trim(), values);
        await _load();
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
  });

  final Map<String, dynamic> task;
  final VoidCallback onRun;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;
  final VoidCallback onShare;
  final VoidCallback onDuplicate;

  @override
  Widget build(BuildContext context) {
    final enabled = _bool(task['enabled'], true);
    final steps = _mapList(task['steps']);
    final triggers = _mapList(task['triggers']);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEDEAFF),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.bolt_rounded, color: Color(0xFF6558CC)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_text(task['name'], 'Untitled automation'), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(steps.length.toString() + ' actions  ·  ' + triggers.length.toString() + ' triggers', style: const TextStyle(color: Color(0xFF817D95), fontSize: 11)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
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
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: enabled ? const Color(0xFFE4F4EE) : const Color(0xFFF0EFF3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(enabled ? 'Enabled' : 'Disabled', style: TextStyle(color: enabled ? const Color(0xFF287A66) : const Color(0xFF777386), fontSize: 10, fontWeight: FontWeight.w700)),
                ),
                const Spacer(),
                const Text('Enable', style: TextStyle(color: Color(0xFF777386), fontSize: 11)),
                Switch.adaptive(value: enabled, onChanged: onToggle),
                const SizedBox(width: 3),
                FilledButton.tonalIcon(
                  onPressed: enabled ? onRun : null,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Run'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AutoClickerBuilderDialog extends StatefulWidget {
  const _AutoClickerBuilderDialog();

  @override
  State<_AutoClickerBuilderDialog> createState() => _AutoClickerBuilderDialogState();
}

class _AutoClickerBuilderDialogState extends State<_AutoClickerBuilderDialog> {
  final TextEditingController _name = TextEditingController(text: 'Auto Clicker');
  final TextEditingController _tapsPerPoint = TextEditingController(text: '1');
  final TextEditingController _interval = TextEditingController(text: '90');
  final TextEditingController _tapDuration = TextEditingController(text: '45');
  final TextEditingController _randomOffset = TextEditingController(text: '0');
  final TextEditingController _sequenceRuns = TextEditingController(text: '1');
  final TextEditingController _maxRuntime = TextEditingController(text: '3600');
  final List<Map<String, int>> _points = <Map<String, int>>[];
  Map<String, int>? _area;
  bool _randomAreaMode = false;
  bool _repeatUntilStopped = false;
  StreamSubscription<Map<dynamic, dynamic>>? _selectionSubscription;
  bool _floatingReady = false;
  bool _waitingForPoint = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectionSubscription = MilaNative.selections.listen((event) {
      final eventName = _text(event['event']);
      if (eventName == 'com.mila.agent.SCREEN_POINT_PICKED') {
        final x = _int(event['screen_x'], -1);
        final y = _int(event['screen_y'], -1);
        final width = _int(event['screen_width_px'], 0);
        final height = _int(event['screen_height_px'], 0);
        if (x < 0 || y < 0 || width < 1 || height < 1 || !mounted) return;
        setState(() {
          _points.add(<String, int>{'x': x, 'y': y, 'width': width, 'height': height});
          _waitingForPoint = false;
          _error = null;
        });
      } else if (eventName == 'com.mila.agent.SCREEN_AREA_PICKED') {
        final left = _int(event['area_left'], -1);
        final top = _int(event['area_top'], -1);
        final right = _int(event['area_right'], -1);
        final bottom = _int(event['area_bottom'], -1);
        final width = _int(event['screen_width_px'], 0);
        final height = _int(event['screen_height_px'], 0);
        if (left < 0 || top < 0 || right <= left || bottom <= top || width < 1 || height < 1 || !mounted) return;
        setState(() {
          _area = <String, int>{
            'left': left, 'top': top, 'right': right, 'bottom': bottom,
            'width': width, 'height': height,
          };
          _waitingForPoint = false;
          _error = null;
        });
      }
    });
  }

  @override
  void dispose() {
    _selectionSubscription?.cancel();
    _name.dispose();
    _tapsPerPoint.dispose();
    _interval.dispose();
    _tapDuration.dispose();
    _randomOffset.dispose();
    _sequenceRuns.dispose();
    _maxRuntime.dispose();
    super.dispose();
  }

  Future<void> _pickPointNow() async {
    setState(() { _waitingForPoint = true; _error = null; });
    try {
      await MilaNative.pickScreenPoint();
    } catch (error) {
      if (mounted) setState(() { _waitingForPoint = false; _error = error.toString(); });
    }
  }

  Future<void> _pickAreaNow() async {
    setState(() { _waitingForPoint = true; _error = null; });
    try {
      await MilaNative.pickScreenArea();
    } catch (error) {
      if (mounted) setState(() { _waitingForPoint = false; _error = error.toString(); });
    }
  }

  Future<void> _enableFloating() async {
    try {
      final response = await MilaNative.floating();
      if (response['requiresAccessibility'] == true) {
        setState(() => _error = 'Enable Mila Accessibility in Android permissions first');
        return;
      }
      if (mounted) setState(() => _floatingReady = true);
    } catch (error) {
      if (mounted) setState(() => _error = 'Could not enable the floating controller: ' + error.toString());
    }
  }

  void _movePoint(int index, int delta) {
    final next = index + delta;
    if (next < 0 || next >= _points.length) return;
    setState(() {
      final point = _points.removeAt(index);
      _points.insert(next, point);
    });
  }

  Map<String, dynamic>? _buildTask() {
    final name = _name.text.trim().isEmpty ? 'Auto Clicker' : _name.text.trim();
    final taps = int.tryParse(_tapsPerPoint.text.trim());
    final interval = int.tryParse(_interval.text.trim());
    final duration = int.tryParse(_tapDuration.text.trim());
    final jitter = int.tryParse(_randomOffset.text.trim());
    final repeat = int.tryParse(_sequenceRuns.text.trim());
    final maxRuntime = int.tryParse(_maxRuntime.text.trim());
    if (_randomAreaMode && _area == null) {
      setState(() => _error = 'Select a rectangle for random area clicks');
      return null;
    }
    if (!_randomAreaMode && _points.isEmpty) {
      setState(() => _error = 'Add at least one click point');
      return null;
    }
    if (taps == null || taps < 1 || taps > 100) {
      setState(() => _error = 'Taps per point must be between 1 and 100');
      return null;
    }
    if (interval == null || interval < 20 || interval > 5000) {
      setState(() => _error = 'Tap interval must be between 20 and 5000 ms');
      return null;
    }
    if (duration == null || duration < 40 || duration > 60000) {
      setState(() => _error = 'Tap duration must be between 40 and 60000 ms');
      return null;
    }
    if (jitter == null || jitter < 0 || jitter > 300) {
      setState(() => _error = 'Random point offset must be between 0 and 300 px');
      return null;
    }
    if (repeat == null || repeat < 1 || repeat > 999) {
      setState(() => _error = 'Sequence runs must be between 1 and 999');
      return null;
    }
    if (maxRuntime == null || maxRuntime < 0 || maxRuntime > 86400) {
      setState(() => _error = 'Maximum run time must be between 0 and 86400 seconds');
      return null;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final steps = _randomAreaMode
        ? <Map<String, dynamic>>[
            <String, dynamic>{
              'type': 'area_click',
              'x': _area!['left'], 'y': _area!['top'],
              'x2': _area!['right'], 'y2': _area!['bottom'],
              'x_ratio': _area!['left']! / _area!['width']!,
              'y_ratio': _area!['top']! / _area!['height']!,
              'x2_ratio': _area!['right']! / _area!['width']!,
              'y2_ratio': _area!['bottom']! / _area!['height']!,
              'screen_width_px': _area!['width'],
              'screen_height_px': _area!['height'],
              'count': taps, 'interval_ms': interval, 'duration_ms': duration,
              'delay_ms': 0, 'random_offset': jitter, 'enabled': true,
            },
          ]
        : _points.map((point) => <String, dynamic>{
            'type': 'repeat_click',
            'x': point['x'],
            'y': point['y'],
            'x_ratio': point['x']! / point['width']!,
            'y_ratio': point['y']! / point['height']!,
            'screen_width_px': point['width'],
            'screen_height_px': point['height'],
            'count': taps,
            'interval_ms': interval,
            'duration_ms': duration,
            'delay_ms': 0,
            'random_offset': jitter,
            'enabled': true,
          }).toList();
    return <String, dynamic>{
      'id': 'clicker-$now',
      'name': name,
      'enabled': true,
      'repeat': repeat,
      'repeat_until_stopped': _repeatUntilStopped,
      'priority': 0,
      'steps': steps,
      'triggers': <dynamic>[],
      'notify_result': false,
      'retain_variables': true,
      'reset_temporary_variables': false,
      'max_runtime_seconds': maxRuntime,
      'max_action_executions': 50000,
      'success_check_type': 'variable',
      'created_at': now,
      'updated_at': now,
      'clicker_profile': true,
    };
  }

  void _finish(bool runNow) {
    final task = _buildTask();
    if (task == null) return;
    Navigator.of(context).pop(<String, dynamic>{'task': task, 'run': runNow});
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Auto Clicker'),
      content: SizedBox(
        width: 560,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Choose fixed click points or a random rectangle. Keep this builder open, switch to the target app, then use the floating controller → More to select points or an area.',
                style: TextStyle(fontSize: 12, color: Color(0xFF77738E)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Clicker name', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(
                    controller: _tapsPerPoint,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Taps per point', border: OutlineInputBorder()),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(
                    controller: _interval,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Tap interval · ms', border: OutlineInputBorder()),
                  )),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: TextField(
                    controller: _tapDuration,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Tap duration · ms', border: OutlineInputBorder()),
                  )),
                  const SizedBox(width: 8),
                  Expanded(child: TextField(
                    controller: _randomOffset,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Random offset · px', border: OutlineInputBorder()),
                  )),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _sequenceRuns,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Full sequence repeats · 1–999', border: OutlineInputBorder()),
              ),
              Semantics(
                container: true,
                button: true,
                label: 'Repeat continuously until Stop',
                onTap: () => setState(() => _repeatUntilStopped = !_repeatUntilStopped),
                child: ExcludeSemantics(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Repeat continuously until Stop'),
                    subtitle: const Text('The ordered point sequence restarts until you stop the floating controller'),
                    value: _repeatUntilStopped,
                    onChanged: (value) => setState(() => _repeatUntilStopped = value),
                  ),
                ),
              ),
              TextField(
                controller: _maxRuntime,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Maximum run time · seconds (0 = unlimited)', border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              Semantics(
                container: true,
                button: true,
                label: 'Random taps inside an area',
                onTap: () => setState(() => _randomAreaMode = !_randomAreaMode),
                child: ExcludeSemantics(
                  child: SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Random taps inside an area'),
                    subtitle: const Text('Pick one rectangle and tap random positions within it'),
                    value: _randomAreaMode,
                    onChanged: (value) => setState(() => _randomAreaMode = value),
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _waitingForPoint ? null : (_randomAreaMode ? _pickAreaNow : _pickPointNow),
                      icon: Icon(_randomAreaMode ? Icons.crop_free_rounded : Icons.add_location_alt_rounded),
                      label: Text(_waitingForPoint
                          ? 'Waiting for selection…'
                          : (_randomAreaMode ? 'Select click area' : 'Add point on this screen')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: _enableFloating,
                    child: const Text('Enable floating'),
                  ),
                ],
              ),
              if (_randomAreaMode && _area != null)
                Card(
                  child: ListTile(
                    leading: const Icon(Icons.crop_free_rounded),
                    title: const Text('Random click area'),
                    subtitle: Text('Left ${_area!['left']} · Top ${_area!['top']} · Right ${_area!['right']} · Bottom ${_area!['bottom']}'),
                    trailing: IconButton(
                      tooltip: 'Clear selected area',
                      onPressed: () => setState(() => _area = null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ),
                ),
              if (!_randomAreaMode && _floatingReady)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Floating controller enabled. You can now switch to your target app and choose More → Pick click point.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF27856F)),
                  ),
                ),
              const SizedBox(height: 10),
              if (!_randomAreaMode && _points.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5F3FB),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text('No click points yet', textAlign: TextAlign.center),
                )
              else if (!_randomAreaMode)
                ...List<Widget>.generate(_points.length, (index) {
                  final point = _points[index];
                  return Card(
                    key: ValueKey('clicker-point-$index'),
                    child: ListTile(
                      dense: true,
                      leading: CircleAvatar(child: Text('${index + 1}')),
                      title: Text('Point ${index + 1}'),
                      subtitle: Text('X ${point['x']}  ·  Y ${point['y']} px'),
                      trailing: Wrap(
                        spacing: 0,
                        children: [
                          IconButton(
                            tooltip: 'Move point up',
                            visualDensity: VisualDensity.compact,
                            onPressed: index == 0 ? null : () => _movePoint(index, -1),
                            icon: const Icon(Icons.keyboard_arrow_up_rounded),
                          ),
                          IconButton(
                            tooltip: 'Move point down',
                            visualDensity: VisualDensity.compact,
                            onPressed: index == _points.length - 1 ? null : () => _movePoint(index, 1),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded),
                          ),
                          IconButton(
                            tooltip: 'Remove point',
                            visualDensity: VisualDensity.compact,
                            onPressed: () => setState(() => _points.removeAt(index)),
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        OutlinedButton(onPressed: () => _finish(false), child: const Text('Save clicker')),
        FilledButton.icon(
          onPressed: () => _finish(true),
          icon: const Icon(Icons.play_arrow_rounded),
          label: const Text('Save & Start'),
        ),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.iconColor,
    required this.onTap,
    this.horizontal = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final Color iconColor;
  final VoidCallback onTap;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final iconWidget = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(13)),
      child: Icon(icon, color: iconColor, size: 21),
    );
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(height: 3),
        Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF817D95), fontSize: 10)),
      ],
    );
    return Semantics(
      container: true,
      button: true,
      label: title,
      onTap: onTap,
      child: ExcludeSemantics(
        child: Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: horizontal
              ? Row(children: [iconWidget, const SizedBox(width: 12), Expanded(child: labels), const Icon(Icons.chevron_right_rounded)])
              : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [iconWidget, const SizedBox(height: 10), labels]),
        ),
      ),
        ),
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
