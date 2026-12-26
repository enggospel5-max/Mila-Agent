/// Selection rules for a text list shared by Paste actions in one task.
class TextGroupCursorPolicy {
  const TextGroupCursorPolicy._();

  static int normalizeIndex(Object? storedValue, int itemCount) {
    final count = itemCount < 0 ? 0 : itemCount;
    final parsed = storedValue is num
        ? storedValue.toInt()
        : int.tryParse(storedValue?.toString().trim() ?? '') ?? 0;
    return parsed.clamp(0, count);
  }

  /// jumpMode: 0 = sequential, 1 = odd messages, 2 = even messages.
  static int selectionIndex(Object? storedValue, int itemCount, int jumpMode) {
    final count = itemCount < 0 ? 0 : itemCount;
    var cursor = normalizeIndex(storedValue, count);
    if (cursor >= count) return count;
    if (jumpMode == 1 && cursor.isOdd) cursor++;
    if (jumpMode == 2 && cursor.isEven) cursor++;
    return cursor.clamp(0, count);
  }

  /// Call only after a paste succeeds or an explicitly requested skip.
  static int nextIndex(int selectedIndex, int itemCount, int jumpMode) {
    final count = itemCount < 0 ? 0 : itemCount;
    if (count == 0) return 0;
    final selected = selectedIndex.clamp(0, count - 1);
    return (selected + (jumpMode == 0 ? 1 : 2)).clamp(0, count);
  }
}
