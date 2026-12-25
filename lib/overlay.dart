import 'package:material_ui/material_ui.dart';

import 'bridge.dart';
import 'engine.dart';
import 'models.dart';
import 'store.dart';

const _overlayAccent = Color(0xFF7257E8);

class FloatingControllerApp extends StatelessWidget {
  const FloatingControllerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: _overlayAccent),
        home: const _FloatingPanel(),
      );
}

class _FloatingPanel extends StatefulWidget {
  const _FloatingPanel();

  @override
  State<_FloatingPanel> createState() => _FloatingPanelState();
}

class _FloatingPanelState extends State<_FloatingPanel> {
  final MilaStore _store = MilaStore();
  final AutomationEngine _engine = AutomationEngine();
  AutomationTask? _task;
  String _status = 'Ready';
  String? _currentStep;
  bool _expanded = true;
  bool _busy = false;
  bool _paused = false;
  bool _stopRequested = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await _store.initialize();
    final data = await MilaBridge.overlayContext();
    final id = data?['taskId'] as String?;
    final matches = _store.tasks.where((task) => task.id == id);
    if (!mounted) return;
    setState(() {
      _task = matches.isEmpty ? null : matches.first;
    });
  }

  Future<void> _start() async {
    final task = _task;
    if (task == null || _busy) return;
    _stopRequested = false;
    setState(() {
      _busy = true;
      _paused = false;
      _status = 'Opening app';
    });

    final targetPackage = task.steps
        .map((step) => step.target?.packageName ?? '')
        .firstWhere((value) => value.isNotEmpty, orElse: () => '');
    if (targetPackage.isNotEmpty) {
      try {
        await MilaBridge.launchApp(targetPackage);
        await Future<void>.delayed(const Duration(milliseconds: 450));
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _busy = false;
          _status = 'Could not open target app';
        });
        return;
      }
    }
    if (_stopRequested || !mounted) {
      if (mounted) {
        setState(() {
          _busy = false;
          _status = 'Stopped';
        });
      }
      return;
    }

    setState(() => _status = 'Running');
    final record = await _engine.run(task, onProgress: (step, index, status) {
      if (mounted) {
        setState(() {
          _currentStep = '${index + 1}. ${step.kind.label}';
          _status = status == 'running' ? 'Running' : status;
        });
      }
    });
    await _store.addRun(record);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _paused = false;
      _status = record.status;
      _currentStep = record.message ?? _currentStep;
    });
  }

  void _pause() {
    _engine.pause();
    setState(() {
      _paused = true;
      _status = 'Paused';
    });
  }

  void _resume() {
    _engine.resume();
    setState(() {
      _paused = false;
      _status = 'Running';
    });
  }

  void _stop() {
    _stopRequested = true;
    _engine.stop();
    setState(() => _status = 'Stopping');
  }

  @override
  Widget build(BuildContext context) => Material(
        color: Colors.transparent,
        child: Align(
          alignment: Alignment.topLeft,
          child: GestureDetector(
            onPanUpdate: (details) => MilaBridge.moveOverlay(
              details.delta.dx,
              details.delta.dy,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: _expanded ? 268 : 62,
              padding: EdgeInsets.all(_expanded ? 13 : 8),
              decoration: BoxDecoration(
                color: const Color(0xFF201C2B),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFF6F5BD3), width: 1.2),
                boxShadow: const [
                  BoxShadow(color: Colors.black45, blurRadius: 18, offset: Offset(0, 7)),
                ],
              ),
              child: _expanded ? _expandedPanel() : _collapsedPanel(),
            ),
          ),
        ),
      );

  Widget _collapsedPanel() => InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () {
          setState(() => _expanded = true);
          MilaBridge.setOverlayCollapsed(false);
        },
        child: const SizedBox(
          width: 44,
          height: 44,
          child: Icon(Icons.bolt_rounded, color: Colors.white, size: 28),
        ),
      );

  Widget _expandedPanel() => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Icon(Icons.bolt_rounded, color: Color(0xFFB7A8FF)),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                _task?.name ?? 'Mila Agent',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () {
                setState(() => _expanded = false);
                MilaBridge.setOverlayCollapsed(true);
              },
              icon: const Icon(Icons.remove_rounded, color: Colors.white70),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: MilaBridge.closeOverlay,
              icon: const Icon(Icons.close_rounded, color: Colors.white70),
            ),
          ]),
          Text(_status, style: const TextStyle(color: Color(0xFFBDB5D2), fontSize: 12)),
          if (_currentStep != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(_currentStep!, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12)),
            ),
          const SizedBox(height: 10),
          Row(children: [
            _ControllerButton(
              icon: Icons.play_arrow_rounded,
              label: 'Start',
              enabled: !_busy && _task != null,
              onTap: _start,
            ),
            _ControllerButton(
              icon: Icons.pause_rounded,
              label: 'Pause',
              enabled: _busy && !_paused,
              onTap: _pause,
            ),
            _ControllerButton(
              icon: Icons.play_circle_outline_rounded,
              label: 'Resume',
              enabled: _busy && _paused,
              onTap: _resume,
            ),
            _ControllerButton(
              icon: Icons.stop_rounded,
              label: 'Stop',
              enabled: _busy,
              onTap: _stop,
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            TextButton.icon(
              onPressed: MilaBridge.startPicker,
              icon: const Icon(Icons.my_location_rounded, size: 16, color: Colors.white),
              label: const Text('Pick', style: TextStyle(color: Colors.white)),
            ),
            const Spacer(),
            Text(
              _task == null ? 'No task' : '${_task!.steps.length} steps',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ]),
        ],
      );
}

class _ControllerButton extends StatelessWidget {
  const _ControllerButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Opacity(
          opacity: enabled ? 1 : .35,
          child: InkWell(
            onTap: enabled ? onTap : null,
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 1),
              child: Column(children: [
                Icon(icon, color: Colors.white, size: 20),
                const SizedBox(height: 3),
                Text(label, style: const TextStyle(color: Colors.white, fontSize: 9)),
              ]),
            ),
          ),
        ),
      );
}

class AccessibilityPickerApp extends StatelessWidget {
  const AccessibilityPickerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(useMaterial3: true, colorSchemeSeed: _overlayAccent),
        home: const _PickerOverlay(),
      );
}

class _PickerOverlay extends StatefulWidget {
  const _PickerOverlay();

  @override
  State<_PickerOverlay> createState() => _PickerOverlayState();
}

class _PickerOverlayState extends State<_PickerOverlay> {
  TargetRef? _selected;
  Offset? _dragStart;
  Offset? _dragEnd;
  Offset? _adjustStart;
  Rect? _originalRect;
  String? _adjustCorner;
  bool _replacementReady = false;
  bool _busy = false;
  Size _screenSize = Size.zero;

  @override
  Widget build(BuildContext context) {
    _screenSize = MediaQuery.sizeOf(context);
    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTapUp: (details) => _pickNode(details.globalPosition),
            onPanStart: _beginPan,
            onPanUpdate: _updatePan,
            onPanEnd: (_) => _endPan(),
            child: CustomPaint(
              painter: _SelectionPainter(
                rect: _selected == null && _dragStart != null && _dragEnd != null
                    ? Rect.fromPoints(_dragStart!, _dragEnd!)
                    : null,
                target: _selected?.bounds,
                screenSize: _screenSize,
              ),
              child: const SizedBox.expand(),
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            top: MediaQuery.paddingOf(context).top + 10,
            child: _PickerPanel(
              title: _selected?.label ?? 'Pick a target',
              subtitle: _selected == null
                  ? 'Tap an item or drag around an area'
                  : 'Selected · Drag to adjust',
              children: [
                if (_selected != null)
                  TextButton(
                    onPressed: () => setState(() => _replacementReady = true),
                    child: const Text('Replace'),
                  ),
                IconButton(
                  onPressed: _clear,
                  tooltip: 'Clear',
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
                IconButton(
                  onPressed: MilaBridge.cancelPicker,
                  tooltip: 'Cancel',
                  icon: const Icon(Icons.close_rounded),
                ),
                FilledButton(
                  onPressed: _selected == null || _busy ? null : _done,
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: MediaQuery.paddingOf(context).bottom + 12,
            child: const _PickerHint(),
          ),
        ],
      ),
    );
  }

  Rect? get _selectedRect {
    final target = _selected;
    if (target == null) return null;
    return Rect.fromLTRB(
      target.bounds.left * _screenSize.width,
      target.bounds.top * _screenSize.height,
      target.bounds.right * _screenSize.width,
      target.bounds.bottom * _screenSize.height,
    );
  }

  void _beginPan(DragStartDetails details) {
    final selectedRect = _selected?.isVisual == true ? _selectedRect : null;
    if (selectedRect != null) {
      final point = details.globalPosition;
      final handles = <String, Offset>{
        'topLeft': selectedRect.topLeft,
        'topRight': selectedRect.topRight,
        'bottomLeft': selectedRect.bottomLeft,
        'bottomRight': selectedRect.bottomRight,
      };
      String? closest;
      var minDistance = 26.0;
      for (final entry in handles.entries) {
        final distance = (entry.value - point).distance;
        if (distance < minDistance) {
          minDistance = distance;
          closest = entry.key;
        }
      }
      if (closest != null) {
        _adjustCorner = closest;
        _adjustStart = point;
        _originalRect = selectedRect;
        return;
      }
      if (selectedRect.inflate(12).contains(point)) {
        _adjustCorner = 'move';
        _adjustStart = point;
        _originalRect = selectedRect;
        return;
      }
    }

    setState(() {
      _selected = null;
      _replacementReady = false;
      _adjustCorner = null;
      _adjustStart = null;
      _originalRect = null;
      _dragStart = details.globalPosition;
      _dragEnd = details.globalPosition;
    });
  }

  void _updatePan(DragUpdateDetails details) {
    final mode = _adjustCorner;
    final origin = _adjustStart;
    final original = _originalRect;
    if (mode != null && origin != null && original != null) {
      final dx = details.globalPosition.dx - origin.dx;
      final dy = details.globalPosition.dy - origin.dy;
      Rect next;
      if (mode == 'move') {
        final left = (original.left + dx)
            .clamp(0.0, (_screenSize.width - original.width).clamp(0.0, _screenSize.width))
            .toDouble();
        final top = (original.top + dy)
            .clamp(0.0, (_screenSize.height - original.height).clamp(0.0, _screenSize.height))
            .toDouble();
        next = Rect.fromLTWH(left, top, original.width, original.height);
      } else {
        final movesLeft = mode == 'topLeft' || mode == 'bottomLeft';
        final movesTop = mode == 'topLeft' || mode == 'topRight';
        final left = movesLeft
            ? (original.left + dx).clamp(0.0, original.right - 18).toDouble()
            : original.left;
        final right = !movesLeft
            ? (original.right + dx).clamp(original.left + 18, _screenSize.width).toDouble()
            : original.right;
        final top = movesTop
            ? (original.top + dy).clamp(0.0, original.bottom - 18).toDouble()
            : original.top;
        final bottom = !movesTop
            ? (original.bottom + dy).clamp(original.top + 18, _screenSize.height).toDouble()
            : original.bottom;
        next = Rect.fromLTRB(left, top, right, bottom);
      }
      setState(() => _selected = _areaTarget(next));
      return;
    }
    if (_dragStart != null) {
      setState(() => _dragEnd = details.globalPosition);
    }
  }

  void _endPan() {
    if (_adjustCorner != null) {
      setState(() {
        _adjustCorner = null;
        _adjustStart = null;
        _originalRect = null;
      });
    } else {
      _finishAreaSelection();
    }
  }

  Future<void> _pickNode(Offset position) async {
    if (_busy) return;
    if (_selected != null && !_replacementReady) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tap Replace before choosing another item')),
      );
      return;
    }
    final node = await MilaBridge.pickNodeAt(position.dx, position.dy);
    if (!mounted || node == null) return;
    final normalized = Map<String, dynamic>.from(node);
    normalized['bounds'] = _normalizedBounds(node['bounds']);
    setState(() {
      _selected = TargetRef.fromJson(normalized);
      _replacementReady = false;
      _dragStart = null;
      _dragEnd = null;
    });
  }

  Map<String, dynamic> _normalizedBounds(dynamic raw) {
    if (raw is Map) {
      final bounds = Map<String, dynamic>.from(raw);
      final width = _screenSize.width == 0 ? 1 : _screenSize.width;
      final height = _screenSize.height == 0 ? 1 : _screenSize.height;
      return {
        'left': ((bounds['left'] as num?)?.toDouble() ?? 0) / width,
        'top': ((bounds['top'] as num?)?.toDouble() ?? 0) / height,
        'right': ((bounds['right'] as num?)?.toDouble() ?? 0) / width,
        'bottom': ((bounds['bottom'] as num?)?.toDouble() ?? 0) / height,
      };
    }
    return {'left': 0, 'top': 0, 'right': 0, 'bottom': 0};
  }

  TargetRef _areaTarget(Rect rect) => TargetRef(
        label: 'Selected area',
        packageName: '',
        bounds: TargetRect(
          left: (rect.left / _screenSize.width).clamp(0.0, 1.0).toDouble(),
          top: (rect.top / _screenSize.height).clamp(0.0, 1.0).toDouble(),
          right: (rect.right / _screenSize.width).clamp(0.0, 1.0).toDouble(),
          bottom: (rect.bottom / _screenSize.height).clamp(0.0, 1.0).toDouble(),
        ),
        isVisual: true,
      );

  void _finishAreaSelection() {
    if (_dragStart == null || _dragEnd == null) return;
    final rect = Rect.fromPoints(_dragStart!, _dragEnd!);
    setState(() {
      if (rect.width >= 12 && rect.height >= 12) {
        _selected = _areaTarget(rect);
      }
      _dragStart = null;
      _dragEnd = null;
    });
  }

  void _clear() => setState(() {
        _selected = null;
        _replacementReady = false;
        _dragStart = null;
        _dragEnd = null;
        _adjustCorner = null;
        _adjustStart = null;
        _originalRect = null;
      });

  Future<void> _done() async {
    final target = _selected;
    if (target == null) return;
    setState(() => _busy = true);
    await MilaBridge.completePicker(target.toJson());
  }
}

class _PickerPanel extends StatelessWidget {
  const _PickerPanel({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0xFFFDFBFF),
        elevation: 10,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
          child: Row(children: [
            const Icon(Icons.my_location_rounded, color: _overlayAccent),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF231E31))),
                Text(subtitle, style: const TextStyle(color: Color(0xFF706A7C), fontSize: 11)),
              ]),
            ),
            ...children,
          ]),
        ),
      );
}

class _PickerHint extends StatelessWidget {
  const _PickerHint();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            decoration: BoxDecoration(
              color: const Color(0xEE201C2B),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'Tap an element · Drag to select an area',
              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
            ),
          ),
        ),
      );
}

class _SelectionPainter extends CustomPainter {
  const _SelectionPainter({
    required this.rect,
    required this.target,
    required this.screenSize,
  });

  final Rect? rect;
  final TargetRect? target;
  final Size screenSize;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = rect ??
        (target == null
            ? null
            : Rect.fromLTRB(
                target!.left * screenSize.width,
                target!.top * screenSize.height,
                target!.right * screenSize.width,
                target!.bottom * screenSize.height,
              ));
    if (bounds == null) return;
    final fill = Paint()..color = const Color(0x447A5CFF);
    final stroke = Paint()
      ..color = const Color(0xFF9D86FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5;
    canvas.drawRRect(RRect.fromRectAndRadius(bounds, const Radius.circular(7)), fill);
    canvas.drawRRect(RRect.fromRectAndRadius(bounds, const Radius.circular(7)), stroke);
    const handle = 7.0;
    final handlePaint = Paint()..color = Colors.white;
    for (final point in [
      bounds.topLeft,
      bounds.topRight,
      bounds.bottomLeft,
      bounds.bottomRight,
    ]) {
      canvas.drawCircle(point, handle, handlePaint);
      canvas.drawCircle(point, handle, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant _SelectionPainter oldDelegate) =>
      oldDelegate.rect != rect || oldDelegate.target != target || oldDelegate.screenSize != screenSize;
}
