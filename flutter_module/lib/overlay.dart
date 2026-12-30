import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:material_3_expressive/material_3_expressive.dart';
import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter_screen_overlay/flutter_screen_overlay.dart';

import 'floating_workspace.dart' show MilaFloatingWorkspace;
import 'mila_runtime.dart' show MilaNative;

StreamSubscription<dynamic>? _overlayUpdates;
StreamSubscription<Map<String, dynamic>>? _localStateUpdates;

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
  Map<String, dynamic> _state = <String, dynamic>{'mode': 'workspace'};
  Timer? _clockTimer;
  DateTime _now = DateTime.now();
  DateTime? _nodePickDeadline;
  DateTime _recordingElapsedAnchor = DateTime.now();
  int _recordingElapsedBaseSeconds = 0;
  int _workspaceWidth = 360;
  int _workspaceHeight = 560;
  Timer? _workspaceResizeTimer;
  Offset? _pointPickerLocal;
  int? _pointPickerX;
  int? _pointPickerY;
  final List<Offset> _pointPickerPoints = <Offset>[];

  @override
  void initState() {
    super.initState();
    _overlayUpdates = FlutterScreenOverlay.overlayListener.listen((dynamic value) {
      if (value is! Map || !mounted) return;
      final next = Map<String, dynamic>.from(value);
      if (next['kind'] == 'action') {
        unawaited(_handleCompactAction((next['action'] ?? '').toString()));
        return;
      }
      if (next['kind'] != 'state') return;
      next.remove('kind');
      _applyOverlayState(next);
    });
    _localStateUpdates = MilaNative.overlayStates.listen(_applyOverlayState);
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

  void _applyOverlayState(Map<String, dynamic> next) {
    MilaNative.rememberOverlayState(next);
    final width = next['workspaceWidth'];
    final height = next['workspaceHeight'];
    if (width is num && width > 0) _workspaceWidth = width.toInt();
    if (height is num && height > 0) _workspaceHeight = height.toInt();
    if (width is num && height is num) {
      MilaNative.rememberFloatingWindowSize(width.toInt(), height.toInt());
    }
    if (!mounted) return;
    if (_state['mode'] != next['mode']) {
      if (next['mode'] == 'pointPicker') {
        _pointPickerLocal = null;
        _pointPickerX = null;
        _pointPickerY = null;
        _pointPickerPoints.clear();
      }
      if (next['mode'] == 'nodePicker') {
        final seconds = (next['secondsRemaining'] as num?)?.toInt() ?? 60;
        _nodePickDeadline = DateTime.now().add(Duration(seconds: seconds.clamp(1, 60)));
      } else {
        _nodePickDeadline = null;
      }
    }
    final elapsed = next['elapsedSeconds'];
    if (elapsed is num) {
      _recordingElapsedBaseSeconds = elapsed.toInt();
      _recordingElapsedAnchor = DateTime.now();
    }
    setState(() => _state = Map<String, dynamic>.from(next));
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _workspaceResizeTimer?.cancel();
    _overlayUpdates?.cancel();
    _localStateUpdates?.cancel();
    super.dispose();
  }

  Future<void> _handleCompactAction(String action) async {
    try {
      switch (action) {
        case 'expand':
        case 'panel':
          await MilaNative.expandFloating(
            width: _workspaceWidth,
            height: _workspaceHeight,
          );
          break;
        case 'close':
          await MilaNative.stopAutomation();
          await FlutterScreenOverlay.closeOverlay();
          break;
        default:
          break;
      }
    } catch (_) {}
  }

  Future<void> _action(String action, [Map<String, dynamic> values = const {}]) async {
    try {
      final isPick = action == 'areaSelected' ||
          action == 'pointSelected' ||
          action == 'gestureSelected' ||
          action == 'multiGestureSelected' ||
          action == 'multiPointSelected';
      final isCancelPick = action == 'areaCancel' ||
          action == 'pointCancel' || action == 'nodeCancel';
      final kind = isPick ? 'pick' : (isCancelPick ? 'cancelPick' : 'action');
      MilaNative.dispatchOverlayMessage(
        <String, dynamic>{'kind': kind, 'action': action, ...values},
      );
    } catch (_) {}
  }

  void _move(DragUpdateDetails details) {
    if (_state['moveLocked'] == true) return;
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
    final storedAccent = _state['accent'];
    final panel = Color(_color(_state['panel'], 0xFF24243A));
    final ink = Color(_color(_state['panelInk'], 0xFFFFFFFF));
    final mode = (_state['mode'] ?? 'bubble').toString();
    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        final systemScheme = darkDynamic ?? ColorScheme.fromSeed(
          seedColor: const Color(0xFF6A5ACD),
          brightness: Brightness.dark,
          dynamicSchemeVariant: DynamicSchemeVariant.expressive,
        );
        final accent = storedAccent is num
            ? Color(storedAccent.toInt())
            : systemScheme.primary;
        final colorScheme = ColorScheme.fromSeed(
          seedColor: accent,
          brightness: Brightness.dark,
          dynamicSchemeVariant: DynamicSchemeVariant.expressive,
        );
        return M3EMaterialApp(
          debugShowCheckedModeBanner: false,
          title: 'Mila floating controls',
          data: M3EThemeData.dark(seedColor: accent),
          autoTheming: false,
          dynamicColoring: false,
          drawUnderSystemBars: true,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: colorScheme,
            scaffoldBackgroundColor: Colors.transparent,
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            ),
            outlinedButtonTheme: OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            ),
          ),
          home: Scaffold(
            backgroundColor: Colors.transparent,
            body: Stack(
              fit: StackFit.expand,
              children: [
                if (mode == 'workspace' || _isPickerMode(mode))
                  Positioned.fill(
                    child: Offstage(
                      offstage: _isPickerMode(mode),
                      child: _workspaceShell(),
                    ),
                  ),
                if (_isPickerMode(mode))
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      reverseDuration: const Duration(milliseconds: 170),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: .985, end: 1).animate(animation),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey<String>(mode),
                        child: _buildMode(mode, accent, panel, ink),
                      ),
                    ),
                  ),
                if (!_isPickerMode(mode) && mode != 'workspace')
                  Positioned.fill(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 280),
                      reverseDuration: const Duration(milliseconds: 190),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, animation) => FadeTransition(
                        opacity: animation,
                        child: ScaleTransition(
                          scale: Tween<double>(begin: .975, end: 1).animate(animation),
                          child: child,
                        ),
                      ),
                      child: KeyedSubtree(
                        key: ValueKey<String>(mode),
                        child: _buildMode(mode, accent, panel, ink),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  bool _isPickerMode(String mode) => const <String>{
    'nodePicker',
    'nodeDetails',
    'areaPicker',
    'pointPicker',
    'gesturePicker',
    'gestureTrail',
  }.contains(mode);

  Widget _buildMode(String mode, Color accent, Color panel, Color ink) {
    switch (mode) {
      case 'bubble': return _bubble(accent);
      case 'workspace': return _workspaceShell();
      case 'panel': return _panel(accent, panel, ink);
      case 'more': return _menu(panel, ink);
      case 'tasks': return _tasks(panel, ink);
      case 'apps': return _apps(panel, ink);
      case 'clock': return _clock(panel, ink);
      case 'nodePicker': return _nodePicker(panel, ink);
      case 'nodeDetails': return _nodeDetails(panel, ink);
      case 'recording': return _recordingToolbar(accent, panel, ink);
      case 'areaPicker': return _areaPicker(accent);
      case 'pointPicker': return _pointPicker(accent, panel, ink);
      case 'gesturePicker': return _gesturePicker(accent, panel, ink);
      case 'gestureTrail': return _gestureTrail();
      case 'notice': return _notice(accent, panel, ink);

      default: return const SizedBox.shrink();
    }
  }

  void _resizeWorkspace(DragUpdateDetails details) {
    final views = ui.PlatformDispatcher.instance.views;
    final view = views.isEmpty ? null : views.first;
    final dpr = view?.devicePixelRatio ?? 1.0;
    final screenWidth = view == null ? 460 : (view.physicalSize.width / dpr).round();
    final screenHeight = view == null ? 740 : (view.physicalSize.height / dpr).round();
    final maxWidth = (screenWidth - 24).clamp(280, 460);
    final maxHeight = (screenHeight - 100).clamp(420, 740);
    _workspaceWidth = (_workspaceWidth + details.delta.dx.round()).clamp(280, maxWidth).toInt();
    _workspaceHeight = (_workspaceHeight + details.delta.dy.round()).clamp(420, maxHeight).toInt();
    MilaNative.rememberFloatingWindowSize(_workspaceWidth, _workspaceHeight);
    _workspaceResizeTimer?.cancel();
    _workspaceResizeTimer = Timer(const Duration(milliseconds: 36), () {
      unawaited(_commitWorkspaceSize());
    });
  }

  Future<void> _commitWorkspaceSize() async {
    try {
      await FlutterScreenOverlay.resizeOverlay(
        _workspaceWidth,
        _workspaceHeight,
        false,
      );
      await FlutterScreenOverlay.updateFlag(OverlayFlag.focusPointer);
    } catch (_) {}
  }

  Widget _workspaceShell() {
    final scheme = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: scheme.outlineVariant.withValues(alpha: .58)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: .24),
                blurRadius: 24,
                spreadRadius: 1,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: _move,
                onPanEnd: _moveEnd,
                child: SizedBox(
                  height: 17,
                  child: Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      decoration: BoxDecoration(
                        color: scheme.onSurfaceVariant.withValues(alpha: .48),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
              const Expanded(child: MilaFloatingWorkspace()),
            ],
          ),
        ),
        Positioned(
          right: 5,
          bottom: 5,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: _resizeWorkspace,
            onPanEnd: (_) {
              _workspaceResizeTimer?.cancel();
              unawaited(_commitWorkspaceSize());
            },
            child: Tooltip(
              message: 'Resize floating workspace',
              child: SizedBox(
                width: 25,
                height: 25,
                child: Center(
                  child: Icon(
                    Icons.open_in_full_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant.withValues(alpha: .65),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _bubble(Color accent) {
    final recording = _state['recording'] == true;
    final paused = _state['paused'] == true;
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.center,
      child: Semantics(
        container: true,
        button: true,
        label: 'Mila floating controller',
        onTap: () => _action('expand'),
        onLongPress: () => _action('close'),
        child: ExcludeSemantics(
          child: GestureDetector(
            onLongPress: () => _action('close'),
            child: M3EFab(
              size: M3EFabSize.small,
              color: M3EFabColor.primaryFilled,
              tooltip: 'Open Mila workspace · long press to close',
              icon: Icon(
                recording ? Icons.fiber_manual_record_rounded : (paused ? Icons.pause_rounded : Icons.ads_click_rounded),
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
    final running = _state['running'] == true;
    final paused = _state['paused'] == true;
    final rawControls = (_state['controls'] is List ? _state['controls'] as List : const [])
        .whereType<Map>().map((item) => Map<String, dynamic>.from(item)).toList();
    final controls = rawControls.isNotEmpty ? rawControls : <Map<String, dynamic>>[
      <String, dynamic>{
        'action': running ? (paused ? 'resume' : 'pause') : 'tasks',
        'label': running ? (paused ? 'Resume' : 'Pause') : 'Choose',
        'icon': running ? (paused ? 'play' : 'pause') : 'touch_app',
        'primary': true,
      },
      <String, dynamic>{'action': 'stop', 'label': 'Stop', 'icon': 'stop'},
      <String, dynamic>{'action': 'tasks', 'label': 'Tasks', 'icon': 'list'},
      <String, dynamic>{'action': 'more', 'label': 'More', 'icon': 'more'},
    ];
    final status = (_state['status'] ?? (running ? 'RUNNING' : 'READY')).toString();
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
          onTap: () => _action(action),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
      child: M3ECard(
        variant: primary ? M3ECardVariant.filled : M3ECardVariant.outlined,
        expanded: true,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
        onPressed: () => _action(action),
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
    final items = <(String, String, IconData)>[
      ('home', 'Android Home', Icons.home_rounded), ('back', 'Back', Icons.arrow_back_rounded),
      ('recents', 'Recent apps', Icons.crop_square_rounded), ('apps', 'Launch app', Icons.apps_rounded),
      ('tasks', 'Choose automation', Icons.play_circle_outline_rounded), ('panel', 'Controller', Icons.dashboard_customize_rounded),
      ('pointPicker', 'Pick click point', Icons.add_location_alt_rounded), ('areaPicker', 'Pick click area', Icons.crop_free_rounded),
      ('swipePicker', 'Record swipe path', Icons.swipe_rounded), ('buttonPicker', 'Button recognition', Icons.touch_app_rounded),
      ('imagePicker', 'Image recognition', Icons.image_search_rounded), ('textPicker', 'Text recognition', Icons.text_fields_rounded),
      ('colorPicker', 'Colour recognition', Icons.color_lens_rounded), ('clock', 'Clock', Icons.schedule_rounded),
      ('toggleLock', _state['moveLocked'] == true ? 'Unlock movement' : 'Lock movement',
        _state['moveLocked'] == true ? Icons.lock_open_rounded : Icons.lock_outline_rounded),
      ('openMila', 'Open Mila AI', Icons.auto_awesome_rounded), ('closeMenu', 'Close', Icons.close_rounded),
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

  void _setPointPickerPosition(Offset local, double dpr, Size screen) {
    final x = local.dx.clamp(0.0, screen.width).toDouble();
    final y = local.dy.clamp(0.0, screen.height).toDouble();
    setState(() {
      _pointPickerLocal = Offset(x, y);
      _pointPickerX = (x * dpr).round();
      _pointPickerY = (y * dpr).round();
    });
  }

  Widget _pointPicker(Color accent, Color panel, Color ink) {
    if (_state['purpose'] == 'multi_point') return _multiPointPicker(accent, panel, ink);
    final hasPoint = _pointPickerX != null && _pointPickerY != null;
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final screen = MediaQuery.sizeOf(context);
    final framePath = _state['framePath'] is String ? _state['framePath'] as String : null;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (framePath != null)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Image.file(
                File(framePath),
                key: ValueKey<String>(framePath),
                fit: BoxFit.fill,
                errorBuilder: (_, __, ___) => const SizedBox.expand(),
              ),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) =>
                _setPointPickerPosition(details.localPosition, dpr, screen),
            onPanStart: (details) =>
                _setPointPickerPosition(details.localPosition, dpr, screen),
            onPanUpdate: (details) =>
                _setPointPickerPosition(details.localPosition, dpr, screen),
            child: const ColoredBox(color: Colors.transparent),
          ),
        ),
        if (_pointPickerLocal != null && framePath != null)
          Builder(builder: (context) {
            final selected = _pointPickerLocal!;
            const lensSize = 112.0;
            const zoom = 2.7;
            final lensLeft = (selected.dx + 24 + lensSize <= screen.width
                    ? selected.dx + 24
                    : selected.dx - lensSize - 24)
                .clamp(8.0, math.max(8.0, screen.width - lensSize - 8))
                .toDouble();
            final lensTop = (selected.dy - lensSize - 18 >= 58
                    ? selected.dy - lensSize - 18
                    : selected.dy + 28)
                .clamp(58.0, math.max(58.0, screen.height - lensSize - 82))
                .toDouble();
            return Positioned(
              left: lensLeft,
              top: lensTop,
              child: IgnorePointer(
                child: Container(
                  width: lensSize,
                  height: lensSize,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: .42),
                        blurRadius: 18,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        left: lensSize / 2 - selected.dx * zoom,
                        top: lensSize / 2 - selected.dy * zoom,
                        child: Transform.scale(
                          alignment: Alignment.topLeft,
                          scale: zoom,
                          child: SizedBox(
                            width: screen.width,
                            height: screen.height,
                            child: Image.file(
                              File(framePath),
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.high,
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MagnifierCrosshairPainter(accent: accent),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        if (_pointPickerLocal != null)
          AnimatedPositioned(
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOutCubic,
            left: _pointPickerLocal!.dx - 26,
            top: _pointPickerLocal!.dy - 26,
            child: IgnorePointer(
              child: Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2.5),
                  color: accent.withValues(alpha: .26),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: .35), blurRadius: 12),
                  ],
                ),
                child: Center(
                  child: Container(
                    width: 10,
                    height: 10,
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
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: Material(
            color: panel.withValues(alpha: .96),
            elevation: 10,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 8, 9),
                child: Row(
                  children: [
                    Icon(Icons.ads_click_rounded, color: accent, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _state['purpose'] == 'color' ? 'Pick colour' : 'Pick click point',
                            style: TextStyle(color: ink, fontWeight: FontWeight.w800),
                          ),
                          Text(
                            _state['purpose'] == 'color'
                                ? 'Tap a colour in the screen preview'
                                : 'Tap the exact point in the screen preview',
                            style: TextStyle(color: ink.withValues(alpha: .65), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    M3EIconButton(
                      tooltip: 'Cancel',
                      onPressed: () => _action('pointCancel'),
                      icon: Icon(Icons.close_rounded, color: ink),
                      variant: M3EIconButtonVariant.standard,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 0,
          left: 0,
          right: 0,
          child: Material(
            color: panel.withValues(alpha: .98),
            elevation: 12,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        hasPoint ? 'Point selected' : 'Tap anywhere to select a point',
                        style: TextStyle(color: ink, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                    M3EButton.text(
                      onPressed: () => _action('pointCancel'),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    M3EButton.filled(
                      onPressed: hasPoint
                          ? () => _action('pointSelected', <String, dynamic>{
                                'x': _pointPickerLocal!.dx,
                                'y': _pointPickerLocal!.dy,
                                'screenWidth': (screen.width * dpr).round(),
                                'screenHeight': (screen.height * dpr).round(),
                              })
                          : null,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      child: const Text('Done'),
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

  Widget _multiPointPicker(Color accent, Color panel, Color ink) {
    final dpr=MediaQuery.of(context).devicePixelRatio, screen=MediaQuery.sizeOf(context);
    final framePath=_state['framePath'] is String?_state['framePath'] as String:null;
    return Stack(fit:StackFit.expand,children:[
      if(framePath!=null) Positioned.fill(child:AnimatedSwitcher(duration:const Duration(milliseconds:220),child:Image.file(File(framePath),key:ValueKey<String>(framePath),fit:BoxFit.fill,errorBuilder:(_,__,___)=>const SizedBox.expand()))),
      Positioned.fill(child:GestureDetector(behavior:HitTestBehavior.opaque,onTapDown:(d){if(_pointPickerPoints.length<10)setState(()=>_pointPickerPoints.add(d.localPosition));},child:const ColoredBox(color:Colors.transparent))),
      for(var i=0;i<_pointPickerPoints.length;i++)
        AnimatedPositioned(duration:const Duration(milliseconds:150),curve:Curves.easeOutCubic,left:_pointPickerPoints[i].dx-20,top:_pointPickerPoints[i].dy-20,
          child:GestureDetector(behavior:HitTestBehavior.opaque,onPanUpdate:(d)=>setState(()=>_pointPickerPoints[i]=Offset((_pointPickerPoints[i].dx+d.delta.dx).clamp(0.0,screen.width),(_pointPickerPoints[i].dy+d.delta.dy).clamp(0.0,screen.height))),
            child:Container(width:40,height:40,alignment:Alignment.center,decoration:BoxDecoration(color:accent,shape:BoxShape.circle,border:Border.all(color:Colors.white,width:2.5),boxShadow:[BoxShadow(color:Colors.black.withValues(alpha:.4),blurRadius:14)]),child:Text('${i+1}',style:const TextStyle(color:Colors.white,fontWeight:FontWeight.w900))))),
      Positioned(top:0,left:0,right:0,child:Material(color:panel.withValues(alpha:.96),elevation:10,child:SafeArea(bottom:false,child:Padding(padding:const EdgeInsets.fromLTRB(14,9,8,9),child:Row(children:[
        Icon(Icons.control_point_duplicate_rounded,color:accent,size:22),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[Text('Multi-touch points',style:TextStyle(color:ink,fontWeight:FontWeight.w800)),Text('Tap to add · drag a marker to adjust',style:TextStyle(color:ink.withValues(alpha:.68),fontSize:11))])),
        M3EIconButton(tooltip:'Cancel',onPressed:()=>_action('pointCancel'),icon:Icon(Icons.close_rounded,color:ink),variant:M3EIconButtonVariant.standard)
      ]))))),
      Positioned(bottom:0,left:0,right:0,child:Material(color:panel.withValues(alpha:.98),elevation:12,child:SafeArea(top:false,child:Padding(padding:const EdgeInsets.fromLTRB(10,9,10,9),child:Row(children:[
        Expanded(child:Text('${_pointPickerPoints.length} / 10 targets',style:TextStyle(color:ink,fontWeight:FontWeight.w700,fontSize:12))),
        M3EIconButton(tooltip:'Undo last point',variant:M3EIconButtonVariant.standard,onPressed:_pointPickerPoints.isEmpty?null:()=>setState(()=>_pointPickerPoints.removeLast()),icon:Icon(Icons.undo_rounded,color:ink)),
        M3EIconButton(tooltip:'Clear points',variant:M3EIconButtonVariant.standard,onPressed:_pointPickerPoints.isEmpty?null:()=>setState(()=>_pointPickerPoints.clear()),icon:Icon(Icons.delete_outline_rounded,color:ink)),
        M3EButton.text(onPressed:()=>_action('pointCancel'),child:const Text('Cancel')),const SizedBox(width:4),
        M3EButton.filled(onPressed:_pointPickerPoints.isEmpty?null:()=>_action('multiPointSelected',{'points':_pointPickerPoints.map((p)=>{'x':p.dx,'y':p.dy}).toList(growable:false),'screenWidth':(screen.width*dpr).round(),'screenHeight':(screen.height*dpr).round()}),icon:const Icon(Icons.check_rounded,size:18),child:const Text('Done'))
      ]))))),
    ]);
  }

  Widget _gesturePicker(Color accent, Color panel, Color ink) {
    final multiple = _state['purpose'] == 'multi_gesture';
    return _GesturePathSelectionSurface(
      title: (_state['title'] ?? (multiple ? 'Record multiple swipes' : 'Record swipe path')).toString(),
      accent: accent,
      panel: panel,
      ink: ink,
      multiple: multiple,
      backgroundPath: _state['framePath'] is String ? _state['framePath'] as String : null,
      onCancel: () => _action('areaCancel'),
      onUse: (paths) => _action(
        multiple ? 'multiGestureSelected' : 'gestureSelected',
        multiple
            ? <String, dynamic>{
                'paths': paths.map((path) => path.map((point) => <String, double>{
                  'x': point.dx,
                  'y': point.dy,
                }).toList(growable: false)).toList(growable: false),
              }
            : <String, dynamic>{
                'points': paths.first.map((point) => <String, double>{
                  'x': point.dx,
                  'y': point.dy,
                }).toList(growable: false),
              },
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
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Image.file(
                File(widget.backgroundPath!),
                key: ValueKey<String>(widget.backgroundPath!),
                fit: BoxFit.fill,
                errorBuilder: (_, __, ___) => const SizedBox.expand(),
              ),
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

class _GesturePathSelectionSurface extends StatefulWidget {
  const _GesturePathSelectionSurface({
    required this.title,
    required this.accent,
    required this.panel,
    required this.ink,
    required this.backgroundPath,
    required this.multiple,
    required this.onCancel,
    required this.onUse,
  });

  final String title;
  final Color accent;
  final Color panel;
  final Color ink;
  final String? backgroundPath;
  final bool multiple;
  final VoidCallback onCancel;
  final ValueChanged<List<List<Offset>>> onUse;

  @override
  State<_GesturePathSelectionSurface> createState() => _GesturePathSelectionSurfaceState();
}

class _GesturePathSelectionSurfaceState extends State<_GesturePathSelectionSurface> {
  final List<List<Offset>> _paths = <List<Offset>>[];
  List<Offset>? _activePath;
  bool _drawing = false;

  List<List<Offset>> get _validPaths =>
      _paths.where((path) => path.length >= 2).toList(growable: false);

  void _start(DragStartDetails details) {
    if (widget.multiple && _paths.length >= 8) return;
    setState(() {
      if (!widget.multiple) _paths.clear();
      final path = <Offset>[details.localPosition];
      _paths.add(path);
      _activePath = path;
      _drawing = true;
    });
  }

  void _update(DragUpdateDetails details) {
    final active = _activePath;
    if (!_drawing || active == null) return;
    final point = details.localPosition;
    if (active.isNotEmpty && (active.last - point).distance < 2.5) return;
    setState(() {
      if (active.length < 220) {
        active.add(point);
      } else {
        final reduced = <Offset>[];
        for (var i = 0; i < active.length; i += 2) {
          reduced.add(active[i]);
        }
        active
          ..clear()
          ..addAll(reduced)
          ..add(point);
      }
    });
  }

  void _end(DragEndDetails details) {
    setState(() {
      _drawing = false;
      _activePath = null;
    });
  }

  void _undo() => setState(() {
    if (_paths.isNotEmpty) _paths.removeLast();
    _drawing = false;
    _activePath = null;
  });

  void _clear() => setState(() {
    _paths.clear();
    _drawing = false;
    _activePath = null;
  });

  @override
  Widget build(BuildContext context) {
    final validPaths = _validPaths;
    final ready = widget.multiple ? validPaths.length >= 2 : validPaths.isNotEmpty;
    final pathCount = validPaths.length;
    final pathSnapshot = _paths.map((path) => List<Offset>.unmodifiable(path)).toList(growable: false);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.backgroundPath != null)
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Image.file(
                File(widget.backgroundPath!),
                key: ValueKey<String>(widget.backgroundPath!),
                fit: BoxFit.fill,
                errorBuilder: (_, __, ___) => const SizedBox.expand(),
              ),
            ),
          ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: _start,
            onPanUpdate: _update,
            onPanEnd: _end,
            child: CustomPaint(
              painter: _SwipePathsPainter(paths: pathSnapshot, accent: widget.accent),
              child: const SizedBox.expand(),
            ),
          ),
        ),
        Positioned(
          top: 18,
          left: 14,
          right: 14,
          child: IgnorePointer(
            child: Material(
              color: widget.panel.withValues(alpha: .94),
              borderRadius: BorderRadius.circular(18),
              elevation: 10,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
                child: Column(
                  children: [
                    Text(widget.title, style: TextStyle(color: widget.ink, fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 4),
                    Text(
                      widget.multiple
                          ? (pathCount == 0
                              ? 'Drag to draw the first finger path · up to 8 paths'
                              : pathCount.toString() + ' finger paths · drag again to add another')
                          : (ready
                              ? 'Swipe path preview · ' + validPaths.first.length.toString() + ' points'
                              : 'Drag across the screen to draw the swipe path'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: widget.ink.withValues(alpha: .72), fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.multiple && pathCount > 0)
          Positioned(
            right: 17,
            top: 104,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.panel.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: widget.accent.withValues(alpha: .7)),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                  child: Text(
                    pathCount.toString() + ' / 8',
                    style: TextStyle(color: widget.ink, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 18,
          child: Material(
            color: widget.panel,
            elevation: 14,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Undo last path',
                    onPressed: _paths.isNotEmpty ? _undo : null,
                    icon: const Icon(Icons.undo_rounded),
                    color: widget.ink,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _paths.isNotEmpty ? _clear : null,
                      child: const Text('Clear'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onCancel,
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: ready
                          ? () => widget.onUse(validPaths.map((path) => List<Offset>.unmodifiable(path)).toList(growable: false))
                          : null,
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: Text(widget.multiple ? 'Use ' + pathCount.toString() + ' paths' : 'Use path'),
                    ),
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

class _SwipePathsPainter extends CustomPainter {
  const _SwipePathsPainter({required this.paths, required this.accent});

  final List<List<Offset>> paths;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = <Color>[
      accent,
      Color.lerp(accent, Colors.cyan, .42)!,
      Color.lerp(accent, Colors.orange, .52)!,
      Color.lerp(accent, Colors.green, .56)!,
      Color.lerp(accent, Colors.pink, .48)!,
      Color.lerp(accent, Colors.amber, .52)!,
      Color.lerp(accent, Colors.blue, .48)!,
      Color.lerp(accent, Colors.deepPurple, .45)!,
    ];
    for (var i = 0; i < paths.length; i++) {
      if (paths[i].length < 2) continue;
      _SwipePathPainter(points: paths[i], accent: colors[i % colors.length]).paint(canvas, size);
    }
  }

  @override
  bool shouldRepaint(covariant _SwipePathsPainter oldDelegate) => true;
}
class _SwipePathPainter extends CustomPainter {
  const _SwipePathPainter({required this.points, required this.accent});

  final List<Offset> points;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black.withValues(alpha: .20)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 13
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    final endpointPaint = Paint()..color = Colors.white;
    canvas.drawCircle(points.first, 8, Paint()..color = accent);
    canvas.drawCircle(points.first, 4, endpointPaint);
    canvas.drawCircle(points.last, 11, Paint()..color = accent);
    canvas.drawCircle(points.last, 5, endpointPaint);
    if (points.length >= 2) {
      final a = points[points.length - 2];
      final b = points.last;
      final direction = b - a;
      if (direction.distance > 1) {
        final unit = direction / direction.distance;
        final normal = Offset(-unit.dy, unit.dx);
        final tip = b;
        final left = b - unit * 20 + normal * 9;
        final right = b - unit * 20 - normal * 9;
        final arrow = Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(left.dx, left.dy)
          ..lineTo(right.dx, right.dy)
          ..close();
        canvas.drawPath(arrow, Paint()..color = Colors.white);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SwipePathPainter oldDelegate) =>
      oldDelegate.points != points || oldDelegate.accent != accent;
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

class _MagnifierCrosshairPainter extends CustomPainter {
  const _MagnifierCrosshairPainter({required this.accent});

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final line = Paint()
      ..color = Colors.white
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(center.translate(-22, 0), center.translate(-7, 0), line);
    canvas.drawLine(center.translate(7, 0), center.translate(22, 0), line);
    canvas.drawLine(center.translate(0, -22), center.translate(0, -7), line);
    canvas.drawLine(center.translate(0, 7), center.translate(0, 22), line);
    canvas.drawCircle(center, 5.5, Paint()..color = accent);
    canvas.drawCircle(
      center,
      5.5,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
  }

  @override
  bool shouldRepaint(covariant _MagnifierCrosshairPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
