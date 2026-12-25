import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import 'bridge.dart';
import 'editor.dart';
import 'models.dart';
import 'store.dart';

const milaAccent = Color(0xFF7257E8);

class MilaApp extends StatelessWidget {
  const MilaApp({super.key, required this.store});
  final MilaStore store;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: store,
        builder: (context, _) {
          final scheme = ColorScheme.fromSeed(
            seedColor: milaAccent,
            brightness: store.darkMode ? Brightness.dark : Brightness.light,
          );
          return MaterialApp(
            title: 'Mila Agent',
            debugShowCheckedModeBanner: false,
            themeMode: store.darkMode ? ThemeMode.dark : ThemeMode.light,
            theme: ThemeData(
              useMaterial3: true,
              colorScheme: scheme,
              scaffoldBackgroundColor: const Color(0xFFF7F6FA),
              cardTheme: CardThemeData(
                elevation: 0,
                color: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                  side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .5)),
                ),
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              colorScheme: scheme,
              scaffoldBackgroundColor: const Color(0xFF111018),
              cardTheme: CardThemeData(
                elevation: 0,
                color: const Color(0xFF1B1924),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(19),
                  side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .4)),
                ),
              ),
            ),
            home: MilaShell(store: store),
          );
        },
      );
}

class MilaShell extends StatefulWidget {
  const MilaShell({super.key, required this.store});
  final MilaStore store;

  @override
  State<MilaShell> createState() => _MilaShellState();
}

class _MilaShellState extends State<MilaShell> with WidgetsBindingObserver {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    MilaBridge.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            HomePage(store: widget.store),
            AutomationPage(store: widget.store),
            AssistantPage(store: widget.store),
            SettingsPage(store: widget.store),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (value) => setState(() => _index = value),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.touch_app_outlined), selectedIcon: Icon(Icons.touch_app_rounded), label: 'Automation'),
            NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), selectedIcon: Icon(Icons.auto_awesome), label: 'AI Chat'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings_rounded), label: 'Settings'),
          ],
        ),
      );
}

class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.store});
  final MilaStore store;

  @override
  Widget build(BuildContext context) {
    final completed = store.history.where((run) => run.status == 'completed').length;
    final failed = store.history.where((run) => run.status == 'failed').length;
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.bolt_rounded, color: milaAccent),
          SizedBox(width: 8),
          Text('Mila Agent', style: TextStyle(fontWeight: FontWeight.w800)),
        ]),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          Row(children: [
            Expanded(child: _StatCard(Icons.playlist_add_check_rounded, '${store.tasks.length}', 'Tasks')),
            const SizedBox(width: 9),
            Expanded(child: _StatCard(Icons.check_circle_outline_rounded, '$completed', 'Completed')),
            const SizedBox(width: 9),
            Expanded(child: _StatCard(Icons.error_outline_rounded, '$failed', 'Failed')),
          ]),
          const SizedBox(height: 22),
          Row(children: [
            Text('Accessibility', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const Spacer(),
            const _ServiceStatus(),
          ]),
          const SizedBox(height: 8),
          FutureBuilder<bool>(
            future: MilaBridge.isAccessibilityEnabled(),
            builder: (context, snapshot) {
              final ready = snapshot.data ?? false;
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: ready ? Colors.green.withValues(alpha: .12) : Theme.of(context).colorScheme.errorContainer,
                    child: Icon(ready ? Icons.check_rounded : Icons.accessibility_new_rounded,
                        color: ready ? Colors.green : Theme.of(context).colorScheme.onErrorContainer),
                  ),
                  title: Text(ready ? 'Service ready' : 'Enable Accessibility'),
                  subtitle: Text(ready ? 'Target selection is available' : 'Required to control items in other apps'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: ready ? null : MilaBridge.openAccessibilitySettings,
                ),
              );
            },
          ),
          const SizedBox(height: 20),
          _SectionTitle('Recent tasks'),
          const SizedBox(height: 8),
          if (store.tasks.isEmpty)
            _EmptyCard(
              icon: Icons.touch_app_rounded,
              title: 'No tasks yet',
              action: 'Create task',
              onPressed: () => Navigator.push(context, MaterialPageRoute(
                builder: (_) => TaskEditorPage(store: store, task: AutomationTask(name: 'New task')),
              )),
            )
          else
            ...store.tasks.take(4).map((task) => _TaskTile(
                  task: task,
                  onTap: () => _openTask(context, store, task),
                  onFavorite: () => store.saveTask(task.copyWith(favorite: !task.favorite)),
                )),
          const SizedBox(height: 18),
          _SectionTitle('Recent activity'),
          const SizedBox(height: 8),
          if (store.history.isEmpty)
            const _EmptyCard(icon: Icons.history_rounded, title: 'No runs yet')
          else
            ...store.history.take(5).map((run) => _RunTile(run: run)),
        ],
      ),
    );
  }
}

class _ServiceStatus extends StatelessWidget {
  const _ServiceStatus();

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
        future: MilaBridge.isAccessibilityEnabled(),
        builder: (context, snapshot) => Text(
          snapshot.data == true ? 'ON' : 'OFF',
          style: TextStyle(
            color: snapshot.data == true ? Colors.green : Theme.of(context).colorScheme.error,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard(this.icon, this.value, this.label);
  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 4),
          child: Column(children: [
            Icon(icon, color: milaAccent),
            const SizedBox(height: 7),
            Text(value, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
            Text(label, style: Theme.of(context).textTheme.labelSmall),
          ]),
        ),
      );
}

class AutomationPage extends StatefulWidget {
  const AutomationPage({super.key, required this.store});
  final MilaStore store;

  @override
  State<AutomationPage> createState() => _AutomationPageState();
}

class _AutomationPageState extends State<AutomationPage> {
  final _search = TextEditingController();
  String _filter = 'All';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _newTask() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New task'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: 'Task name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || name == null || name.isEmpty) {
      return;
    }
    final task = AutomationTask(name: name);
    await widget.store.saveTask(task);
    if (!mounted) {
      return;
    }
    await Navigator.push(context, MaterialPageRoute(
      builder: (_) => TaskEditorPage(store: widget.store, task: task),
    ));
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final json = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import tasks'),
        content: TextField(
          controller: controller,
          minLines: 4,
          maxLines: 8,
          decoration: const InputDecoration(hintText: 'Paste exported task JSON'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Import')),
        ],
      ),
    );
    controller.dispose();
    if (json == null || !mounted) {
      return;
    }
    try {
      await widget.store.importTasks(json);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tasks imported')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invalid task export')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final folders = widget.store.folders;
    final tasks = widget.store.tasks.where((task) {
      final matchName = query.isEmpty || task.name.toLowerCase().contains(query);
      final matchFilter = _filter == 'All' ||
          (_filter == 'Favourites' && task.favorite) ||
          (_filter != 'Favourites' && _filter != 'All' && task.folderId == _filter);
      return matchName && matchFilter;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Automation', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Import', onPressed: _import, icon: const Icon(Icons.file_download_outlined)),
          IconButton(
            tooltip: 'Export',
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: widget.store.exportTasks()));
              if (!context.mounted) {
                return;
              }
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Task JSON copied')));
            },
            icon: const Icon(Icons.ios_share_rounded),
          ),
          IconButton(
            tooltip: 'History',
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (_) => _HistorySheet(store: widget.store),
            ),
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newTask,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add task'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search tasks',
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        ),
        SizedBox(
          height: 45,
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            children: [
              _FilterChip('All', _filter == 'All', () => setState(() => _filter = 'All')),
              const SizedBox(width: 7),
              _FilterChip('Favourites', _filter == 'Favourites', () => setState(() => _filter = 'Favourites')),
              ...folders.map((folder) => Padding(
                padding: const EdgeInsets.only(left: 7),
                child: _FilterChip(folder, _filter == folder, () => setState(() => _filter = folder)),
              )),
              const SizedBox(width: 7),
              ActionChip(
                avatar: const Icon(Icons.create_new_folder_outlined, size: 17),
                label: const Text('Folder'),
                onPressed: _newFolder,
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: tasks.isEmpty
              ? const Center(child: _EmptyCard(icon: Icons.inbox_outlined, title: 'No matching tasks'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 92),
                  itemCount: tasks.length,
                  itemBuilder: (context, index) => _TaskTile(
                    task: tasks[index],
                    onTap: () => _openTask(context, widget.store, tasks[index]),
                    onFavorite: () => widget.store.saveTask(tasks[index].copyWith(favorite: !tasks[index].favorite)),
                    onMenu: () => _taskMenu(tasks[index]),
                  ),
                ),
        ),
      ]),
    );
  }

  Future<void> _newFolder() async {
    final controller = TextEditingController();
    final folder = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('New folder'),
        content: TextField(controller: controller, autofocus: true, decoration: const InputDecoration(hintText: 'Folder name')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: const Text('Create')),
        ],
      ),
    );
    controller.dispose();
    if (folder != null && folder.isNotEmpty && mounted) {
      final created = await widget.store.createFolder(folder);
      if (!mounted) {
        return;
      }
      if (created) {
        setState(() => _filter = folder);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That folder already exists or has no name')),
        );
      }
    }
  }

  Future<void> _taskMenu(AutomationTask task) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(leading: const Icon(Icons.folder_outlined), title: const Text('Move to folder'), onTap: () => Navigator.pop(context, 'move')),
        ListTile(leading: const Icon(Icons.copy_rounded), title: const Text('Duplicate'), onTap: () => Navigator.pop(context, 'copy')),
        ListTile(leading: const Icon(Icons.delete_outline_rounded), title: const Text('Delete'), onTap: () => Navigator.pop(context, 'delete')),
      ])),
    );
    if (!mounted) {
      return;
    }
    if (choice == 'copy') {
      await widget.store.duplicateTask(task);
    }
    if (!mounted) {
      return;
    }
    if (choice == 'move') {
      final selected = await showModalBottomSheet<String?>(
        context: context,
        showDragHandle: true,
        builder: (context) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const ListTile(title: Text('Choose folder')),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('No folder'),
              onTap: () => Navigator.pop(context, ''),
            ),
            ...widget.store.folders.map((folder) => ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(folder),
              onTap: () => Navigator.pop(context, folder),
            )),
          ]),
        ),
      );
      if (selected != null) {
        await widget.store.moveTaskToFolder(task.id, selected.isEmpty ? null : selected);
      }
      if (!mounted) {
        return;
      }
    }
    if (choice == 'delete') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Delete task?'),
          content: Text('Delete "${task.name}"?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton.tonal(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
          ],
        ),
      );
      if (ok == true) {
        await widget.store.deleteTask(task.id);
      }
    }
  }
}

class AssistantPage extends StatefulWidget {
  const AssistantPage({super.key, required this.store});
  final MilaStore store;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _controller = TextEditingController();
  final _messages = <_ChatMessage>[
    const _ChatMessage(false, 'Describe what you want to automate. Supported actions become an editable task draft.'),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      return;
    }
    _controller.clear();
    setState(() => _messages.add(_ChatMessage(true, text)));
    final lower = text.toLowerCase();
    final steps = <AutomationStep>[];
    if (lower.contains('double tap')) {
      steps.add(AutomationStep(kind: StepKind.doubleTap));
    } else if (lower.contains('tap') || lower.contains('click')) {
      steps.add(AutomationStep(kind: StepKind.tap));
    }
    if (lower.contains('swipe')) {
      steps.add(AutomationStep(kind: StepKind.swipe));
    }
    if (lower.contains('scroll')) {
      steps.add(AutomationStep(kind: StepKind.scroll));
    }
    if (lower.contains('wait')) {
      steps.add(AutomationStep(kind: StepKind.delay, settings: {'durationMs': widget.store.defaultDelayMs}));
    }
    if (lower.contains('find text') || lower.contains('text appears')) {
      steps.add(AutomationStep(kind: StepKind.findText));
    }
    if (lower.contains('type ') || lower.contains('paste ')) {
      steps.add(AutomationStep(kind: StepKind.typeText));
    }
    if (steps.isEmpty) {
      setState(() => _messages.add(const _ChatMessage(
        false,
        'I could not map that safely. Mention an action such as tap, swipe, scroll, wait, find text or type.',
      )));
      return;
    }
    final task = AutomationTask(
      name: text.length > 32 ? '${text.substring(0, 32)}…' : text,
      steps: steps,
    );
    widget.store.saveTask(task);
    setState(() => _messages.add(_ChatMessage(
      false,
      'Draft saved with ${steps.length} step(s). Open it to pick targets, adjust the steps and test it.',
      task: task,
    )));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('AI Chat', style: TextStyle(fontWeight: FontWeight.w800))),
        body: Column(children: [
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                return Align(
                  alignment: message.fromUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 330),
                    margin: const EdgeInsets.only(bottom: 11),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: message.fromUser
                          ? Theme.of(context).colorScheme.primaryContainer
                          : Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(message.text),
                      if (message.task != null) ...[
                        const SizedBox(height: 10),
                        FilledButton.tonalIcon(
                          onPressed: () => _openTask(context, widget.store, message.task!),
                          icon: const Icon(Icons.edit_rounded),
                          label: const Text('Open draft'),
                        ),
                      ],
                    ]),
                  ),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    minLines: 1,
                    maxLines: 4,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      hintText: 'Describe an automation',
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                    ),
                    onSubmitted: (_) => _send(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(onPressed: _send, icon: const Icon(Icons.arrow_upward_rounded)),
              ]),
            ),
          ),
        ]),
      );
}

class _ChatMessage {
  const _ChatMessage(this.fromUser, this.text, {this.task});
  final bool fromUser;
  final String text;
  final AutomationTask? task;
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});
  final MilaStore store;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Settings', style: TextStyle(fontWeight: FontWeight.w800))),
        body: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
          _SettingsGroup(title: 'Permissions', children: [
            FutureBuilder<bool>(
              future: MilaBridge.isAccessibilityEnabled(),
              builder: (context, snapshot) => ListTile(
                leading: const Icon(Icons.accessibility_new_rounded),
                title: const Text('Accessibility service'),
                subtitle: Text(snapshot.data == true ? 'Enabled' : 'Required for automation'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: MilaBridge.openAccessibilitySettings,
              ),
            ),
          ]),
          const SizedBox(height: 14),
          _SettingsGroup(title: 'Appearance', children: [
            SwitchListTile(
              secondary: const Icon(Icons.dark_mode_outlined),
              title: const Text('Dark mode'),
              value: store.darkMode,
              onChanged: store.setDarkMode,
            ),
          ]),
          const SizedBox(height: 14),
          _SettingsGroup(title: 'Automation', children: [
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Default wait'),
              subtitle: Text('${store.defaultDelayMs} ms'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                var value = store.defaultDelayMs.toDouble();
                final selected = await showDialog<double>(
                  context: context,
                  builder: (context) => StatefulBuilder(
                    builder: (context, update) => AlertDialog(
                      title: const Text('Default wait'),
                      content: Column(mainAxisSize: MainAxisSize.min, children: [
                        Text('${value.round()} ms', style: Theme.of(context).textTheme.titleLarge),
                        Slider(min: 100, max: 5000, divisions: 49, value: value, onChanged: (next) => update(() => value = next)),
                      ]),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                        FilledButton(onPressed: () => Navigator.pop(context, value), child: const Text('Save')),
                      ],
                    ),
                  ),
                );
                if (selected != null) {
                  await store.setDefaultDelay(selected.round());
                }
              },
            ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Clear run history'),
              onTap: () async {
                final confirmed = await showDialog<bool>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Clear history?'),
                    content: const Text('Remove saved run records from this device?'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
                      FilledButton.tonal(onPressed: () => Navigator.pop(context, true), child: const Text('Clear')),
                    ],
                  ),
                );
                if (confirmed == true) {
                  await store.clearHistory();
                }
              },
            ),
          ]),
          const SizedBox(height: 14),
          const _SettingsGroup(title: 'About', children: [
            ListTile(
              leading: Icon(Icons.bolt_rounded, color: milaAccent),
              title: Text('Mila Agent'),
              subtitle: Text('Flutter automation'),
            ),
          ]),
        ]),
      );
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Text(title.toUpperCase(), style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w800, letterSpacing: 1, color: Theme.of(context).colorScheme.primary,
              )),
            ),
            ...children,
          ]),
        ),
      );
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.onTap, required this.onFavorite, this.onMenu});
  final AutomationTask task;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback? onMenu;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          onTap: onTap,
          leading: CircleAvatar(
            backgroundColor: milaAccent.withValues(alpha: .12),
            child: const Icon(Icons.bolt_rounded, color: milaAccent),
          ),
          title: Text(task.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${task.steps.length} steps'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: task.favorite ? 'Unfavourite' : 'Favourite',
              onPressed: onFavorite,
              icon: Icon(task.favorite ? Icons.star_rounded : Icons.star_outline_rounded, color: task.favorite ? Colors.amber : null),
            ),
            if (onMenu != null) IconButton(visualDensity: VisualDensity.compact, onPressed: onMenu, icon: const Icon(Icons.more_vert_rounded)),
          ]),
        ),
      );
}

class _RunTile extends StatelessWidget {
  const _RunTile({required this.run});
  final RunRecord run;

  @override
  Widget build(BuildContext context) {
    final ok = run.status == 'completed';
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ok ? Colors.green : Theme.of(context).colorScheme.error),
        title: Text(run.taskName, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text('${run.status} · ${run.finishedAt.toLocal()}'.split('.').first),
        trailing: Text('${run.stepResults.values.where((value) => value == 'success').length}/${run.stepResults.length}'),
      ),
    );
  }
}

class _HistorySheet extends StatelessWidget {
  const _HistorySheet({required this.store});
  final MilaStore store;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .7,
          child: Column(children: [
            const Padding(padding: EdgeInsets.all(12), child: Text('Run history', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            Expanded(
              child: store.history.isEmpty
                  ? const _EmptyCard(icon: Icons.history_rounded, title: 'No runs yet')
                  : ListView(padding: const EdgeInsets.all(16), children: store.history.map((run) => _RunTile(run: run)).toList()),
            ),
          ]),
        ),
      );
}

class _FilterChip extends StatelessWidget {
  const _FilterChip(this.label, this.selected, this.onTap);
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 3),
        child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap()),
      );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Text(label, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800));
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.title, this.action, this.onPressed});
  final IconData icon;
  final String title;
  final String? action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, color: milaAccent, size: 32),
            const SizedBox(height: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (action != null) ...[
              const SizedBox(height: 12),
              FilledButton.icon(onPressed: onPressed, icon: const Icon(Icons.add_rounded), label: Text(action!)),
            ],
          ]),
        ),
      );
}

void _openTask(BuildContext context, MilaStore store, AutomationTask task) {
  Navigator.push(context, MaterialPageRoute(builder: (_) => TaskEditorPage(store: store, task: task)));
}
