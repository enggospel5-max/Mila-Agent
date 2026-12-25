import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'bridge.dart';
import 'engine.dart';
import 'models.dart';
import 'store.dart';


const _editorAccent = Color(0xFF7257E8);

class TaskEditorPage extends StatefulWidget {
  const TaskEditorPage({super.key, required this.store, required this.task});
  final MilaStore store;
  final AutomationTask task;

  @override
  State<TaskEditorPage> createState() => _TaskEditorPageState();
}

class _TaskEditorPageState extends State<TaskEditorPage> {
  late AutomationTask _task;
  String? _expandedStepId;
  String? _pendingStepId;
  StreamSubscription<TargetRef>? _pickerSubscription;
  final Map<String, String> _stepStatus = {};
  bool _saving = false;
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _task = AutomationTask.fromJson(widget.task.toJson());
    _nameController = TextEditingController(text: _task.name);
    MilaBridge.initialize();
    _pickerSubscription = MilaBridge.pickerResults.listen((target) {
      final stepId = _pendingStepId;
      if (stepId == null || !mounted) {
        return;
      }
      final index = _task.steps.indexWhere((step) => step.id == stepId);
      if (index < 0) {
        return;
      }
      setState(() {
        final current = _task.steps[index];
        final updatedSettings = Map<String, dynamic>.from(current.settings);
        if (current.kind == StepKind.findText || current.kind == StepKind.waitForText) {
          final pickedText = (target.text?.trim().isNotEmpty == true)
              ? target.text!.trim()
              : target.label;
          updatedSettings['text'] = pickedText;
        }
        _task.steps[index] = current.copyWith(
          target: target,
          settings: updatedSettings,
        );
        _pendingStepId = null;
      });
    });
  }

  @override
  void dispose() {
    _pickerSubscription?.cancel();
    _nameController.dispose();
    super.dispose();
  }

  void _updateStep(int index, AutomationStep step) {
    setState(() => _task.steps[index] = step);
  }

  Future<void> _addStep() async {
    final selected = await showModalBottomSheet<StepKind>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _StepLibrary(),
    );
    if (selected == null || !mounted) {
      return;
    }
    final settings = <String, dynamic>{};
    if (selected == StepKind.delay) {
      settings['durationMs'] = widget.store.defaultDelayMs;
    }
    if (selected == StepKind.swipe || selected == StepKind.drag) {
      settings['direction'] = 'up';
      settings['durationMs'] = 300;
    }
    final step = AutomationStep(kind: selected, settings: settings);
    setState(() {
      _task.steps.add(step);
      _expandedStepId = step.id;
    });
  }

  Future<void> _pickTarget(AutomationStep step) async {
    final enabled = await MilaBridge.isAccessibilityEnabled();
    if (!enabled) {
      if (!mounted) return;
      final openSettings = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Accessibility required'),
          content: const Text('Enable Mila Agent in Android Accessibility settings before picking a target.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Enable')),
          ],
        ),
      );
      if (openSettings == true) {
        await MilaBridge.openAccessibilitySettings();
      }
      return;
    }

    List<Map<String, dynamic>> apps;
    try {
      apps = await MilaBridge.getLaunchableApps();
    } catch (_) {
      if (mounted) {
        _showMessage('Could not load installed apps');
      }
      return;
    }
    if (!mounted) return;
    final selected = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _AppPicker(apps: apps),
    );
    if (selected == null || !mounted) return;
    _pendingStepId = step.id;
    try {
      await MilaBridge.launchApp(selected['packageName'] as String);
      await Future<void>.delayed(const Duration(milliseconds: 850));
      await MilaBridge.startPicker();
    } catch (error) {
      _pendingStepId = null;
      if (mounted) {
        _showMessage('Could not open the picker. Check Accessibility is enabled.');
      }
    }
  }

  Future<void> _chooseApp(AutomationStep step) async {
    try {
      final apps = await MilaBridge.getLaunchableApps();
      if (!mounted) return;
      final selected = await showModalBottomSheet<Map<String, dynamic>>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _AppPicker(apps: apps),
      );
      if (selected == null || !mounted) return;
      final index = _task.steps.indexWhere((item) => item.id == step.id);
      if (index < 0) return;
      setState(() {
        final settings = Map<String, dynamic>.from(_task.steps[index].settings);
        settings['packageName'] = selected['packageName'];
        settings['appLabel'] = selected['label'];
        _task.steps[index] = _task.steps[index].copyWith(settings: settings);
      });
    } catch (_) {
      if (mounted) {
        _showMessage('Could not load installed apps');
      }
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await widget.store.saveTask(_task);
      if (mounted) {
        _showMessage('Saved');
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _testStep(AutomationStep step) async {
    if (!step.enabled) {
      _showMessage('This step is switched off');
      return;
    }
    final testTask = AutomationTask(name: '${_task.name} test', steps: [step]);
    final engine = AutomationEngine();
    final run = await engine.run(testTask, onProgress: (current, index, status) {
      if (mounted) {
        setState(() => _stepStatus[current.id] = status);
      }
    });
    await widget.store.addRun(run);
    if (!mounted) return;
    _showMessage(run.status == 'completed' ? 'Step completed' : (run.message ?? 'Step failed'));
  }

  Future<void> _runTask() async {
    await _save();
    try {
      await MilaBridge.startFloatingController(_task.id);
    } catch (_) {
      if (mounted) {
        _showMessage('Enable Accessibility before starting the controller');
      }
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _preview() async {
    final valid = _task.steps.where((step) => step.enabled).toList();
    final missing = valid.where((step) => step.kind.needsTarget && step.target == null).length;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Task preview', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Text('${valid.length} enabled steps'),
            Text('$missing target(s) still need to be picked'),
            const SizedBox(height: 10),
            ...valid.take(8).map((step) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Text('${_task.steps.indexOf(step) + 1}'),
              title: Text(step.kind.label),
              trailing: Icon(step.kind.needsTarget && step.target == null ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded),
            )),
            if (valid.length > 8) Text('+ ${valid.length - 8} more steps'),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_task.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(tooltip: 'Preview', onPressed: _preview, icon: const Icon(Icons.visibility_outlined)),
          IconButton(tooltip: 'Save', onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined)),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _addStep,
        child: const Icon(Icons.add_rounded),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _preview,
                icon: const Icon(Icons.visibility_outlined),
                label: const Text('Preview'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                icon: const Icon(Icons.save_rounded),
                label: const Text('Save'),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Run',
              onPressed: _runTask,
              icon: const Icon(Icons.play_arrow_rounded),
            ),
          ]),
        ),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Task name',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) => _task.name = value.trim().isEmpty ? 'Untitled task' : value,
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              tooltip: _task.favorite ? 'Unfavourite' : 'Favourite',
              onPressed: () => setState(() => _task.favorite = !_task.favorite),
              icon: Icon(_task.favorite ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: _task.favorite ? Colors.amber : null),
            ),
          ]),
        ),
        Expanded(
          child: _task.steps.isEmpty
              ? Center(
                  child: _EmptySteps(onAdd: _addStep),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 86),
                  itemCount: _task.steps.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final item = _task.steps.removeAt(oldIndex);
                      _task.steps.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, index) {
                    final step = _task.steps[index];
                    final expanded = _expandedStepId == step.id;
                    return Card(
                      key: ValueKey(step.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      clipBehavior: Clip.antiAlias,
                      child: Column(children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                          child: Row(children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: const Padding(
                                padding: EdgeInsets.all(8),
                                child: Icon(Icons.drag_indicator_rounded, color: Colors.grey),
                              ),
                            ),
                            Container(
                              width: 27,
                              height: 27,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text('${index + 1}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(width: 9),
                            Icon(_stepIcon(step.kind), size: 19),
                            const SizedBox(width: 8),
                            Expanded(
                              child: InkWell(
                                onTap: () => setState(() => _expandedStepId = expanded ? null : step.id),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(step.kind.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    if (step.target != null)
                                      Text(step.target!.label, maxLines: 1, overflow: TextOverflow.ellipsis,
                                          style: Theme.of(context).textTheme.labelSmall),
                                  ]),
                                ),
                              ),
                            ),
                            Switch.adaptive(
                              value: step.enabled,
                              onChanged: (value) => _updateStep(index, step.copyWith(enabled: value)),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => setState(() => _expandedStepId = expanded ? null : step.id),
                              icon: Icon(expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded),
                            ),
                          ]),
                        ),
                        if (expanded)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: _StepSettings(
                              step: step,
                              task: _task,
                              status: _stepStatus[step.id],
                              onChanged: (value) => _updateStep(index, value),
                              onPick: () => _pickTarget(step),
                              onChooseApp: () => _chooseApp(step),
                              onTest: () => _testStep(step),
                              onDelete: () => setState(() {
                                _task.steps.removeAt(index);
                                _expandedStepId = null;
                              }),
                            ),
                          ),
                      ]),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}

class _StepSettings extends StatelessWidget {
  const _StepSettings({
    required this.step,
    required this.task,
    required this.onChanged,
    required this.onPick,
    required this.onChooseApp,
    required this.onTest,
    required this.onDelete,
    this.status,
  });

  final AutomationStep step;
  final AutomationTask task;
  final ValueChanged<AutomationStep> onChanged;
  final VoidCallback onPick;
  final VoidCallback onChooseApp;
  final VoidCallback onTest;
  final VoidCallback onDelete;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final settings = Map<String, dynamic>.from(step.settings);
    final needsTarget = step.kind.needsTarget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (needsTarget) ...[
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.my_location_rounded),
                label: Text(step.target == null ? 'Pick' : 'Change target'),
              ),
            ),
            if (step.target != null) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Clear',
                onPressed: () => onChanged(step.copyWith(clearTarget: true)),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ]),
          if (step.target != null)
            Padding(
              padding: const EdgeInsets.only(top: 5, bottom: 8),
              child: Row(children: [
                const Icon(Icons.check_circle_rounded, color: Colors.green, size: 17),
                const SizedBox(width: 6),
                Expanded(child: Text(step.target!.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ]),
            ),
        ],
        if (step.kind == StepKind.launchApp) ...[
          OutlinedButton.icon(
            onPressed: onChooseApp,
            icon: const Icon(Icons.apps_rounded),
            label: Text(settings['appLabel'] as String? ?? 'Choose app'),
          ),
        ],
        if (step.kind == StepKind.delay) ...[
          Text('Wait · ${(settings['durationMs'] as num?)?.toInt() ?? 500} ms'),
          Slider(
            min: 100,
            max: 10000,
            divisions: 99,
            value: ((settings['durationMs'] as num?)?.toDouble() ?? 500).clamp(100, 10000).toDouble(),
            onChanged: (value) => onChanged(step.copyWith(settings: {...settings, 'durationMs': value.round()})),
          ),
        ],
        if (step.kind == StepKind.swipe || step.kind == StepKind.drag) ...[
          DropdownButtonFormField<String>(
            initialValue: settings['direction'] as String? ?? 'up',
            decoration: const InputDecoration(labelText: 'Direction'),
            items: const [
              DropdownMenuItem(value: 'up', child: Text('Up')),
              DropdownMenuItem(value: 'down', child: Text('Down')),
              DropdownMenuItem(value: 'left', child: Text('Left')),
              DropdownMenuItem(value: 'right', child: Text('Right')),
            ],
            onChanged: (value) => onChanged(step.copyWith(settings: {...settings, 'direction': value ?? 'up'})),
          ),
        ],
        if (step.kind == StepKind.findText || step.kind == StepKind.waitForText ||
            step.kind == StepKind.typeText || step.kind == StepKind.paste) ...[
          TextFormField(
            key: ValueKey('text-${step.id}'),
            initialValue: settings['text'] as String? ?? '',
            minLines: 1,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: step.kind == StepKind.findText || step.kind == StepKind.waitForText ? 'Text to find' : 'Text',
              border: const OutlineInputBorder(),
            ),
            onChanged: (value) => onChanged(step.copyWith(settings: {...settings, 'text': value})),
          ),
        ],
        const SizedBox(height: 10),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: const Text('If success / If failed', style: TextStyle(fontWeight: FontWeight.w700)),
          children: [
            _OutcomeDropdown(
              label: 'If success',
              value: step.onSuccessId,
              currentStepId: step.id,
              task: task,
              onChanged: (value) => onChanged(step.copyWith(
                onSuccessId: value,
                clearOnSuccess: value == null,
              )),
            ),
            _OutcomeDropdown(
              label: 'If failed',
              value: step.onFailureId,
              currentStepId: step.id,
              task: task,
              onChanged: (value) => onChanged(step.copyWith(
                onFailureId: value,
                clearOnFailure: value == null,
              )),
            ),
            Row(children: [
              Expanded(child: Text('Retry · ${step.retryCount}')),
              DropdownButton<int>(
                value: step.retryCount,
                items: [0, 1, 2, 3, 5].map((value) =>
                    DropdownMenuItem(value: value, child: Text('$value'))).toList(),
                onChanged: (value) => onChanged(step.copyWith(retryCount: value ?? 0)),
              ),
            ]),
            Row(children: [
              Expanded(child: Text('Retry after · ${step.retryDelayMs} ms')),
              DropdownButton<int>(
                value: [300, 700, 1000, 2000, 5000].contains(step.retryDelayMs) ? step.retryDelayMs : 700,
                items: const [
                  DropdownMenuItem(value: 300, child: Text('300 ms')),
                  DropdownMenuItem(value: 700, child: Text('700 ms')),
                  DropdownMenuItem(value: 1000, child: Text('1 s')),
                  DropdownMenuItem(value: 2000, child: Text('2 s')),
                  DropdownMenuItem(value: 5000, child: Text('5 s')),
                ],
                onChanged: (value) => onChanged(step.copyWith(retryDelayMs: value ?? 700)),
              ),
            ]),
          ],
        ),
        if (status != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              Icon(status == 'success' ? Icons.check_circle : Icons.info_outline,
                  color: status == 'success' ? Colors.green : null, size: 17),
              const SizedBox(width: 6),
              Text(status!),
            ]),
          ),
        const SizedBox(height: 10),
        Row(children: [
          IconButton(
            tooltip: 'Delete step',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline_rounded),
          ),
          const Spacer(),
          OutlinedButton.icon(onPressed: onTest, icon: const Icon(Icons.play_arrow_rounded), label: const Text('Test')),
        ]),
      ],
    );
  }
}

class _OutcomeDropdown extends StatelessWidget {
  const _OutcomeDropdown({
    required this.label,
    required this.value,
    required this.currentStepId,
    required this.task,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final String currentStepId;
  final AutomationTask task;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String?>(
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<String?>(value: null, child: Text('Continue')),
          ...task.steps.where((step) => step.id != currentStepId).map((step) =>
              DropdownMenuItem<String?>(value: step.id, child: Text('Step ${task.steps.indexOf(step) + 1} · ${step.kind.label}'))),
        ],
        onChanged: onChanged,
      );
}

class _StepLibrary extends StatefulWidget {
  const _StepLibrary();

  @override
  State<_StepLibrary> createState() => _StepLibraryState();
}

class _StepLibraryState extends State<_StepLibrary> {
  final _search = TextEditingController();
  String _category = 'All';

  static const _categories = {
    'All': StepKind.values,
    'Touch': [StepKind.tap, StepKind.doubleTap, StepKind.longPress, StepKind.swipe, StepKind.drag, StepKind.scroll],
    'Find': [StepKind.findText, StepKind.waitForText, StepKind.findImage, StepKind.findColour, StepKind.barcode],
    'Text': [StepKind.typeText, StepKind.paste],
    'Flow': [StepKind.delay, StepKind.repeat, StepKind.condition, StepKind.back, StepKind.home, StepKind.launchApp],
    'Device': [StepKind.networkCheck, StepKind.soundCheck, StepKind.speechCheck],
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.toLowerCase().trim();
    final items = (_categories[_category] ?? StepKind.values).where((kind) =>
        query.isEmpty || kind.label.toLowerCase().contains(query)).toList();
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .82,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Search actions'),
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              children: _categories.keys.map((category) => Padding(
                padding: const EdgeInsets.only(right: 7),
                child: ChoiceChip(
                  label: Text(category),
                  selected: _category == category,
                  onSelected: (_) => setState(() => _category = category),
                ),
              )).toList(),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 9,
                crossAxisSpacing: 9,
                childAspectRatio: 1.1,
              ),
              itemCount: items.length,
              itemBuilder: (context, index) {
                final kind = items[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(15),
                  onTap: () => Navigator.pop(context, kind),
                  child: Ink(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(_stepIcon(kind), color: Theme.of(context).colorScheme.primary, size: 25),
                      const SizedBox(height: 7),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(kind.label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ),
                    ]),
                  ),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

class _AppPicker extends StatelessWidget {
  const _AppPicker({required this.apps});
  final List<Map<String, dynamic>> apps;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .75,
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Choose target app', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: apps.length,
                itemBuilder: (context, index) {
                  final app = apps[index];
                  return ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.apps_rounded)),
                    title: Text(app['label'] as String? ?? 'App'),
                    subtitle: Text(app['packageName'] as String? ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(context, app),
                  );
                },
              ),
            ),
          ]),
        ),
      );
}

class _EmptySteps extends StatelessWidget {
  const _EmptySteps({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.add_task_rounded, size: 42, color: _editorAccent),
          const SizedBox(height: 12),
          const Text('No steps yet', style: TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          FilledButton.icon(onPressed: onAdd, icon: const Icon(Icons.add_rounded), label: const Text('Add')),
        ],
      );
}

IconData _stepIcon(StepKind kind) => switch (kind) {
  StepKind.tap => Icons.touch_app_rounded,
  StepKind.doubleTap => Icons.ads_click_rounded,
  StepKind.longPress => Icons.pan_tool_alt_rounded,
  StepKind.swipe => Icons.swipe_rounded,
  StepKind.drag => Icons.open_with_rounded,
  StepKind.scroll => Icons.swap_vert_rounded,
  StepKind.delay => Icons.timer_outlined,
  StepKind.findText || StepKind.waitForText => Icons.text_fields_rounded,
  StepKind.findImage => Icons.image_search_rounded,
  StepKind.findColour => Icons.color_lens_outlined,
  StepKind.typeText || StepKind.paste => Icons.keyboard_alt_outlined,
  StepKind.launchApp => Icons.apps_rounded,
  StepKind.back => Icons.arrow_back_rounded,
  StepKind.home => Icons.home_rounded,
  StepKind.repeat => Icons.repeat_rounded,
  StepKind.condition => Icons.call_split_rounded,
  StepKind.networkCheck => Icons.wifi_rounded,
  StepKind.soundCheck || StepKind.speechCheck => Icons.graphic_eq_rounded,
  StepKind.barcode => Icons.qr_code_scanner_rounded,
};
