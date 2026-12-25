import 'dart:math';

enum StepKind {
  tap, doubleTap, longPress, swipe, drag, scroll, delay,
  findText, waitForText, findImage, findColour, typeText, paste,
  launchApp, back, home, repeat, condition, networkCheck,
  soundCheck, speechCheck, barcode,
}

extension StepKindInfo on StepKind {
  String get label => switch (this) {
    StepKind.tap => 'Tap',
    StepKind.doubleTap => 'Double tap',
    StepKind.longPress => 'Long press',
    StepKind.swipe => 'Swipe',
    StepKind.drag => 'Drag',
    StepKind.scroll => 'Scroll',
    StepKind.delay => 'Wait',
    StepKind.findText => 'Find text',
    StepKind.waitForText => 'Wait for text',
    StepKind.findImage => 'Find image',
    StepKind.findColour => 'Find colour',
    StepKind.typeText => 'Type text',
    StepKind.paste => 'Paste',
    StepKind.launchApp => 'Open app',
    StepKind.back => 'Back',
    StepKind.home => 'Home',
    StepKind.repeat => 'Repeat',
    StepKind.condition => 'Condition',
    StepKind.networkCheck => 'Network check',
    StepKind.soundCheck => 'Sound check',
    StepKind.speechCheck => 'Speech check',
    StepKind.barcode => 'QR / barcode',
  };

  bool get needsTarget => switch (this) {
    StepKind.tap || StepKind.doubleTap || StepKind.longPress ||
    StepKind.swipe || StepKind.drag || StepKind.scroll ||
    StepKind.findText || StepKind.waitForText ||
    StepKind.findImage || StepKind.findColour ||
    StepKind.typeText || StepKind.paste => true,
    _ => false,
  };
}

String createId() =>
    '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}${Random.secure().nextInt(1 << 20).toRadixString(36)}';

class TargetRect {
  const TargetRect({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;

  Map<String, dynamic> toJson() => {
    'left': left, 'top': top, 'right': right, 'bottom': bottom,
  };

  factory TargetRect.fromJson(Map<String, dynamic> json) => TargetRect(
    left: (json['left'] as num?)?.toDouble() ?? 0,
    top: (json['top'] as num?)?.toDouble() ?? 0,
    right: (json['right'] as num?)?.toDouble() ?? 0,
    bottom: (json['bottom'] as num?)?.toDouble() ?? 0,
  );
}

class TargetRef {
  const TargetRef({
    required this.label,
    required this.packageName,
    required this.bounds,
    this.text,
    this.viewId,
    this.role,
    this.nodePath = const [],
    this.isVisual = false,
  });

  final String label;
  final String packageName;
  final TargetRect bounds;
  final String? text;
  final String? viewId;
  final String? role;
  final List<int> nodePath;
  final bool isVisual;

  Map<String, dynamic> toJson() => {
    'label': label,
    'packageName': packageName,
    'bounds': bounds.toJson(),
    'text': text,
    'viewId': viewId,
    'role': role,
    'nodePath': nodePath,
    'isVisual': isVisual,
  };

  factory TargetRef.fromJson(Map<String, dynamic> json) {
    final rawBounds = json['bounds'];
    return TargetRef(
      label: json['label'] as String? ?? 'Selected target',
      packageName: json['packageName'] as String? ?? '',
      bounds: rawBounds is Map
          ? TargetRect.fromJson(Map<String, dynamic>.from(rawBounds))
          : const TargetRect(left: 0, top: 0, right: 0, bottom: 0),
      text: json['text'] as String?,
      viewId: json['viewId'] as String?,
      role: json['role'] as String?,
      nodePath: (json['nodePath'] as List<dynamic>? ?? const [])
          .whereType<num>().map((value) => value.toInt()).toList(),
      isVisual: json['isVisual'] as bool? ?? false,
    );
  }
}

class AutomationStep {
  AutomationStep({
    String? id,
    required this.kind,
    this.enabled = true,
    this.target,
    Map<String, dynamic>? settings,
    this.retryCount = 0,
    this.retryDelayMs = 700,
    this.timeoutMs = 10000,
    this.onSuccessId,
    this.onFailureId,
  })  : id = id ?? createId(),
        settings = settings ?? {};

  final String id;
  final StepKind kind;
  bool enabled;
  TargetRef? target;
  Map<String, dynamic> settings;
  int retryCount;
  int retryDelayMs;
  int timeoutMs;
  String? onSuccessId;
  String? onFailureId;

  AutomationStep copyWith({
    bool? enabled,
    TargetRef? target,
    bool clearTarget = false,
    Map<String, dynamic>? settings,
    int? retryCount,
    int? retryDelayMs,
    int? timeoutMs,
    String? onSuccessId,
    bool clearOnSuccess = false,
    String? onFailureId,
    bool clearOnFailure = false,
  }) => AutomationStep(
    id: id,
    kind: kind,
    enabled: enabled ?? this.enabled,
    target: clearTarget ? null : (target ?? this.target),
    settings: settings ?? Map<String, dynamic>.from(this.settings),
    retryCount: retryCount ?? this.retryCount,
    retryDelayMs: retryDelayMs ?? this.retryDelayMs,
    timeoutMs: timeoutMs ?? this.timeoutMs,
    onSuccessId: clearOnSuccess ? null : (onSuccessId ?? this.onSuccessId),
    onFailureId: clearOnFailure ? null : (onFailureId ?? this.onFailureId),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind.name,
    'enabled': enabled,
    'target': target?.toJson(),
    'settings': settings,
    'retryCount': retryCount,
    'retryDelayMs': retryDelayMs,
    'timeoutMs': timeoutMs,
    'onSuccessId': onSuccessId,
    'onFailureId': onFailureId,
  };

  factory AutomationStep.fromJson(Map<String, dynamic> json) {
    final kind = StepKind.values.firstWhere(
      (value) => value.name == (json['kind'] as String? ?? 'tap'),
      orElse: () => StepKind.tap,
    );
    final rawTarget = json['target'];
    final rawSettings = json['settings'];
    return AutomationStep(
      id: json['id'] as String?,
      kind: kind,
      enabled: json['enabled'] as bool? ?? true,
      target: rawTarget is Map
          ? TargetRef.fromJson(Map<String, dynamic>.from(rawTarget))
          : null,
      settings: rawSettings is Map
          ? Map<String, dynamic>.from(rawSettings)
          : {},
      retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
      retryDelayMs: (json['retryDelayMs'] as num?)?.toInt() ?? 700,
      timeoutMs: (json['timeoutMs'] as num?)?.toInt() ?? 10000,
      onSuccessId: json['onSuccessId'] as String?,
      onFailureId: json['onFailureId'] as String?,
    );
  }
}

class AutomationTask {
  AutomationTask({
    String? id,
    required this.name,
    this.folderId,
    this.favorite = false,
    List<AutomationStep>? steps,
    DateTime? updatedAt,
  })  : id = id ?? createId(),
        steps = steps ?? [],
        updatedAt = updatedAt ?? DateTime.now();

  final String id;
  String name;
  String? folderId;
  bool favorite;
  List<AutomationStep> steps;
  DateTime updatedAt;

  AutomationTask copyWith({
    String? name,
    String? folderId,
    bool clearFolder = false,
    bool? favorite,
    List<AutomationStep>? steps,
  }) => AutomationTask(
    id: id,
    name: name ?? this.name,
    folderId: clearFolder ? null : (folderId ?? this.folderId),
    favorite: favorite ?? this.favorite,
    steps: steps ?? List<AutomationStep>.from(this.steps),
    updatedAt: DateTime.now(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'folderId': folderId,
    'favorite': favorite,
    'steps': steps.map((step) => step.toJson()).toList(),
    'updatedAt': updatedAt.toIso8601String(),
  };

  factory AutomationTask.fromJson(Map<String, dynamic> json) {
    final rawSteps = json['steps'] as List<dynamic>? ?? const [];
    return AutomationTask(
      id: json['id'] as String?,
      name: json['name'] as String? ?? 'Untitled task',
      folderId: json['folderId'] as String?,
      favorite: json['favorite'] as bool? ?? false,
      steps: rawSteps.whereType<Map>()
          .map((value) => AutomationStep.fromJson(Map<String, dynamic>.from(value)))
          .toList(),
      updatedAt: DateTime.tryParse(json['updatedAt'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class RunRecord {
  const RunRecord({
    required this.id,
    required this.taskId,
    required this.taskName,
    required this.startedAt,
    required this.finishedAt,
    required this.status,
    required this.stepResults,
    this.message,
    this.retryCount = 0,
  });

  final String id;
  final String taskId;
  final String taskName;
  final DateTime startedAt;
  final DateTime finishedAt;
  final String status;
  final Map<String, String> stepResults;
  final String? message;
  final int retryCount;

  Map<String, dynamic> toJson() => {
    'id': id,
    'taskId': taskId,
    'taskName': taskName,
    'startedAt': startedAt.toIso8601String(),
    'finishedAt': finishedAt.toIso8601String(),
    'status': status,
    'stepResults': stepResults,
    'message': message,
    'retryCount': retryCount,
  };

  factory RunRecord.fromJson(Map<String, dynamic> json) => RunRecord(
    id: json['id'] as String? ?? createId(),
    taskId: json['taskId'] as String? ?? '',
    taskName: json['taskName'] as String? ?? 'Task',
    startedAt: DateTime.tryParse(json['startedAt'] as String? ?? '') ?? DateTime.now(),
    finishedAt: DateTime.tryParse(json['finishedAt'] as String? ?? '') ?? DateTime.now(),
    status: json['status'] as String? ?? 'failed',
    stepResults: Map<String, String>.from(json['stepResults'] as Map? ?? const {}),
    message: json['message'] as String?,
    retryCount: (json['retryCount'] as num?)?.toInt() ?? 0,
  );
}
