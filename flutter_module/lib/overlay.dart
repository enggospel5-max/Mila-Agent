import 'dart:async';
import 'dart:math' as math;
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:flutter_screen_overlay/flutter_screen_overlay.dart';

StreamSubscription<dynamic>? _overlayUpdates;

@pragma('vm:entry-point')
void overlayMain() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MilaFloatingOverlayApp());
}

@pragma('vm:entry-point')
void milaOverlayMain() => overlayMain();

class MilaFloatingOverlayApp extends StatefulWidget {
  const MilaFloatingOverlayApp({super.key});

  @override
  State<MilaFloatingOverlayApp> createState() => _MilaFloatingOverlayAppState();
}

class _MilaFloatingOverlayAppState extends State<MilaFloatingOverlayApp> {
  Map<String, dynamic> _state = <String, dynamic>{'mode': 'bubble'};
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  DateTime? _nodePickDeadline;
  DateTime _recordingElapsedAnchor = DateTime.now();
  int _recordingElapsedBaseSeconds = 0;
  Offset? _pointPickerLocal;
  int? _pointPickerX;
  int? _pointPickerY;

  @override
  void initState() {
    super.initState();
    _overlayUpdates = FlutterScreenOverlay.overlayListener.listen((dynamic value) {
      if (value is! Map || !mounted) return;
      final next = Map<String, dynamic>.from(value);
      if (next['kind'] != 'state') return;
      if (next['mode'] == 'nodePicker') {
        final seconds = (next['secondsRemaining'] as num?)?.toInt() ?? 60;
        _nodePickDeadline = DateTime.now().add(Duration(seconds: seconds.clamp(1, 60)));
      } else {
        _nodePickDeadline = null;
      }
      final elapsed = next['elapsedSeconds'];
      if (elapsed is num) {
        _recordingElapsedBaseSeconds = elapsed.toInt();
        _recordingElapsedAnchor = DateTime.now();
      }
      setState(() => _state = next);
    });
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && (
          _state['mode'] == 'clock' ||
          _state['mode'] == 'recording' ||
          _state['mode'] == 'nodePicker'
      )) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _overlayUpdates?.cancel();
    super.dispose();
  }

  Future<void> _action(String action, [Map<String, dynamic> values = const {}]) async {
    try {
      final isHitTest = action == 'nodeHitTest';
      final isPick = action == 'areaSelected' || action == 'pointSelected' ||
          action == 'liveNodeUse' || action == 'gestureSelected' || action == 'nodeClear';
      final isCancelPick = action == 'areaCancel' || action == 'pointCancel' ||
          action == 'nodeCancel' || action == 'livePickCancel';
      final kind = isHitTest ? 'hitTest' : (isPick ? 'pick' : (isCancelPick ? 'cancelPick' : 'action'));
      await FlutterScreenOverlay.shareData(
        <String, dynamic>{'kind': kind, 'action': action, ...values},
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
    final accent = Color(_color(_state['accent'], 0xFF496F91));
    final light = _state['brightness'] == 'light';
    final brightness = light ? Brightness.light : Brightness.dark;
    final panel = Color(_color(_state['panel'], light ? 0xFFF2F3F8 : 0xFF24243A));
    final ink = Color(_color(_state['panelInk'], light ? 0xFF191B22 : 0xFFFFFFFF));
    final colorScheme = ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.expressive,
    );
    return M3EMaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Mila floating controls',
      data: light
          ? M3EThemeData.light(seedColor: accent)
          : M3EThemeData.dark(seedColor: accent),
      autoTheming: false,
      dynamicColoring: false,
      drawUnderSystemBars: true,
      theme: ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: colorScheme,
        scaffoldBackgroundColor: Colors.transparent,
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(48, 48))),
        outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48))),
      ),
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
      case 'livePicker': return _livePicker(accent, panel, ink);
      case 'nodePicker': return _nodePicker(panel, ink);
      case 'nodeDetails': return _nodeDetails(panel, ink);
      case 'recording': return _recordingToolbar(accent, panel, ink);
      case 'areaPicker': return _areaPicker(accent);
      case 'pointPicker': return _pointPicker(accent, panel, ink);
      case 'gestureTrail': return _gestureTrail();
      case 'notice': return _notice(accent, panel, ink);

      default: return const SizedBox.shrink();
    }
  }

  Widget _bubble(Color accent) {
    final recording = _state['recording'] == true;
    final paused = _state['paused'] == true;
    final running = _state['running'] == true;
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.center,
      child: Semantics(
        container: true,
        button: true,
        label: 'Mila floating controller',
        onTap: () => _action('expand'),
        onLongPress: () => _action('stop'),
        child: ExcludeSemantics(
          child: GestureDetector(
            onLongPress: () => _action('stop'),
            onPanUpdate: _move,
            onPanEnd: _moveEnd,
            child: M3EFab(
              size: M3EFabSize.small,
              color: M3EFabColor.primaryFilled,
              tooltip: 'Open Mila controls · long press to stop',
              icon: Icon(
                recording
                    ? Icons.fiber_manual_record_rounded
                    : paused
                        ? Icons.pause_rounded
                        : running
                            ? Icons.autorenew_rounded
                            : Icons.ads_click_rounded,
                size: 21,
                color: scheme.onPrimary,
              ),
              appear: true,
              onPressed: () => _action('expand'),
            ),
          ),
        ),
      ),
    );
  }


  Widget _panel(Color accent, Color panel, Color ink) {
    final vertical = _state['orientation'] == 'vertical';
    final controls = (_state['controls'] is List ? _state['controls'] as List : const [])
        .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    final status = (_state['status'] ?? 'READY').toString();
    final task = (_state['taskName'] ?? '').toString();
    final current = (_state['currentAction'] ?? '').toString();
    final timer = (_state['elapsed'] ?? '00:00:00').toString();
    final count = (_state['count'] ?? '0').toString();
    final progress = (_state['progress'] ?? '').toString();
    final stopCountdown = (_state['stopCountdown'] ?? '').toString();
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: M3ECard(
          variant: M3ECardVariant.elevated,
          color: panel,
          expanded: true,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              GestureDetector(
                onTap: () => _action('tasks'),
                onLongPress: () => _action('more'),
                onPanUpdate: _move,
                onPanEnd: _moveEnd,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 7, 5),
                  child: Row(
                    children: [
                      Container(width: 9, height: 9, decoration: BoxDecoration(color: accent, shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(status, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w800)),
                          if (task.isNotEmpty) Text(task, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: ink.withValues(alpha: .72))),
                        ],
                      )),
                      if (_state['showPerformance'] == true) ...[
                        Text(timer, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: ink, fontFeatures: const [FontFeature.tabularFigures()])),
                        const SizedBox(width: 8),
                        Text(count, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w800)),
                      ],
                      M3EIconButton(tooltip: 'More controls', variant: M3EIconButtonVariant.standard,
                        onPressed: () => _action('more'), icon: Icon(Icons.more_horiz_rounded, color: ink)),
                      M3EIconButton(tooltip: 'Collapse floating controls', variant: M3EIconButtonVariant.standard,
                        onPressed: () => _action('collapse'), icon: Icon(Icons.close_rounded, color: ink)),
                    ],
                  ),
                ),
              ),
              if (current.isNotEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(13, 0, 13, 3),
                  child: Align(alignment: Alignment.centerLeft,
                    child: Text(current, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: ink.withValues(alpha: .78))))),
              if (progress.isNotEmpty || stopCountdown.isNotEmpty)
                Padding(padding: const EdgeInsets.fromLTRB(13, 0, 13, 5),
                  child: Row(children: [
                    Expanded(child: Text(progress, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: ink.withValues(alpha: .62)))),
                    Text(stopCountdown, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: accent, fontWeight: FontWeight.w800)),
                  ])),
              Expanded(
                child: vertical
                    ? ListView(padding: const EdgeInsets.fromLTRB(6, 0, 6, 6),
                        children: controls.map((item) => _control(item, accent, ink, dense: true)).toList())
                    : Align(alignment: Alignment.center,
                        child: SingleChildScrollView(scrollDirection: Axis.horizontal,
                          child: Row(mainAxisSize: MainAxisSize.min,
                            children: controls.map((item) => _control(item, accent, ink)).toList())),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _control(Map<String, dynamic> item, Color accent, Color ink, {bool dense = false}) {
    final action = (item['action'] ?? '').toString();
    final label = (item['label'] ?? action).toString();
    final primary = item['primary'] == true;
    final scheme = Theme.of(context).colorScheme;
    if (dense) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: M3EListItem(
          headline: label,
          leading: Icon(_icon(item['icon']), color: primary ? scheme.primary : ink, size: 20),
          onTap: () => _action(action, <String, dynamic>{
            if (item['taskId'] != null) 'taskId': item['taskId'],
          }),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      child: M3ECard(
        variant: primary ? M3ECardVariant.filled : M3ECardVariant.outlined,
        expanded: true,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        onPressed: () => _action(action, <String, dynamic>{
          if (item['taskId'] != null) 'taskId': item['taskId'],
        }),
        child: SizedBox(
          width: 54,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(_icon(item['icon']), color: primary ? scheme.onPrimaryContainer : ink, size: 21),
              const SizedBox(height: 3),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: primary ? scheme.onPrimaryContainer : ink,
                  fontWeight: FontWeight.w700,
                )),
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
      ('apps', 'Open app', Icons.apps_rounded),
      ('recents', 'Recent apps', Icons.crop_square_rounded),
      ('pointPicker', 'Pick click point', Icons.add_location_alt_rounded),
      ('areaPicker', 'Pick click area', Icons.crop_free_rounded),
      ('buttonPicker', 'Pick button', Icons.touch_app_rounded),
      ('gesturePicker', 'Draw swipe path', Icons.gesture_rounded),
      ('imagePicker', 'Pick image', Icons.image_search_rounded),
      ('textPicker', 'Pick text', Icons.text_fields_rounded),
      ('colorPicker', 'Pick colour', Icons.color_lens_rounded),
      ('clock', 'Clock', Icons.schedule_rounded),
      ('closeMenu', 'Back to controls', Icons.arrow_back_rounded),
    ];
    return _sheet(
      title: 'More controls', panel: panel, ink: ink,
      children: items.map((item) => M3EListItem(headline: item.$2, leading: Icon(item.$3, color: ink, size: 20), onTap: () => _action(item.$1))).toList(),
    );
  }


  Widget _tasks(Color panel, Color ink) {
    final tasks = (_state['tasks'] is List ? _state['tasks'] as List : const [])
        .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    return _sheet(
      title: 'Choose automation',
      panel: panel,
      ink: ink,
      children: tasks.isEmpty
          ? [Padding(padding: const EdgeInsets.all(18), child: Text('No enabled automations', style: TextStyle(color: ink)))]
          : tasks.map((task) => M3EListItem(
              headline: (task['name'] ?? 'Untitled automation').toString(),
              supportingText: (task['actions'] ?? 0).toString() + ' actions',
              leading: Icon(Icons.play_circle_outline_rounded, color: ink, size: 20),
              onTap: () => _action('selectTask', <String, dynamic>{'id': task['id']}),
            )).toList(),
    );
  }


  Widget _apps(Color panel, Color ink) {
    final apps = (_state['apps'] is List ? _state['apps'] as List : const [])
        .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    return _sheet(
      title: 'Launch app',
      panel: panel,
      ink: ink,
      children: apps.isEmpty
          ? [Padding(padding: const EdgeInsets.all(18), child: Text('No launchable apps found', style: TextStyle(color: ink)))]
          : apps.map((app) => M3EListItem(
              headline: (app['label'] ?? app['package']).toString(),
              leading: Icon(Icons.apps_rounded, color: ink, size: 20),
              onTap: () => _action('launchApp', <String, dynamic>{'package': app['package']}),
            )).toList(),
    );
  }


  Widget _sheet({
    required String title,
    required Color panel,
    required Color ink,
    required List<Widget> children,
  }) {
    return Align(
      alignment: Alignment.topRight,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: M3ECard(
          variant: M3ECardVariant.elevated,
          color: panel,
          expanded: true,
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 7, 5),
                child: Row(
                  children: [
                    Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: ink, fontWeight: FontWeight.w800))),
                    M3EIconButton(
                      tooltip: 'Close',
                      variant: M3EIconButtonVariant.standard,
                      onPressed: () => _action('closeMenu'),
                      icon: Icon(Icons.close_rounded, color: ink, size: 19),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: ink.withValues(alpha: .14)),
              Expanded(child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                children: children,
              )),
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
      child: GestureDetector(onPanUpdate: _move, onPanEnd: _moveEnd,
        child: M3ECard(
          variant: M3ECardVariant.elevated, color: panel,
          padding: const EdgeInsets.fromLTRB(14, 7, 6, 7),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text('$hour:$minute:$second', style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: ink, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
            const SizedBox(width: 7),
            M3EIconButton(tooltip: 'Hide clock', variant: M3EIconButtonVariant.standard,
              onPressed: () => _action('clockClose'), icon: Icon(Icons.close_rounded, color: ink, size: 17)),
          ]),
        ),
      ),
    );
  }


  Widget _nodePicker(Color panel, Color ink) {
    final inputOnly = _state['inputOnly'] == true;
    final remaining = _nodePickDeadline == null
        ? ((_state['secondsRemaining'] as num?)?.toInt() ?? 60)
        : _nodePickDeadline!.difference(_now).inSeconds.clamp(0, 60);
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 18, 8, 0),
        child: M3ECard(
          variant: M3ECardVariant.elevated,
          color: panel,
          expanded: true,
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
          child: Row(children: [
            Icon(inputOnly ? Icons.keyboard_alt_rounded : Icons.touch_app_rounded, color: scheme.primary, size: 22),
            const SizedBox(width: 10),
            Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(inputOnly ? 'Pick input field' : 'Pick button or control',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(color: ink, fontWeight: FontWeight.w700)),
              Text(inputOnly ? 'Tap the field to select it' : 'Tap a button or control to select it',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: ink.withValues(alpha: .76))),
            ])),
            M3EChip(label: remaining.toString() + 's', type: M3EChipType.filter, selected: true, onPressed: null),
            const SizedBox(width: 4),
            M3EIconButton(tooltip: 'Cancel', onPressed: () => _action('nodeCancel'),
              icon: Icon(Icons.close_rounded, color: ink), variant: M3EIconButtonVariant.standard),
          ]),
        ),
      ),
    );
  }


  Widget _nodeDetails(Color panel, Color ink) {
    final inputOnly = _state['inputOnly'] == true;
    final label = (_state['label'] ?? '').toString().trim();
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final left = ((_state['left'] as num?)?.toDouble() ?? -1) / dpr;
    final top = ((_state['top'] as num?)?.toDouble() ?? -1) / dpr;
    final right = ((_state['right'] as num?)?.toDouble() ?? -1) / dpr;
    final bottom = ((_state['bottom'] as num?)?.toDouble() ?? -1) / dpr;
    final hasBounds = left >= 0 && top >= 0 && right > left && bottom > top;
    final bounds = hasBounds ? Rect.fromLTRB(left, top, right, bottom) : Rect.zero;
    final accent = Theme.of(context).colorScheme.primary;
    return Stack(
      children: [
        if (hasBounds)
          Positioned.fromRect(
            rect: bounds,
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: accent, width: 2.5),
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: [
                    BoxShadow(color: accent.withValues(alpha: .28), blurRadius: 12, spreadRadius: 2),
                  ],
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                  ),
                ),
              ),
            ),
          ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
            child: Material(
              color: panel,
              elevation: 18,
              borderRadius: BorderRadius.circular(24),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.check_circle_rounded, color: accent, size: 22),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            inputOnly ? 'Field selected' : 'Control selected',
                            style: TextStyle(color: ink, fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Cancel',
                          onPressed: () => _action('nodeCancel'),
                          icon: Icon(Icons.close_rounded, color: ink),
                        ),
                      ],
                    ),
                    M3ECard(variant: M3ECardVariant.filled, color: ink.withValues(alpha: .08), expanded: true,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      child: M3EListItem(
                        headline: label.isEmpty ? (inputOnly ? 'Input field' : 'Selected control') : label,
                        leading: Icon(inputOnly ? Icons.edit_rounded : Icons.touch_app_rounded, color: ink),
                      )),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: M3EButton.outlined(onPressed: () => _action('nodeReselect'), icon: const Icon(Icons.adjust_rounded, size: 18), child: const Text('Adjust'))),
                        const SizedBox(width: 6),
                        Expanded(child: M3EButton.outlined(onPressed: () => _action('nodeClear'), icon: const Icon(Icons.clear_rounded, size: 18), child: const Text('Clear'))),
                        const SizedBox(width: 6),
                        Expanded(child: M3EButton.filled(onPressed: () => _action('nodeUse'), icon: const Icon(Icons.check_rounded, size: 18), child: const Text('Done'))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _recordingToolbar(Color accent, Color panel, Color ink) {
    final paused = _state['paused'] == true;
    final captureEnabled = _state['captureEnabled'] != false;
    final count = (_state['count'] ?? 0).toString();
    final currentSeconds = _recordingElapsedBaseSeconds
        + DateTime.now().difference(_recordingElapsedAnchor).inSeconds.clamp(0, 86400);
    final hours = (currentSeconds ~/ 3600).toString().padLeft(2, '0');
    final minutes = ((currentSeconds ~/ 60) % 60).toString().padLeft(2, '0');
    final seconds = (currentSeconds % 60).toString().padLeft(2, '0');
    final status = paused ? 'PAUSED' : (captureEnabled ? 'RECORDING' : 'TEXT INPUT');
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 22, 5, 0),
        child: Material(
          color: panel,
          elevation: 14,
          borderRadius: BorderRadius.circular(15),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Row(
              children: [
                Icon(Icons.fiber_manual_record_rounded, size: 11, color: paused ? Colors.orangeAccent : Colors.redAccent),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(status, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: ink, fontWeight: FontWeight.w800, fontSize: 10)),
                ),
                Text('$hours:$minutes:$seconds',
                    style: TextStyle(color: ink, fontSize: 10, fontFeatures: const [FontFeature.tabularFigures()])),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: BoxDecoration(color: ink.withValues(alpha: .1), borderRadius: BorderRadius.circular(8)),
                  child: Text(count, style: TextStyle(color: ink, fontSize: 10, fontWeight: FontWeight.w800)),
                ),
                const SizedBox(width: 5),
                M3EIconButton(tooltip: 'Undo last gesture', onPressed: _intValue(count) > 0 ? () => _action('rawUndo') : null,
                  icon: Icon(Icons.undo_rounded, color: ink, size: 19), variant: M3EIconButtonVariant.standard),
                M3EIconButton(tooltip: paused ? 'Resume recording' : 'Pause recording', onPressed: () => _action('rawPause'),
                  icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded, color: accent, size: 20), variant: M3EIconButtonVariant.standard),
                M3EIconButton(tooltip: 'Stop recording', onPressed: () => _action('rawStop'),
                  icon: const Icon(Icons.stop_rounded, color: Colors.redAccent, size: 20), variant: M3EIconButtonVariant.standard),
              ],
            ),
          ),
        ),
      ),
    );
  }

  int _intValue(dynamic value) => value is num ? value.toInt() : int.tryParse(value?.toString() ?? '') ?? 0;

  Widget _notice(Color accent, Color panel, Color ink) {
    final message = (_state['message'] ?? '').toString();
    return IgnorePointer(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Material(
            color: panel,
            elevation: 16,
            borderRadius: BorderRadius.circular(15),
            child: SizedBox.expand(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.info_outline_rounded, color: accent, size: 19),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ink, fontSize: 11, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _gestureTrail() {
    final lines = (_state['lines'] is List ? _state['lines'] as List : const [])
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    final opacity = _intValue(_state['opacity']).clamp(0, 100) / 100.0;
    final pointSize = _intValue(_state['pointSize']).clamp(1, 30).toDouble();
    return IgnorePointer(
      child: CustomPaint(
        painter: _GestureTrailPainter(lines: lines, opacity: opacity, pointSize: pointSize),
        child: const SizedBox.expand(),
      ),
    );
  }


  Widget _livePicker(Color accent, Color panel, Color ink) {
    final purpose = (_state['purpose'] ?? 'node').toString();
    final title = (_state['title'] ?? 'Pick a screen target').toString();
    if (purpose == 'node' || purpose == 'button' || purpose == 'input') {
      return _LiveNodePickerSurface(
        title: title,
        purpose: purpose,
        accent: accent,
        panel: panel,
        ink: ink,
        selectedNode: _state['selectedNode'] is Map
            ? Map<String, dynamic>.from(_state['selectedNode'] as Map)
            : null,
        status: (_state['pickerStatus'] ?? '').toString(),
        onHit: (point) => _action('nodeHitTest', <String, dynamic>{
          'x': point.dx,
          'y': point.dy,
        }),
        onClear: () => _action('nodeClear'),
        onCancel: () => _action('livePickCancel'),
        onDone: () => _action('liveNodeUse'),
      );
    }
    if (purpose == 'point') {
      return _pointPicker(accent, panel, ink);
    }
    if (purpose == 'gesture') {
      return _LiveGesturePathSurface(
        title: title,
        accent: accent,
        panel: panel,
        ink: ink,
        onCancel: () => _action('livePickCancel'),
        onUse: (points) => _action('gestureSelected', <String, dynamic>{
          'points': points.map((point) => <String, double>{
            'x': point.dx,
            'y': point.dy,
          }).toList(),
        }),
      );
    }
    return _AreaSelectionSurface(
      title: title,
      accent: accent,
      backgroundPath: null,
      onCancel: () => _action('livePickCancel'),
      onClear: () => _action('areaClear'),
      onUse: (rect) => _action('areaSelected', <String, dynamic>{
        'left': rect.left,
        'top': rect.top,
        'right': rect.right,
        'bottom': rect.bottom,
      }),
    );
  }

  Widget _pointPicker(Color accent, Color panel, Color ink) {
    final hasPoint = _pointPickerX != null && _pointPickerY != null;
    final dpr = MediaQuery.of(context).devicePixelRatio;
    return Container(
      color: const Color(0x33000000),
      child: Column(
        children: [
          Material(
            color: panel,
            elevation: 10,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                child: Row(
                  children: [
                    Icon(Icons.ads_click_rounded, color: accent, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _state['purpose'] == 'color' ? 'Pick colour' : 'Pick click point',
                            style: TextStyle(color: ink, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            _state['purpose'] == 'color'
                                ? 'Tap the colour to sample'
                                : 'Tap the exact screen location',
                            style: TextStyle(color: ink.withValues(alpha: .65), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    M3EIconButton(tooltip: 'Cancel', onPressed: () => _action('pointCancel'),
                      icon: Icon(Icons.close_rounded, color: ink), variant: M3EIconButtonVariant.standard),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (details) {
                final global = details.globalPosition;
                setState(() {
                  _pointPickerLocal = details.localPosition;
                  _pointPickerX = (global.dx * dpr).round();
                  _pointPickerY = (global.dy * dpr).round();
                });
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (_state['framePath'] is String)
                    Positioned.fill(
                      child: Image.file(
                        File(_state['framePath'] as String),
                        fit: BoxFit.fill,
                        errorBuilder: (_, __, ___) => const SizedBox.expand(),
                      ),
                    ),
                  if (_pointPickerLocal == null)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: .58),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Text('Tap the screen to place the target',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                    ),
                  if (_pointPickerLocal != null)
                    Positioned(
                      left: _pointPickerLocal!.dx - 23,
                      top: _pointPickerLocal!.dy - 23,
                      child: IgnorePointer(
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: accent, width: 3),
                            color: accent.withValues(alpha: .18),
                          ),
                          child: const Icon(Icons.add, color: Colors.white, size: 25),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Material(
            color: panel,
            elevation: 12,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasPoint ? 'Point selected' : 'Tap to select a point',
                        style: TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    M3EButton.text(onPressed: () => _action('pointCancel'), child: const Text('Cancel')),
                    const SizedBox(width: 8),
                    M3EButton.filled(onPressed: hasPoint ? () => _action('pointSelected', <String, dynamic>{'x': _pointPickerX, 'y': _pointPickerY}) : null,
                      icon: const Icon(Icons.check_rounded, size: 18), child: const Text('Done')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _areaPicker(Color accent) {
    return _AreaSelectionSurface(
      title: (_state['title'] ?? 'Select screen area').toString(),
      accent: accent,
      backgroundPath: _state['framePath'] is String ? _state['framePath'] as String : null,
      onCancel: () => _action('areaCancel'),
      onClear: () => _action('areaClear'),
      onUse: (rect) => _action('areaSelected', <String, dynamic>{
        'left': rect.left,
        'top': rect.top,
        'right': rect.right,
        'bottom': rect.bottom,
      }),
    );
  }

  IconData _icon(dynamic key) {
    switch (key?.toString()) {
      case 'play': return Icons.play_arrow_rounded;
      case 'pause': return Icons.pause_rounded;
      case 'stop': return Icons.stop_rounded;
      case 'record': return Icons.fiber_manual_record_rounded;
      case 'tasks': return Icons.playlist_play_rounded;
      case 'apps': return Icons.apps_rounded;
      case 'pick': return Icons.touch_app_rounded;
      case 'gesture': return Icons.gesture_rounded;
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


class _LiveNodePickerSurface extends StatelessWidget {
  const _LiveNodePickerSurface({
    required this.title,
    required this.purpose,
    required this.accent,
    required this.panel,
    required this.ink,
    required this.selectedNode,
    required this.status,
    required this.onHit,
    required this.onClear,
    required this.onCancel,
    required this.onDone,
  });

  final String title;
  final String purpose;
  final Color accent;
  final Color panel;
  final Color ink;
  final Map<String, dynamic>? selectedNode;
  final String status;
  final ValueChanged<Offset> onHit;
  final VoidCallback onClear;
  final VoidCallback onCancel;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final node = selectedNode;
    final rect = node == null ? null : Rect.fromLTRB(
      ((node['left'] as num?)?.toDouble() ?? 0) / dpr,
      ((node['top'] as num?)?.toDouble() ?? 0) / dpr,
      ((node['right'] as num?)?.toDouble() ?? 0) / dpr,
      ((node['bottom'] as num?)?.toDouble() ?? 0) / dpr,
    );
    final label = (node?['nodeText'] ?? node?['nodeDescription'] ?? '').toString().trim();
    final className = (node?['nodeClass'] ?? '').toString().split('.').last;
    final isInput = purpose == 'input';

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => onHit(details.globalPosition),
            child: const SizedBox.expand(),
          ),
        ),
        if (rect != null && rect.width > 0 && rect.height > 0)
          Positioned.fromRect(
            rect: rect,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 140),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  border: Border.all(color: accent, width: 2.5),
                  borderRadius: BorderRadius.circular(9),
                  color: accent.withValues(alpha: .12),
                  boxShadow: [
                    BoxShadow(color: accent.withValues(alpha: .34), blurRadius: 16, spreadRadius: 2),
                  ],
                ),
              ),
            ),
          ),
        Positioned(
          top: 18,
          left: 12,
          right: 12,
          child: Material(
            color: panel.withValues(alpha: .96),
            elevation: 12,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icon(isInput ? Icons.keyboard_alt_rounded : Icons.ads_click_rounded,
                    color: accent, size: 23),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: ink, fontWeight: FontWeight.w800)),
                        Text(
                          node == null ? (isInput ? 'Tap an input field' : 'Tap a button or control')
                              : 'Target highlighted · tap another to change',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: ink.withValues(alpha: .7), fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  M3EIconButton(
                    tooltip: 'Cancel picker',
                    variant: M3EIconButtonVariant.standard,
                    onPressed: onCancel,
                    icon: Icon(Icons.close_rounded, color: ink),
                  ),
                ],
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
            child: Material(
              color: panel.withValues(alpha: .98),
              elevation: 16,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: node == null
                          ? Text(
                              status.isEmpty ? 'Choose the control on the screen' : status,
                              key: const ValueKey<String>('no-node'),
                              style: TextStyle(color: ink.withValues(alpha: .72), fontSize: 12),
                            )
                          : Row(
                              key: ValueKey<String>((node['mapId'] ?? '').toString()),
                              children: [
                                Icon(Icons.check_circle_rounded, color: accent, size: 20),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(label.isEmpty ? className : label,
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: ink, fontWeight: FontWeight.w700)),
                                      Text(className.isEmpty ? 'Screen control' : className,
                                        maxLines: 1, overflow: TextOverflow.ellipsis,
                                        style: TextStyle(color: ink.withValues(alpha: .62), fontSize: 11)),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Change target',
                                  onPressed: onClear,
                                  icon: Icon(Icons.close_rounded, color: ink.withValues(alpha: .65), size: 18),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: onCancel,
                            icon: const Icon(Icons.close_rounded, size: 17),
                            label: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: node == null ? null : onDone,
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: const Text('Use target'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LiveGesturePathSurface extends StatefulWidget {
  const _LiveGesturePathSurface({
    required this.title,
    required this.accent,
    required this.panel,
    required this.ink,
    required this.onCancel,
    required this.onUse,
  });

  final String title;
  final Color accent;
  final Color panel;
  final Color ink;
  final VoidCallback onCancel;
  final ValueChanged<List<Offset>> onUse;

  @override
  State<_LiveGesturePathSurface> createState() => _LiveGesturePathSurfaceState();
}

class _LiveGesturePathSurfaceState extends State<_LiveGesturePathSurface> {
  List<Offset> _points = <Offset>[];
  List<Offset>? _draft;

  void _start(DragStartDetails details) {
    setState(() => _draft = <Offset>[details.localPosition]);
  }

  void _update(DragUpdateDetails details) {
    final draft = _draft;
    if (draft == null) return;
    final point = details.localPosition;
    if ((point - draft.last).distance >= 4) {
      setState(() => _draft = <Offset>[...draft, point]);
    }
  }

  void _end(DragEndDetails details) {
    final draft = _draft;
    if (draft == null) return;
    var length = 0.0;
    for (var i = 1; i < draft.length; i++) length += (draft[i] - draft[i - 1]).distance;
    setState(() {
      if (draft.length >= 2 && length >= 16) _points = List<Offset>.from(draft);
      _draft = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final drawing = _draft ?? _points;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _start,
            onPanUpdate: _update,
            onPanEnd: _end,
            child: CustomPaint(
              painter: _LiveGesturePainter(points: drawing, color: widget.accent),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Positioned(
          top: 18,
          left: 12,
          right: 12,
          child: Material(
            color: widget.panel.withValues(alpha: .96),
            elevation: 12,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              child: Row(
                children: [
                  Icon(Icons.gesture_rounded, color: widget.accent, size: 22),
                  const SizedBox(width: 9),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(widget.title, style: TextStyle(color: widget.ink, fontWeight: FontWeight.w800)),
                      Text('Draw across the live screen', style: TextStyle(color: widget.ink.withValues(alpha: .68), fontSize: 11)),
                    ],
                  )),
                  Text(drawing.length.toString(), style: TextStyle(color: widget.ink.withValues(alpha: .72))),
                  const SizedBox(width: 4),
                  M3EIconButton(tooltip: 'Cancel', onPressed: widget.onCancel,
                    icon: Icon(Icons.close_rounded, color: widget.ink), variant: M3EIconButtonVariant.standard),
                ],
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.bottomCenter,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 14),
            child: Material(
              color: widget.panel.withValues(alpha: .98),
              elevation: 16,
              borderRadius: BorderRadius.circular(24),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(
                  children: [
                    Expanded(child: OutlinedButton.icon(
                      onPressed: _points.isEmpty ? null : () => setState(() => _points = <Offset>[]),
                      icon: const Icon(Icons.delete_outline_rounded, size: 17),
                      label: const Text('Clear'),
                    )),
                    const SizedBox(width: 8),
                    Expanded(child: FilledButton.icon(
                      onPressed: _points.length < 2 ? null : () => widget.onUse(List<Offset>.from(_points)),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Use path'),
                    )),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LiveGesturePainter extends CustomPainter {
  const _LiveGesturePainter({required this.points, required this.color});
  final List<Offset> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) path.lineTo(point.dx, point.dy);
    canvas.drawPath(path, Paint()
      ..color = color.withValues(alpha: .26)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    canvas.drawPath(path, Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(points.first, 9, Paint()..color = Colors.white);
    canvas.drawCircle(points.first, 5, Paint()..color = color);
    canvas.drawCircle(points.last, 9, Paint()..color = color);
    canvas.drawCircle(points.last, 4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _LiveGesturePainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}

class _AreaSelectionSurface extends StatefulWidget {
  const _AreaSelectionSurface({
    required this.title,
    required this.accent,
    this.backgroundPath,
    required this.onCancel,
    required this.onClear,
    required this.onUse,
  });

  final String title;
  final Color accent;
  final String? backgroundPath;
  final VoidCallback onCancel;
  final VoidCallback onClear;
  final ValueChanged<Rect> onUse;

  @override
  State<_AreaSelectionSurface> createState() => _AreaSelectionSurfaceState();
}

class _AreaSelectionSurfaceState extends State<_AreaSelectionSurface> {
  Rect? _selected;
  Rect? _preview;
  Offset? _start;
  int _mode = 0; // 1 draw, 2 move, 3 resize
  int _tool = 1; // 1 Select, 2 Adjust, 3 Resize
  int _handle = -1;
  static const double _minSize = 8;

  int _nearestHandle(Rect rect, Offset point) {
    final points = <Offset>[
      rect.topLeft, Offset(rect.center.dx, rect.top), rect.topRight,
      Offset(rect.right, rect.center.dy), rect.bottomRight,
      Offset(rect.center.dx, rect.bottom), rect.bottomLeft,
      Offset(rect.left, rect.center.dy),
    ];
    for (var i = 0; i < points.length; i++) {
      if ((points[i] - point).distance <= 22) return i;
    }
    return -1;
  }

  void _begin(DragStartDetails details) {
    final point = details.localPosition;
    _start = point;
    if (_tool == 2 && _selected != null && _selected!.contains(point)) {
      _mode = 2;
      _preview = _selected;
      return;
    }
    if (_tool == 3 && _selected != null) {
      _handle = _nearestHandle(_selected!, point);
      if (_handle >= 0) {
        _mode = 3;
        _preview = _selected;
      } else {
        _start = null;
      }
      return;
    }
    _mode = 1;
    _handle = -1;
    _preview = Rect.fromPoints(point, point);
  }

  void _update(DragUpdateDetails details) {
    final start = _start;
    if (start == null) return;
    final point = details.localPosition;
    final bounds = MediaQuery.sizeOf(context);
    setState(() {
      if (_mode == 1) {
        _preview = Rect.fromPoints(start, point).intersect(Offset.zero & bounds);
      } else if (_mode == 2 && _selected != null) {
        final dx = point.dx - start.dx;
        final dy = point.dy - start.dy;
        final left = (_selected!.left + dx).clamp(0.0, bounds.width - _selected!.width);
        final top = (_selected!.top + dy).clamp(0.0, bounds.height - _selected!.height);
        _preview = Rect.fromLTWH(left, top, _selected!.width, _selected!.height);
      } else if (_mode == 3 && _selected != null) {
        final rect = _selected!;
        var left = rect.left;
        var top = rect.top;
        var right = rect.right;
        var bottom = rect.bottom;
        if (_handle == 0 || _handle == 6 || _handle == 7) left = point.dx;
        if (_handle == 0 || _handle == 1 || _handle == 2) top = point.dy;
        if (_handle == 2 || _handle == 3 || _handle == 4) right = point.dx;
        if (_handle == 4 || _handle == 5 || _handle == 6) bottom = point.dy;
        left = left.clamp(0.0, bounds.width);
        right = right.clamp(0.0, bounds.width);
        top = top.clamp(0.0, bounds.height);
        bottom = bottom.clamp(0.0, bounds.height);
        _preview = Rect.fromLTRB(math.min(left, right), math.min(top, bottom),
            math.max(left, right), math.max(top, bottom));
      }
    });
  }

  void _end(DragEndDetails details) {
    final next = _preview;
    setState(() {
      if (next != null && next.width >= _minSize && next.height >= _minSize) {
        _selected = next;
      } else if (_mode == 1) {
        _selected = null;
      }
      _preview = null;
      _start = null;
      _mode = 0;
      _handle = -1;
    });
  }

  Widget _toolButton(String label, IconData icon, int tool, bool enabled) {
    final selected = _tool == tool;
    return Expanded(
      child: selected
          ? FilledButton.tonalIcon(
              onPressed: enabled ? () => setState(() => _tool = tool) : null,
              icon: Icon(icon, size: 17),
              label: Text(label),
            )
          : OutlinedButton.icon(
              onPressed: enabled ? () => setState(() => _tool = tool) : null,
              icon: Icon(icon, size: 17),
              label: Text(label),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rect = _preview ?? _selected;
    return Stack(
      children: [
        if (widget.backgroundPath != null)
          Positioned.fill(
            child: Image.file(
              File(widget.backgroundPath!),
              fit: BoxFit.fill,
              errorBuilder: (_, __, ___) => const SizedBox.expand(),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _begin,
            onPanUpdate: _update,
            onPanEnd: _end,
            child: CustomPaint(
              painter: _AreaSelectionPainter(rect: rect, accent: widget.accent),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Positioned(
          top: 22,
          left: 16,
          right: 16,
          child: IgnorePointer(
            child: Material(
              color: const Color(0xDD25263A),
              borderRadius: BorderRadius.circular(14),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                child: Column(
                  children: [
                    Text(widget.title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                    const SizedBox(height: 3),
                    const Text('Drag to select · move inside · drag a handle to resize',
                        textAlign: TextAlign.center, style: TextStyle(color: Colors.white70, fontSize: 12)),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 20,
          left: 12,
          right: 12,
          child: Material(
            color: Theme.of(context).colorScheme.surfaceContainer,
            elevation: 10,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _toolButton('Select', Icons.crop_free_rounded, 1, true),
                      const SizedBox(width: 6),
                      _toolButton('Adjust', Icons.open_with_rounded, 2, _selected != null),
                      const SizedBox(width: 6),
                      _toolButton('Resize', Icons.aspect_ratio_rounded, 3, _selected != null),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: widget.onCancel,
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _selected == null ? null : () {
                            setState(() {
                              _selected = null;
                              _preview = null;
                              _tool = 1;
                            });
                            widget.onClear();
                          },
                          child: const Text('Clear'),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: FilledButton(
                          onPressed: _selected == null ? null : () => widget.onUse(_selected!),
                          child: const Text('Done'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _GestureTrailPainter extends CustomPainter {
  const _GestureTrailPainter({
    required this.lines,
    required this.opacity,
    required this.pointSize,
  });

  final List<Map<String, dynamic>> lines;
  final double opacity;
  final double pointSize;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF8A80FF).withValues(alpha: opacity)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, pointSize - 1)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final points = Paint()
      ..color = Colors.white.withValues(alpha: opacity)
      ..style = PaintingStyle.fill;
    for (final line in lines) {
      final sx = (line['sx'] as num?)?.toDouble() ?? 0;
      final sy = (line['sy'] as num?)?.toDouble() ?? 0;
      final ex = (line['ex'] as num?)?.toDouble() ?? 0;
      final ey = (line['ey'] as num?)?.toDouble() ?? 0;
      canvas.drawLine(Offset(sx, sy), Offset(ex, ey), paint);
      canvas.drawCircle(Offset(sx, sy), pointSize, points);
      canvas.drawCircle(Offset(ex, ey), pointSize, points);
    }
  }

  @override
  bool shouldRepaint(covariant _GestureTrailPainter oldDelegate) =>
      oldDelegate.lines != lines || oldDelegate.opacity != opacity || oldDelegate.pointSize != pointSize;
}

class _AreaSelectionPainter extends CustomPainter {
  const _AreaSelectionPainter({required this.rect, required this.accent});

  final Rect? rect;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0x77000000));
    final selection = rect;
    if (selection != null) {
      canvas.drawRect(selection, Paint()..blendMode = BlendMode.clear);
      canvas.drawRect(selection, Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
      final points = <Offset>[
        selection.topLeft, Offset(selection.center.dx, selection.top), selection.topRight,
        Offset(selection.right, selection.center.dy), selection.bottomRight,
        Offset(selection.center.dx, selection.bottom), selection.bottomLeft,
        Offset(selection.left, selection.center.dy),
      ];
      final fill = Paint()..color = const Color(0xFF2B2850);
      final stroke = Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.5;
      for (final point in points) {
        canvas.drawCircle(point, 5.5, fill);
        canvas.drawCircle(point, 5.5, stroke);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AreaSelectionPainter oldDelegate) =>
      oldDelegate.rect != rect || oldDelegate.accent != accent;
}

