import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const MethodChannel _milaOverlayChannel = MethodChannel('mila.agent/overlay');

@pragma('vm:entry-point')
void milaOverlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MilaFloatingOverlayApp());
}

class MilaFloatingOverlayApp extends StatefulWidget {
  const MilaFloatingOverlayApp({super.key});

  @override
  State<MilaFloatingOverlayApp> createState() => _MilaFloatingOverlayAppState();
}

class _MilaFloatingOverlayAppState extends State<MilaFloatingOverlayApp> {
  Map<String, dynamic> _state = <String, dynamic>{'mode': 'bubble'};
  Timer? _clockTimer;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    _milaOverlayChannel.setMethodCallHandler((call) async {
      if (call.method == 'updateState' && call.arguments is Map && mounted) {
        setState(() => _state = Map<String, dynamic>.from(call.arguments as Map));
      }
    });
    _milaOverlayChannel.invokeMethod<void>('ready');
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _state['mode'] == 'clock') setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _milaOverlayChannel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _action(String action, [Map<String, dynamic> values = const {}]) async {
    try {
      await _milaOverlayChannel.invokeMethod<void>(
        'overlayAction',
        <String, dynamic>{'action': action, ...values},
      );
    } catch (_) {}
  }

  void _move(DragUpdateDetails details) {
    _action('move', <String, dynamic>{'dx': details.delta.dx, 'dy': details.delta.dy});
  }

  void _moveEnd(DragEndDetails details) {
    _action('moveEnd');
  }

  int _color(dynamic value, int fallback) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) {
      final raw = value.replaceFirst('#', '');
      final parsed = int.tryParse(raw, radix: 16);
      if (parsed != null) return raw.length <= 6 ? 0xFF000000 | parsed : parsed;
    }
    return fallback;
  }

  @override
  Widget build(BuildContext context) {
    final mode = (_state['mode'] ?? 'bubble').toString();
    final accent = Color(_color(_state['accent'], 0xFF6A5ACD));
    final panel = Color(_color(_state['panel'], 0xFF24243A));
    final ink = Color(_color(_state['panelInk'], 0xFFFFFFFF));
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: accent),
      home: Scaffold(
        backgroundColor: Colors.transparent,
        body: SizedBox.expand(child: _buildMode(mode, accent, panel, ink)),
      ),
    );
  }

  Widget _buildMode(String mode, Color accent, Color panel, Color ink) {
    switch (mode) {
      case 'bubble': return _bubble(accent);
      case 'panel': return _panel(accent, panel, ink);
      case 'more': return _menu(panel, ink);
      case 'tasks': return _tasks(panel, ink);
      case 'apps': return _apps(panel, ink);
      case 'clock': return _clock(panel, ink);
      default: return const SizedBox.shrink();
    }
  }

  Widget _bubble(Color accent) {
    final recording = _state['recording'] == true;
    final paused = _state['paused'] == true;
    return Align(
      alignment: Alignment.center,
      child: GestureDetector(
        onTap: () => _action('expand'),
        onLongPress: () => _action('stop'),
        onPanUpdate: _move,
        onPanEnd: _moveEnd,
        child: Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(19),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 4))],
          ),
          child: Icon(
            recording ? Icons.fiber_manual_record_rounded : (paused ? Icons.pause_rounded : Icons.bolt_rounded),
            color: Colors.white,
            size: 28,
          ),
        ),
      ),
    );
  }

  Widget _panel(Color accent, Color panel, Color ink) {
    final vertical = _state['orientation'] == 'vertical';
    final controls = (_state['controls'] is List ? _state['controls'] as List : const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final status = (_state['status'] ?? 'READY').toString();
    final task = (_state['taskName'] ?? '').toString();
    final current = (_state['currentAction'] ?? '').toString();
    final timer = (_state['elapsed'] ?? '00:00:00').toString();
    final count = (_state['count'] ?? '0').toString();
    final progress = (_state['progress'] ?? '').toString();
    final stopCountdown = (_state['stopCountdown'] ?? '').toString();
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: panel,
          elevation: 10,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: SizedBox.expand(
            child: Column(
              children: [
                GestureDetector(
                  onTap: () => _action('tasks'),
                  onLongPress: () => _action('more'),
                  onPanUpdate: _move,
                  onPanEnd: _moveEnd,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 9, 8, 6),
                    child: Row(
                      children: [
                        Icon(Icons.circle, size: 10, color: accent),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(status, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 11)),
                              if (task.isNotEmpty)
                                Text(task, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: ink.withValues(alpha: .72), fontSize: 10)),
                            ],
                          ),
                        ),
                        if (_state['showPerformance'] == true) ...[
                          Text(timer, style: TextStyle(color: ink, fontSize: 10,
                            fontFeatures: const [FontFeature.tabularFigures()])),
                          const SizedBox(width: 8),
                          Text(count, style: TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w700)),
                        ],
                      ],
                    ),
                  ),
                ),
                if (current.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 3),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(current, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ink.withValues(alpha: .78), fontSize: 10)),
                    ),
                  ),
                if (progress.isNotEmpty || stopCountdown.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                    child: Row(
                      children: [
                        Expanded(child: Text(progress, style: TextStyle(color: ink.withValues(alpha: .62), fontSize: 9))),
                        Text(stopCountdown, style: TextStyle(color: accent, fontSize: 9, fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                Expanded(
                  child: vertical
                      ? ListView(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                          children: controls.map((item) => _control(item, accent, ink, dense: true)).toList(),
                        )
                      : Align(
                          alignment: Alignment.center,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: controls.map((item) => _control(item, accent, ink)).toList(),
                            ),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _control(Map<String, dynamic> item, Color accent, Color ink, {bool dense = false}) {
    final action = (item['action'] ?? '').toString();
    final label = (item['label'] ?? action).toString();
    final primary = item['primary'] == true;
    final color = primary ? accent : ink.withValues(alpha: .09);
    final foreground = primary ? Colors.white : ink;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: dense ? 2 : 4, vertical: dense ? 2 : 1),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _action(action),
        child: Container(
          width: dense ? double.infinity : 55,
          padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 2, vertical: 5),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
          child: dense
              ? Row(children: [Icon(_icon(item['icon']), size: 19, color: foreground), const SizedBox(width: 8),
                  Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: foreground, fontSize: 10, fontWeight: FontWeight.w700)))])
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_icon(item['icon']), size: 20, color: foreground),
                    const SizedBox(height: 2),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: foreground, fontSize: 9, fontWeight: FontWeight.w700)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _menu(Color panel, Color ink) {
    const items = <(String, String, IconData)>[
      ('home', 'Android Home', Icons.home_rounded),
      ('back', 'Back', Icons.arrow_back_rounded),
      ('recents', 'Recent apps', Icons.crop_square_rounded),
      ('apps', 'Launch app', Icons.apps_rounded),
      ('buttonPicker', 'Button recognition', Icons.touch_app_rounded),
      ('imagePicker', 'Image recognition', Icons.image_search_rounded),
      ('textPicker', 'Text recognition', Icons.text_fields_rounded),
      ('colorPicker', 'Color recognition', Icons.color_lens_rounded),
      ('clock', 'Clock', Icons.schedule_rounded),
      ('toggleLock', 'Panel movement lock', Icons.lock_outline_rounded),
      ('openMila', 'Open Mila', Icons.open_in_new_rounded),
      ('closeMenu', 'Close', Icons.close_rounded),
    ];
    return _sheet(
      title: 'More controls',
      panel: panel,
      ink: ink,
      children: items.map((item) => ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        leading: Icon(item.$3, color: ink, size: 20),
        title: Text(item.$2, style: TextStyle(color: ink, fontSize: 12)),
        onTap: () => _action(item.$1),
      )).toList(),
    );
  }

  Widget _tasks(Color panel, Color ink) {
    final tasks = (_state['tasks'] is List ? _state['tasks'] as List : const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return _sheet(
      title: 'Choose automation',
      panel: panel,
      ink: ink,
      children: tasks.isEmpty
          ? [Padding(padding: const EdgeInsets.all(18), child: Text('No enabled automations', style: TextStyle(color: ink)))]
          : tasks.map((task) => ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: Icon(Icons.play_circle_outline_rounded, color: ink, size: 20),
              title: Text((task['name'] ?? 'Untitled automation').toString(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink, fontSize: 12)),
              subtitle: Text("${task['actions'] ?? 0} actions",
                  style: TextStyle(color: ink.withValues(alpha: .65), fontSize: 10)),
              onTap: () => _action('selectTask', <String, dynamic>{'id': task['id']}),
            )).toList(),
    );
  }

  Widget _apps(Color panel, Color ink) {
    final apps = (_state['apps'] is List ? _state['apps'] as List : const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    return _sheet(
      title: 'Launch app',
      panel: panel,
      ink: ink,
      children: apps.isEmpty
          ? [Padding(padding: const EdgeInsets.all(18), child: Text('No launchable apps found', style: TextStyle(color: ink)))]
          : apps.map((app) => ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: Icon(Icons.apps_rounded, color: ink, size: 20),
              title: Text((app['label'] ?? app['package']).toString(),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: ink, fontSize: 12)),
              onTap: () => _action('launchApp', <String, dynamic>{'package': app['package']}),
            )).toList(),
    );
  }

  Widget _sheet({required String title, required Color panel, required Color ink, required List<Widget> children}) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Material(
          color: panel,
          elevation: 12,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 8, 7),
                child: Row(
                  children: [
                    Expanded(child: Text(title, style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 13))),
                    IconButton(
                      tooltip: 'Close',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _action('closeMenu'),
                      icon: Icon(Icons.close_rounded, color: ink, size: 19),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: ink.withValues(alpha: .14)),
              Expanded(child: ListView(padding: EdgeInsets.zero, children: children)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _clock(Color panel, Color ink) {
    final hour = _now.hour.toString().padLeft(2, '0');
    final minute = _now.minute.toString().padLeft(2, '0');
    final second = _now.second.toString().padLeft(2, '0');
    return Align(
      alignment: Alignment.center,
      child: GestureDetector(
        onPanUpdate: _move,
        onPanEnd: _moveEnd,
        child: Material(
          color: panel,
          elevation: 10,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$hour:$minute:$second',
                    style: TextStyle(color: ink, fontSize: 18, fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 7),
                IconButton(
                  tooltip: 'Hide clock',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _action('clockClose'),
                  icon: Icon(Icons.close_rounded, color: ink, size: 17),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  IconData _icon(dynamic key) {
    switch (key?.toString()) {
      case 'play': return Icons.play_arrow_rounded;
      case 'pause': return Icons.pause_rounded;
      case 'stop': return Icons.stop_rounded;
      case 'record': return Icons.fiber_manual_record_rounded;
      case 'save': return Icons.save_rounded;
      case 'undo': return Icons.undo_rounded;
      case 'mini': return Icons.picture_in_picture_alt_rounded;
      case 'close': return Icons.close_rounded;
      case 'more': return Icons.more_horiz_rounded;
      case 'settings': return Icons.settings_rounded;
      default: return Icons.bolt_rounded;
    }
  }
}
