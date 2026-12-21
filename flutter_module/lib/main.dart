import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MilaApp());
}

class MilaApp extends StatefulWidget {
  const MilaApp({super.key});

  @override
  State<MilaApp> createState() => _MilaAppState();
}

class _MilaAppState extends State<MilaApp> with WidgetsBindingObserver {
  int _tab = 0;
  bool _loading = true;
  Map<String, dynamic> _data = <String, dynamic>{};
  String _query = '';
  final TextEditingController _search = TextEditingController();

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

  List<Map<String, dynamic>> get _tasks {
    final raw = _data['tasks'];
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  List<Map<String, dynamic>> get _history {
    final raw = _data['history'];
    if (raw is! List) return <Map<String, dynamic>>[];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final next = await MilaNative.dashboard();
      if (mounted) setState(() => _data = next);
    } catch (_) {
      if (mounted && _data.isEmpty) {
        setState(() => _data = <String, dynamic>{
          'tasks': <dynamic>[],
          'history': <dynamic>[],
          'accessibilityEnabled': false,
          'totalExecutions': 0,
          'totalRuntimeMs': 0,
          'pendingCount': 0,
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _native(String route, {String? taskId}) async {
    try {
      await MilaNative.open(route, taskId: taskId);
    } catch (_) {
      _toast('Could not open this Mila screen');
    }
  }

  Future<void> _run(Map<String, dynamic> task) async {
    final id = task['id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      final result = await MilaNative.run(id);
      _toast(result['message']?.toString() ?? 'Run request sent');
      await _refresh();
    } catch (_) {
      _toast('Could not start this automation');
    }
  }

  Future<void> _enable(Map<String, dynamic> task, bool value) async {
    final id = task['id']?.toString() ?? '';
    if (id.isEmpty) return;
    try {
      await MilaNative.setEnabled(id, value);
      await _refresh();
    } catch (_) {
      _toast('Could not update this automation');
    }
  }

  Future<void> _delete(Map<String, dynamic> task) async {
    final id = task['id']?.toString() ?? '';
    if (id.isEmpty) return;
    final name = task['name']?.toString() ?? 'this automation';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete automation?'),
        content: Text('Delete "' + name + '" from Mila?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await MilaNative.delete(id);
      _toast('Automation deleted');
      await _refresh();
    } catch (_) {
      _toast('Could not delete this automation');
    }
  }

  Future<void> _record() async {
    try {
      final result = await MilaNative.record();
      if (result['requiresAccessibility'] == true) {
        _toast('Enable Mila accessibility access first');
        await _native('permissions');
      } else {
        _toast('Recording started');
      }
    } catch (_) {
      _toast('Could not start recording');
    }
  }

  Future<void> _floating() async {
    try {
      final result = await MilaNative.floating();
      if (result['requiresAccessibility'] == true) {
        _toast('Enable Mila accessibility access first');
        await _native('permissions');
      } else {
        _toast('Floating controls requested');
      }
    } catch (_) {
      _toast('Could not open floating controls');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      _home(),
      _automations(),
      _historyPage(),
      _more(),
    ];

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
            borderRadius: BorderRadius.circular(21),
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
      home: Scaffold(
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
                child: const Icon(
                  Icons.bolt_rounded,
                  color: Color(0xFF6558CC),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              const Text(
                'Mila Agent',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
              ),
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
            if (index == 1 || index == 2) _refresh();
          },
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            NavigationDestination(
              icon: Icon(Icons.widgets_outlined),
              selectedIcon: Icon(Icons.widgets_rounded),
              label: 'Automations',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_rounded),
              label: 'History',
            ),
            NavigationDestination(
              icon: Icon(Icons.grid_view_rounded),
              label: 'More',
            ),
          ],
        ),
      ),
    );
  }

  Widget _home() {
    final tasks = _tasks;
    final enabled = _data['accessibilityEnabled'] == true;
    final recent = tasks.take(4).toList();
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
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Your automation workspace',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  enabled
                      ? 'Mila accessibility is connected'
                      : 'Enable accessibility to run and record actions',
                  style: const TextStyle(
                    color: Color(0xFFE8E5FF),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    _stat('Automations', tasks.length.toString()),
                    _stat('Runs', (_data['totalExecutions'] ?? 0).toString()),
                    _stat(
                      'Runtime',
                      _duration((_data['totalRuntimeMs'] as num?) ?? 0),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _quick(
                  Icons.fiber_manual_record_rounded,
                  'Record',
                  'Capture actions',
                  const Color(0xFFFFE8EC),
                  const Color(0xFFC64B69),
                  _record,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _quick(
                  Icons.add_rounded,
                  'New automation',
                  'Build a task',
                  const Color(0xFFEAE7FF),
                  const Color(0xFF6558CC),
                  () => _native('newAutomation'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _quick(
            Icons.open_in_full_rounded,
            'Floating controls',
            'Run, pause, stop and record from any screen',
            const Color(0xFFE3F3EF),
            const Color(0xFF27856F),
            _floating,
            horizontal: true,
          ),
          const SizedBox(height: 22),
          _section(
            'Your automations',
            'See all',
            () => setState(() => _tab = 1),
          ),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            _empty(
              Icons.bolt_rounded,
              'No automations yet',
              'Create a task or record actions on your screen',
              'Create automation',
              () => _native('newAutomation'),
            )
          else
            ...recent.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _taskCard(task),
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

  Widget _quick(
    IconData icon,
    String title,
    String subtitle,
    Color color,
    Color iconColor,
    VoidCallback onTap, {
    bool horizontal = false,
  }) {
    return _QuickAction(
      icon: icon,
      title: title,
      subtitle: subtitle,
      color: color,
      iconColor: iconColor,
      onTap: onTap,
      horizontal: horizontal,
    );
  }

  Widget _stat(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(color: Color(0xFFE8E5FF), fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _automations() {
    final query = _query.trim().toLowerCase();
    final tasks = _tasks.where((task) {
      final name = task['name']?.toString().toLowerCase() ?? '';
      return query.isEmpty || name.contains(query);
    }).toList();

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Automations',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
              ),
              FilledButton.icon(
                onPressed: () => _native('newAutomation'),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New'),
              ),
            ],
          ),
          const SizedBox(height: 14),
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
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(17),
                borderSide: const BorderSide(color: Color(0xFFEAE8F1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(17),
                borderSide: const BorderSide(color: Color(0xFFEAE8F1)),
              ),
            ),
          ),
          const SizedBox(height: 14),
          if (tasks.isEmpty)
            _empty(
              Icons.search_off_rounded,
              query.isEmpty ? 'No automations yet' : 'No matches found',
              query.isEmpty
                  ? 'Your saved tasks will appear here'
                  : 'Try a different automation name',
              query.isEmpty ? 'Create automation' : null,
              query.isEmpty ? () => _native('newAutomation') : null,
            )
          else
            ...tasks.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _taskCard(task),
              ),
            ),
        ],
      ),
    );
  }

  Widget _taskCard(Map<String, dynamic> task) {
    return _TaskCard(
      task: task,
      onRun: () => _run(task),
      onEdit: () => _native('editAutomation', taskId: task['id']?.toString()),
      onToggle: (value) => _enable(task, value),
      onDelete: () => _delete(task),
    );
  }

  Widget _historyPage() {
    final items = _history;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          const Text(
            'Execution history',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            _empty(
              Icons.history_rounded,
              'No runs recorded',
              'Automation results will appear here',
              null,
              null,
            )
          else
            ...items.take(100).map((item) {
              final status = item['status']?.toString() ?? 'info';
              final color = _statusColor(status);
              final rawTime = item['time'];
              final time = rawTime is num
                  ? DateTime.fromMillisecondsSinceEpoch(rawTime.toInt())
                  : null;
              final subtitle = time == null
                  ? status
                  : _dateLabel(time) + '  ·  ' + status;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 5,
                    ),
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.12),
                      child: Icon(_statusIcon(status), color: color, size: 20),
                    ),
                    title: Text(
                      item['message']?.toString() ?? 'Automation event',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      subtitle,
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _native('history'),
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Open detailed history'),
          ),
        ],
      ),
    );
  }

  Widget _more() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        const Text(
          'Tools and settings',
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        _toolGroup('Automation tools', [
          _Tool(Icons.tune_rounded, 'Variables', 'Create and manage task variables', () => _native('variables')),
          _Tool(Icons.text_fields_rounded, 'Text groups', 'Reusable text and paste groups', () => _native('textGroups')),
          _Tool(Icons.center_focus_strong_rounded, 'Recognition library', 'Image, color and text resources', () => _native('recognitionLibrary')),
          _Tool(Icons.folder_open_rounded, 'Folders and schedules', 'Organize and schedule automations', () => _native('foldersAndSchedules')),
        ]),
        const SizedBox(height: 12),
        _toolGroup('Device and app', [
          _Tool(Icons.checklist_rounded, 'Daily checklist', 'Track required daily automations', () => _native('dailyTasks')),
          _Tool(Icons.backup_rounded, 'Backup and import', 'Save, restore and share tasks', () => _native('backup')),
          _Tool(Icons.settings_rounded, 'Settings', 'Appearance, permissions and defaults', () => _native('settings')),
          _Tool(Icons.security_rounded, 'Android permissions', 'Accessibility, notifications and battery', () => _native('permissions')),
        ]),
        const SizedBox(height: 12),
        _toolGroup('More controls', [
          _Tool(Icons.fiber_manual_record_rounded, 'Record actions', 'Capture a new automation', _record),
          _Tool(Icons.open_in_full_rounded, 'Floating controls', 'Show the controller over other apps', _floating),
          _Tool(Icons.construction_rounded, 'Full automation workspace', 'Open the complete task editor', () => _native('home')),
        ]),
      ],
    );
  }

  Widget _toolGroup(String title, List<_Tool> items) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(15, 13, 15, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF77738E),
              ),
            ),
            const SizedBox(height: 5),
            ...items.map(
              (item) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: const Color(0xFFF0EEFA),
                  child: Icon(item.icon, color: const Color(0xFF6558CC)),
                ),
                title: Text(
                  item.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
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

  Widget _section(String title, String action, VoidCallback onTap) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        TextButton(onPressed: onTap, child: Text(action)),
      ],
    );
  }

  Widget _empty(
    IconData icon,
    String title,
    String detail,
    String? button,
    VoidCallback? onPressed,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(icon, size: 34, color: const Color(0xFF8279C8)),
            const SizedBox(height: 10),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 5),
            Text(
              detail,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFF7D7A91), fontSize: 12),
            ),
            if (button != null && onPressed != null) ...[
              const SizedBox(height: 14),
              FilledButton(onPressed: onPressed, child: Text(button)),
            ],
          ],
        ),
      ),
    );
  }

  static Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'success':
      case 'completed':
        return const Color(0xFF27856F);
      case 'failed':
      case 'error':
      case 'stopped':
        return const Color(0xFFC64B69);
      case 'queued':
      case 'running':
        return const Color(0xFFB17A2D);
      default:
        return const Color(0xFF7466D6);
    }
  }

  static IconData _statusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'success':
      case 'completed':
        return Icons.check_rounded;
      case 'failed':
      case 'error':
        return Icons.error_outline_rounded;
      case 'stopped':
        return Icons.stop_rounded;
      case 'queued':
        return Icons.schedule_rounded;
      default:
        return Icons.bolt_rounded;
    }
  }

  static String _duration(num milliseconds) {
    final seconds = milliseconds ~/ 1000;
    if (seconds >= 3600) {
      return (seconds ~/ 3600).toString() + 'h ' + ((seconds % 3600) ~/ 60).toString() + 'm';
    }
    if (seconds >= 60) {
      return (seconds ~/ 60).toString() + 'm ' + (seconds % 60).toString() + 's';
    }
    return seconds.toString() + 's';
  }

  static String _dateLabel(DateTime date) {
    final local = date.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return day + '/' + month + ' ' + hour + ':' + minute;
  }
}

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.task,
    required this.onRun,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final Map<String, dynamic> task;
  final VoidCallback onRun;
  final VoidCallback onEdit;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final name = task['name']?.toString() ?? 'Untitled automation';
    final steps = task['steps'] is List ? task['steps'] as List : <dynamic>[];
    final enabled = task['enabled'] != false;
    final rawTriggers = task['triggers'];
    final triggers = rawTriggers is List ? rawTriggers.length : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 10, 12),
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
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        steps.length.toString() + ' actions  ·  ' + triggers.toString() + ' triggers',
                        style: const TextStyle(color: Color(0xFF817D95), fontSize: 11),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Automation options',
                  onSelected: (value) {
                    if (value == 'edit') onEdit();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: enabled ? const Color(0xFFE4F4EE) : const Color(0xFFF0EFF3),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    enabled ? 'Enabled' : 'Disabled',
                    style: TextStyle(
                      color: enabled ? const Color(0xFF287A66) : const Color(0xFF777386),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const Spacer(),
                const Text('Enable', style: TextStyle(color: Color(0xFF777386), fontSize: 11)),
                Switch.adaptive(value: enabled, onChanged: onToggle),
                const SizedBox(width: 4),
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
    Widget iconWidget = Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(13)),
      child: Icon(icon, color: iconColor, size: 21),
    );
    Widget labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
        const SizedBox(height: 3),
        Text(subtitle, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF817D95), fontSize: 10)),
      ],
    );

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: horizontal
              ? Row(
                  children: [
                    iconWidget,
                    const SizedBox(width: 12),
                    Expanded(child: labels),
                    const Icon(Icons.chevron_right_rounded, color: Color(0xFF8B879B)),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [iconWidget, const SizedBox(height: 10), labels],
                ),
        ),
      ),
    );
  }
}

class _Tool {
  const _Tool(this.icon, this.title, this.detail, this.onTap);
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
}

class MilaNative {
  static const MethodChannel _channel = MethodChannel('mila.agent/native');

  static Future<Map<String, dynamic>> dashboard() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('getDashboard');
    return data ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> run(String id) async {
    final data = await _channel.invokeMapMethod<String, dynamic>(
      'runTask',
      <String, dynamic>{'taskId': id},
    );
    return data ?? <String, dynamic>{};
  }

  static Future<void> setEnabled(String id, bool enabled) {
    return _channel.invokeMethod<void>(
      'setTaskEnabled',
      <String, dynamic>{'taskId': id, 'enabled': enabled},
    );
  }

  static Future<void> delete(String id) {
    return _channel.invokeMethod<void>('deleteTask', <String, dynamic>{'taskId': id});
  }

  static Future<void> open(String route, {String? taskId}) {
    return _channel.invokeMethod<void>(
      'openNativeRoute',
      <String, dynamic>{'route': route, 'taskId': taskId},
    );
  }

  static Future<Map<String, dynamic>> record() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('startRecording');
    return data ?? <String, dynamic>{};
  }

  static Future<Map<String, dynamic>> floating() async {
    final data = await _channel.invokeMapMethod<String, dynamic>('toggleFloating');
    return data ?? <String, dynamic>{};
  }
}
