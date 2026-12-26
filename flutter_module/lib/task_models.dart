import 'dart:convert';

Map<String, dynamic> _jsonMap(Map<dynamic, dynamic> source) {
  return Map<String, dynamic>.from(
    jsonDecode(jsonEncode(source)) as Map,
  );
}

List<Map<String, dynamic>> _jsonMapList(dynamic value) {
  if (value is! List) return <Map<String, dynamic>>[];
  return value
      .whereType<Map>()
      .map((item) => Map<String, dynamic>.from(
            jsonDecode(jsonEncode(item)) as Map,
          ))
      .toList(growable: false);
}

/// Typed branch inside an ordered action. The original payload is retained so
/// imported action fields that Mila does not yet understand are not discarded.
class MilaActionBranch {
  const MilaActionBranch({
    required this.condition,
    required this.actions,
    this.label = '',
    this.fields = const <String, dynamic>{},
  });

  final String condition;
  final String label;
  final List<MilaStep> actions;
  final Map<String, dynamic> fields;

  factory MilaActionBranch.fromJson(Map<dynamic, dynamic> json) {
    final data = _jsonMap(json);
    final actions = _jsonMapList(data.remove('actions'));
    final condition = (data.remove('condition') ?? '').toString();
    final label = (data.remove('label') ?? '').toString();
    return MilaActionBranch(
      condition: condition,
      label: label,
      actions: actions.map(MilaStep.fromJson).toList(growable: false),
      fields: data,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      ..._jsonMap(fields),
      'condition': condition,
      if (label.isNotEmpty) 'label': label,
      'actions': actions.map((step) => step.toJson()).toList(),
    };
  }
}

/// A typed action row. Common fields and nested sequences are typed; all
/// action-specific/imported properties remain in [fields] and round-trip.
class MilaStep {
  MilaStep({
    required this.type,
    this.id = '',
    this.label = '',
    this.enabled = true,
    Map<String, dynamic> fields = const <String, dynamic>{},
    Map<String, List<MilaStep>> sequences =
        const <String, List<MilaStep>>{},
    List<MilaActionBranch> branches = const <MilaActionBranch>[],
  })  : fields = _jsonMap(fields),
        sequences = <String, List<MilaStep>>{
          for (final entry in sequences.entries)
            entry.key: List<MilaStep>.unmodifiable(entry.value),
        },
        branches = List<MilaActionBranch>.unmodifiable(branches);

  static const List<String> sequenceKeys = <String>[
    'microtask_steps',
    'retry_actions',
    'on_success_actions',
    'on_failure_actions',
    'else_actions',
  ];

  final String id;
  final String type;
  final String label;
  final bool enabled;
  final Map<String, dynamic> fields;
  final Map<String, List<MilaStep>> sequences;
  final List<MilaActionBranch> branches;

  factory MilaStep.fromJson(Map<dynamic, dynamic> json) {
    final data = _jsonMap(json);
    final id = (data.remove('id') ?? '').toString();
    final type = (data.remove('type') ?? 'tap').toString();
    final label = (data.remove('label') ?? '').toString();
    final enabled = data.remove('enabled') != false;

    final nested = <String, List<MilaStep>>{};
    for (final key in sequenceKeys) {
      final raw = data.remove(key);
      if (raw is List) {
        nested[key] = _jsonMapList(raw)
            .map(MilaStep.fromJson)
            .toList(growable: false);
      }
    }

    final rawBranches = data.remove('branches');
    final branches = rawBranches is List
        ? rawBranches
            .whereType<Map>()
            .map(MilaActionBranch.fromJson)
            .toList(growable: false)
        : const <MilaActionBranch>[];

    return MilaStep(
      id: id,
      type: type,
      label: label,
      enabled: enabled,
      fields: data,
      sequences: nested,
      branches: branches,
    );
  }

  List<MilaStep> sequence(String key) =>
      sequences[key] ?? const <MilaStep>[];

  Map<String, dynamic> toJson() {
    final result = _jsonMap(fields);
    if (id.isNotEmpty) result['id'] = id;
    result['type'] = type;
    if (label.isNotEmpty) result['label'] = label;
    result['enabled'] = enabled;
    for (final key in sequenceKeys) {
      final steps = sequences[key];
      if (steps != null) {
        result[key] = steps.map((step) => step.toJson()).toList();
      }
    }
    if (branches.isNotEmpty) {
      result['branches'] = branches.map((branch) => branch.toJson()).toList();
    }
    return result;
  }

  MilaStep copyWith({
    String? id,
    String? type,
    String? label,
    bool? enabled,
    Map<String, dynamic>? fields,
    Map<String, List<MilaStep>>? sequences,
    List<MilaActionBranch>? branches,
  }) {
    return MilaStep(
      id: id ?? this.id,
      type: type ?? this.type,
      label: label ?? this.label,
      enabled: enabled ?? this.enabled,
      fields: fields ?? this.fields,
      sequences: sequences ?? this.sequences,
      branches: branches ?? this.branches,
    );
  }
}

/// The single typed task model used by editor, persistence and execution.
class MilaTask {
  MilaTask({
    required this.id,
    required this.name,
    required List<MilaStep> steps,
    this.enabled = true,
    this.favorite = false,
    this.order = 0,
    Map<String, dynamic> fields = const <String, dynamic>{},
    List<MilaStep> onTaskSuccess = const <MilaStep>[],
    List<MilaStep> onTaskFailure = const <MilaStep>[],
  })  : steps = List<MilaStep>.unmodifiable(steps),
        fields = _jsonMap(fields),
        onTaskSuccess = List<MilaStep>.unmodifiable(onTaskSuccess),
        onTaskFailure = List<MilaStep>.unmodifiable(onTaskFailure);

  final String id;
  final String name;
  final bool enabled;
  final bool favorite;
  final int order;
  final List<MilaStep> steps;
  final List<MilaStep> onTaskSuccess;
  final List<MilaStep> onTaskFailure;

  /// Holds task properties not yet represented by first-class Dart fields.
  /// This preserves schedules, variables, limits, app targeting and imported
  /// configuration without silently dropping source data.
  final Map<String, dynamic> fields;

  factory MilaTask.fromJson(Map<dynamic, dynamic> json) {
    final data = _jsonMap(json);
    final id = (data.remove('id') ?? '').toString();
    final name = (data.remove('name') ?? 'Automation').toString();
    final enabled = data.remove('enabled') != false;
    final favorite = data.remove('favorite') == true;
    final orderValue = data.remove('order');
    final order = orderValue is num
        ? orderValue.toInt()
        : int.tryParse(orderValue?.toString() ?? '') ?? 0;
    final steps = _jsonMapList(data.remove('steps'))
        .map(MilaStep.fromJson)
        .toList(growable: false);
    final onTaskSuccess = _jsonMapList(data.remove('on_task_success_actions'))
        .map(MilaStep.fromJson)
        .toList(growable: false);
    final onTaskFailure = _jsonMapList(data.remove('on_task_failure_actions'))
        .map(MilaStep.fromJson)
        .toList(growable: false);
    return MilaTask(
      id: id,
      name: name,
      enabled: enabled,
      favorite: favorite,
      order: order,
      steps: steps,
      onTaskSuccess: onTaskSuccess,
      onTaskFailure: onTaskFailure,
      fields: data,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      ..._jsonMap(fields),
      'id': id,
      'name': name,
      'enabled': enabled,
      'favorite': favorite,
      'order': order,
      'steps': steps.map((step) => step.toJson()).toList(),
      if (onTaskSuccess.isNotEmpty)
        'on_task_success_actions':
            onTaskSuccess.map((step) => step.toJson()).toList(),
      if (onTaskFailure.isNotEmpty)
        'on_task_failure_actions':
            onTaskFailure.map((step) => step.toJson()).toList(),
    };
  }

  MilaTask copyWith({
    String? id,
    String? name,
    bool? enabled,
    bool? favorite,
    int? order,
    List<MilaStep>? steps,
    List<MilaStep>? onTaskSuccess,
    List<MilaStep>? onTaskFailure,
    Map<String, dynamic>? fields,
  }) {
    return MilaTask(
      id: id ?? this.id,
      name: name ?? this.name,
      enabled: enabled ?? this.enabled,
      favorite: favorite ?? this.favorite,
      order: order ?? this.order,
      steps: steps ?? this.steps,
      onTaskSuccess: onTaskSuccess ?? this.onTaskSuccess,
      onTaskFailure: onTaskFailure ?? this.onTaskFailure,
      fields: fields ?? this.fields,
    );
  }
}
