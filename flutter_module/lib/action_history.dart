import 'dart:convert';

/// Bounded undo/redo history for the shared ordered automation action list.
class ActionEditHistory {
  ActionEditHistory({this.limit = 100}) {
    if (limit < 1) {
      throw ArgumentError.value(limit, 'limit', 'Must be at least 1');
    }
  }

  final int limit;
  final List<List<Map<String, dynamic>>> _undo = [];
  final List<List<Map<String, dynamic>>> _redo = [];

  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  int get undoCount => _undo.length;
  int get redoCount => _redo.length;

  List<Map<String, dynamic>> _copy(List<Map<String, dynamic>> steps) {
    final encoded = jsonEncode(steps);
    final decoded = jsonDecode(encoded);
    if (decoded is! List) {
      throw const FormatException('Action history snapshot must be a list');
    }
    return decoded
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  void record(List<Map<String, dynamic>> current) {
    _undo.add(_copy(current));
    if (_undo.length > limit) {
      _undo.removeRange(0, _undo.length - limit);
    }
    _redo.clear();
  }

  List<Map<String, dynamic>>? undo(List<Map<String, dynamic>> current) {
    if (_undo.isEmpty) return null;
    _redo.add(_copy(current));
    return _copy(_undo.removeLast());
  }

  List<Map<String, dynamic>>? redo(List<Map<String, dynamic>> current) {
    if (_redo.isEmpty) return null;
    _undo.add(_copy(current));
    if (_undo.length > limit) {
      _undo.removeRange(0, _undo.length - limit);
    }
    return _copy(_redo.removeLast());
  }

  void clear() {
    _undo.clear();
    _redo.clear();
  }
}
