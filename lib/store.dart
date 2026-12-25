import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

abstract interface class MilaPreferences {
  Future<String?> getString(String key);
  Future<bool?> getBool(String key);
  Future<int?> getInt(String key);
  Future<void> setString(String key, String value);
  Future<void> setBool(String key, bool value);
  Future<void> setInt(String key, int value);
}

class SharedPreferencesMilaAdapter implements MilaPreferences {
  SharedPreferencesMilaAdapter({SharedPreferencesAsync? preferences})
      : _preferences = preferences ?? SharedPreferencesAsync();

  final SharedPreferencesAsync _preferences;

  @override
  Future<String?> getString(String key) => _preferences.getString(key);

  @override
  Future<bool?> getBool(String key) => _preferences.getBool(key);

  @override
  Future<int?> getInt(String key) => _preferences.getInt(key);

  @override
  Future<void> setString(String key, String value) =>
      _preferences.setString(key, value);

  @override
  Future<void> setBool(String key, bool value) =>
      _preferences.setBool(key, value);

  @override
  Future<void> setInt(String key, int value) =>
      _preferences.setInt(key, value);
}

class MilaStore extends ChangeNotifier {
  MilaStore({MilaPreferences? preferences})
      : _preferences = preferences ?? SharedPreferencesMilaAdapter();

  final MilaPreferences _preferences;
  static const _tasksKey = 'mila.tasks.v1';
  static const _historyKey = 'mila.history.v1';
  static const _darkModeKey = 'mila.darkMode';
  static const _delayKey = 'mila.defaultDelayMs';
  static const _foldersKey = 'mila.folders.v1';

  List<AutomationTask> tasks = [];
  List<RunRecord> history = [];
  List<String> folders = [];
  bool darkMode = false;
  int defaultDelayMs = 500;
  bool initialized = false;

  Future<void> initialize() async {
    final taskJson = await _preferences.getString(_tasksKey);
    final historyJson = await _preferences.getString(_historyKey);
    final foldersJson = await _preferences.getString(_foldersKey);
    tasks = _decodeList(taskJson)
        .whereType<Map>()
        .map((value) => AutomationTask.fromJson(Map<String, dynamic>.from(value)))
        .toList();
    history = _decodeList(historyJson)
        .whereType<Map>()
        .map((value) => RunRecord.fromJson(Map<String, dynamic>.from(value)))
        .toList();
    folders = _decodeList(foldersJson).whereType<String>().toSet().toList();
    for (final folder in tasks.map((task) => task.folderId).whereType<String>()) {
      if (!folders.contains(folder)) folders.add(folder);
    }
    darkMode = await _preferences.getBool(_darkModeKey) ?? false;
    defaultDelayMs = await _preferences.getInt(_delayKey) ?? 500;
    initialized = true;
    notifyListeners();
  }

  List<dynamic> _decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      return decoded is List ? decoded : [];
    } on FormatException {
      return [];
    }
  }

  Future<void> saveTask(AutomationTask task) async {
    task.updatedAt = DateTime.now();
    final index = tasks.indexWhere((value) => value.id == task.id);
    tasks = index < 0
        ? [task, ...tasks]
        : [for (var i = 0; i < tasks.length; i++) i == index ? task : tasks[i]];
    await _persistTasks();
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    tasks = tasks.where((task) => task.id != id).toList();
    await _persistTasks();
    notifyListeners();
  }

  Future<bool> createFolder(String name) async {
    final value = name.trim();
    if (value.isEmpty || folders.any((folder) => folder.toLowerCase() == value.toLowerCase())) {
      return false;
    }
    folders = [...folders, value];
    await _persistFolders();
    notifyListeners();
    return true;
  }

  Future<void> deleteFolder(String name) async {
    folders = folders.where((folder) => folder != name).toList();
    tasks = tasks.map((task) => task.folderId == name
        ? task.copyWith(clearFolder: true)
        : task).toList();
    await _persistFolders();
    await _persistTasks();
    notifyListeners();
  }

  Future<void> moveTaskToFolder(String taskId, String? folderId) async {
    final index = tasks.indexWhere((task) => task.id == taskId);
    if (index < 0) return;
    tasks = [
      for (var i = 0; i < tasks.length; i++)
        if (i == index)
          tasks[i].copyWith(folderId: folderId, clearFolder: folderId == null)
        else
          tasks[i],
    ];
    await _persistTasks();
    notifyListeners();
  }

  Future<void> duplicateTask(AutomationTask source) async {
    final duplicate = AutomationTask(
      name: '${source.name} copy',
      folderId: source.folderId,
      steps: source.steps.map((step) => step.copyWith()).toList(),
    );
    await saveTask(duplicate);
  }

  Future<void> addRun(RunRecord record) async {
    history = [record, ...history].take(250).toList();
    await _persistHistory();
    notifyListeners();
  }

  Future<void> clearHistory() async {
    history = [];
    await _persistHistory();
    notifyListeners();
  }

  Future<void> setDarkMode(bool value) async {
    darkMode = value;
    await _preferences.setBool(_darkModeKey, value);
    notifyListeners();
  }

  Future<void> setDefaultDelay(int value) async {
    defaultDelayMs = value.clamp(100, 5000).toInt();
    await _preferences.setInt(_delayKey, defaultDelayMs);
    notifyListeners();
  }

  Future<void> importTasks(String value) async {
    final decoded = jsonDecode(value);
    if (decoded is! List) throw const FormatException('Expected a task list.');
    final imported = decoded.whereType<Map>()
        .map((entry) => AutomationTask.fromJson(Map<String, dynamic>.from(entry)))
        .toList();
    final existing = tasks.map((task) => task.id).toSet();
    tasks = [...imported.where((task) => !existing.contains(task.id)), ...tasks];
    await _persistTasks();
    notifyListeners();
  }

  String exportTasks() =>
      jsonEncode(tasks.map((task) => task.toJson()).toList());

  Future<void> _persistTasks() async {
    await _preferences.setString(
      _tasksKey,
      jsonEncode(tasks.map((task) => task.toJson()).toList()),
    );
  }

  Future<void> _persistHistory() async {
    await _preferences.setString(
      _historyKey,
      jsonEncode(history.map((run) => run.toJson()).toList()),
    );
  }

  Future<void> _persistFolders() async {
    await _preferences.setString(_foldersKey, jsonEncode(folders));
  }
}
