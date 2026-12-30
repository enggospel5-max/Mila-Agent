part of 'main.dart';

class _PermissionBootstrapPage extends StatefulWidget {
  const _PermissionBootstrapPage({super.key});

  @override
  State<_PermissionBootstrapPage> createState() => _PermissionBootstrapPageState();
}

class _PermissionBootstrapPageState extends State<_PermissionBootstrapPage>
    with WidgetsBindingObserver {
  Map<String, dynamic> _status = <String, dynamic>{};
  bool _loading = true;
  bool _starting = false;

  bool get _overlay => _bool(_status['overlayEnabled']);
  bool get _accessibility => _bool(_status['accessibilityEnabled']);
  bool get _battery => _bool(_status['batteryUnrestricted']);
  bool get _notifications => _bool(_status['notificationsAllowed'], true);
  String get _manufacturer => _text(_status['manufacturer']).toLowerCase();
  bool get _needsOemStart => _manufacturer.contains('xiaomi') ||
      _manufacturer.contains('redmi') || _manufacturer.contains('poco');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    try {
      await MilaNative.initialize();
      final value = await MilaNative.dashboard();
      if (mounted) setState(() {
        _status = value;
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() => _loading = false);
      if (mounted) _showMessage(context, 'Could not check Android permissions: $error');
    }
  }

  Future<void> _open(String page) async {
    try {
      await MilaNative.openSystemSettings(page);
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not open Android settings: $error');
    }
  }

  Future<void> _requestNotifications() async {
    try {
      final granted = await MilaNative.requestNotificationsPermission();
      if (!granted && mounted) _showMessage(context, 'Notification permission was not granted');
    } catch (error) {
      if (mounted) _showMessage(context, 'Could not request notifications: $error');
    }
    await _load();
  }

  Future<void> _start() async {
    if (!_overlay || !_accessibility || _starting) return;
    setState(() => _starting = true);
    try {
      final result = await MilaNative.floating(expanded: true);
      if (result['started'] != true) {
        throw StateError(_text(result['message'], 'Android could not start the floating workspace.'));
      }
      await MilaNative.minimizeHostActivity();
    } catch (error) {
      if (mounted) _showMessage(context, error.toString());
    } finally {
      if (mounted) setState(() => _starting = false);
      await _load();
    }
  }

  Widget _permissionRow({
    required IconData icon,
    required String title,
    required bool enabled,
    required String action,
    required VoidCallback onTap,
    bool requiredPermission = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: enabled ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(icon, size: 22, color: enabled ? colors.primary : colors.onSurfaceVariant),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(title, style: Theme.of(context).textTheme.titleSmall),
                      Text(
                        enabled ? 'Enabled' : (requiredPermission ? 'Required' : 'Recommended'),
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: enabled ? colors.primary : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (enabled)
                  Icon(Icons.check_circle_rounded, color: colors.primary, size: 21)
                else
                  TextButton(onPressed: onTap, child: Text(action)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ready = _overlay && _accessibility;
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 32, 20, 24),
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(17),
                              ),
                              child: Icon(Icons.ads_click_rounded, color: colors.onPrimaryContainer, size: 26),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Text(
                                'Mila Agent',
                                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.5,
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip: 'Refresh permissions',
                              onPressed: _load,
                              icon: const Icon(Icons.refresh_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 26),
                        Text('Required', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        _permissionRow(
                          icon: Icons.picture_in_picture_alt_rounded,
                          title: 'Display over other apps',
                          enabled: _overlay,
                          requiredPermission: true,
                          action: 'Allow',
                          onTap: () => _open('overlay'),
                        ),
                        _permissionRow(
                          icon: Icons.touch_app_rounded,
                          title: 'Accessibility',
                          enabled: _accessibility,
                          requiredPermission: true,
                          action: 'Enable',
                          onTap: () => _open('accessibility'),
                        ),
                        const SizedBox(height: 18),
                        Text('Background reliability', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        _permissionRow(
                          icon: Icons.battery_saver_rounded,
                          title: 'Unrestricted battery',
                          enabled: _battery,
                          action: 'Allow',
                          onTap: () => _open('battery'),
                        ),
                        _permissionRow(
                          icon: Icons.notifications_active_outlined,
                          title: 'Notifications',
                          enabled: _notifications,
                          action: 'Allow',
                          onTap: _requestNotifications,
                        ),
                        if (_needsOemStart)
                          _permissionRow(
                            icon: Icons.power_settings_new_rounded,
                            title: 'Xiaomi auto-start',
                            enabled: false,
                            action: 'Open',
                            onTap: () => _open('autostart'),
                          ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: ready && !_starting ? _start : null,
                          icon: _starting
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.open_in_full_rounded),
                          label: const Text('Start floating workspace'),
                          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _FloatingControllerWorkspace extends StatefulWidget {
  const _FloatingControllerWorkspace({super.key});

  @override
  State<_FloatingControllerWorkspace> createState() => _FloatingControllerWorkspaceState();
}

class _FloatingControllerWorkspaceState extends State<_FloatingControllerWorkspace> {
  StreamSubscription<dynamic>? _overlaySubscription;
  Map<String, dynamic> _data = <String, dynamic>{};
  Map<String, dynamic> _overlayState = <String, dynamic>{'mode': 'workspace'};
  bool _loading = true;
  String _search = '';

  List<Map<String, dynamic>> get _tasks => _mapList(_data['tasks']);
  String get _mode => _text(_overlayState['mode'], 'workspace');
  String get _selectedTaskId => _text(_overlayState['taskId']);
  bool get _running => _bool(_overlayState['running']);
  bool get _paused => _bool(_overlayState['paused']);
  bool get _recording => _bool(_overlayState['recording']);

  @override
  void initState() {
    super.initState();
    _overlaySubscription = FlutterScreenOverlay.overlayListener.listen((dynamic value) {
      if (value is! Map || !mounted) return;
      final event = Map<String, dynamic>.from(value);
      if (event['kind'] == 'selection' && event['selection'] is Map) {
        MilaNative.forwardExternalSelection(Map<String, dynamic>.from(event['selection'] as Map));
      } else if (event['kind'] == 'state') {
        setState(() => _overlayState = event);
      }
    });
    _load();
  }

  @override
  void dispose() {
    _overlaySubscription?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await MilaNative.initialize();
      final next = await MilaNative.dashboard();
      if (mounted) setState(() {
        _data = next;
        _loading = false;
      });
    } catch (error) {
      if (mounted) setState(() => _loading = false);
      if (mounted) _showMessage(context, 'Could not load automations: $error');
    }
  }

  Future<void> _send(String action, [Map<String, dynamic> values = const {}]) async {
    try {
      await FlutterScreenOverlay.shareData(<String, dynamic>{
        'kind': 'action',
        'action': action,
        ...values,
      });
    } catch (error) {
      if (mounted) _showMessage(context, 'Controller action failed: $error');
    }
  }

  Future<void> _edit([Map<String, dynamic>? task, String? actionType]) async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => _AutomationEditorPage(
        task: task == null ? null : _copyMap(task),
        initialActionType: actionType,
      ),
    ));
    await _load();
  }

  Future<void> _openAi() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => _AiChatPage(
        tasks: _tasks,
        actionCatalog: _mapList(_data['actionCatalog']),
        onApply: (task) => _edit(task),
      ),
    ));
    await _load();
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => const _FlutterToolScreen(route: 'settings'),
    ));
    await _load();
  }

  Widget _taskRow(Map<String, dynamic> task) {
    final colors = Theme.of(context).colorScheme;
    final id = _text(task['id']);
    final selected = id == _selectedTaskId;
    final enabled = task['enabled'] != false;
    final steps = _mapList(task['steps']).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: selected ? colors.secondaryContainer : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(17),
        child: InkWell(
          borderRadius: BorderRadius.circular(17),
          onTap: enabled ? () => _send('selectTask', <String, dynamic>{'id': id}) : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 10, 7, 10),
            child: Row(
              children: [
                Icon(selected ? Icons.check_circle_rounded : Icons.play_circle_outline_rounded,
                    color: selected ? colors.onSecondaryContainer : colors.onSurfaceVariant, size: 23),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_text(task['name'], 'Untitled automation'),
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text('$steps steps', style: Theme.of(context).textTheme.labelSmall?.copyWith(color: colors.onSurfaceVariant)),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit',
                  onPressed: () => _edit(task),
                  icon: const Icon(Icons.edit_outlined, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_mode != 'workspace' && _mode != 'panel') {
      return const MilaFloatingOverlayApp();
    }
    final colors = Theme.of(context).colorScheme;
    final tasks = _tasks.where((task) => _text(task['name']).toLowerCase().contains(_search.toLowerCase())).toList();
    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 7, 9, 8),
              child: Row(
                children: [
                  Container(
                    width: 37,
                    height: 37,
                    decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(13)),
                    child: Icon(Icons.ads_click_rounded, color: colors.onPrimaryContainer, size: 21),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text('Mila', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
                  IconButton(tooltip: 'Open app', onPressed: () => _send('apps'), icon: const Icon(Icons.apps_rounded)),
                  IconButton(tooltip: 'AI', onPressed: _openAi, icon: const Icon(Icons.auto_awesome_rounded)),
                  IconButton(tooltip: 'Settings', onPressed: _openSettings, icon: const Icon(Icons.tune_rounded)),
                  IconButton(tooltip: 'Collapse', onPressed: () => _send('collapse'), icon: const Icon(Icons.keyboard_arrow_down_rounded)),
                ],
              ),
            ),
            if (_running || _recording)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 7),
                child: Row(
                  children: [
                    Icon(_recording ? Icons.fiber_manual_record_rounded : Icons.circle,
                        size: 9, color: _recording ? colors.error : colors.primary),
                    const SizedBox(width: 7),
                    Expanded(child: Text(
                      _recording ? 'Recording' : (_paused ? 'Paused' : 'Running'),
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                    )),
                    if (_running)
                      IconButton(tooltip: _paused ? 'Resume' : 'Pause',
                          onPressed: () => _send(_paused ? 'resume' : 'pause'),
                          icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded)),
                    IconButton(tooltip: 'Stop', onPressed: () => _send(_recording && !_running ? 'recordStop' : 'stop'),
                        icon: const Icon(Icons.stop_rounded)),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 9),
              child: Row(
                children: [
                  Expanded(child: TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search',
                      prefixIcon: Icon(Icons.search_rounded),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 11),
                    ),
                    onChanged: (value) => setState(() => _search = value),
                  )),
                  const SizedBox(width: 9),
                  IconButton.filledTonal(tooltip: 'New automation', onPressed: () => _edit(),
                      icon: const Icon(Icons.add_rounded)),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : tasks.isEmpty
                      ? Center(child: FilledButton.icon(onPressed: () => _edit(),
                          icon: const Icon(Icons.add_rounded), label: const Text('Create automation')))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.fromLTRB(12, 1, 12, 16),
                            itemCount: tasks.length,
                            itemBuilder: (_, index) => _taskRow(tasks[index]),
                          ),
                        ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                child: Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(
                      onPressed: () => _send(_recording ? 'recordStop' : 'record'),
                      icon: Icon(_recording ? Icons.stop_rounded : Icons.fiber_manual_record_rounded),
                      label: Text(_recording ? 'Stop' : 'Record'),
                    )),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        onPressed: _running
                            ? () => _send('stop')
                            : (_selectedTaskId.isNotEmpty ? () => _send('run', <String, dynamic>{'taskId': _selectedTaskId}) : null),
                        icon: Icon(_running ? Icons.stop_rounded : Icons.play_arrow_rounded),
                        label: Text(_running ? 'Stop' : 'Start'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(tooltip: 'Add tap step',
                        onPressed: () => _edit(null, 'tap'), icon: const Icon(Icons.touch_app_rounded)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
