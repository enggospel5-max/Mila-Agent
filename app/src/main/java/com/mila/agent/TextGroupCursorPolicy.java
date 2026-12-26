package com.mila.agent;

/** Cursor policy for a text list shared by every Paste step in one automation. */
final class TextGroupCursorPolicy {
    private TextGroupCursorPolicy() {}

    static int normalizeIndex(String storedValue, int itemCount) {
        int count = Math.max(0, itemCount);
        int parsed;
        try {
            parsed = Integer.parseInt(storedValue == null ? "0" : storedValue.trim());
        } catch (NumberFormatException invalid) {
            parsed = 0;
        }
        return clamp(parsed, 0, count);
    }

    /** jumpMode: 0 = sequential, 1 = odd messages, 2 = even messages. */
    static int selectionIndex(String storedValue, int itemCount, int jumpMode) {
        int count = Math.max(0, itemCount);
        int cursor = normalizeIndex(storedValue, count);
        if (cursor >= count) return count;
        if (jumpMode == 1 && (cursor & 1) != 0) cursor++;
        if (jumpMode == 2 && (cursor & 1) == 0) cursor++;
        return Math.min(count, cursor);
    }

    static boolean exhausted(int index, int itemCount) {
        return normalizeIndex(String.valueOf(index), itemCount) >= Math.max(0, itemCount);
    }

    static int nextIndex(int selectedIndex, int itemCount, int jumpMode) {
        int count = Math.max(0, itemCount);
        if (count == 0) return 0;
        int selected = clamp(selectedIndex, 0, count - 1);
        return Math.min(count, selected + (jumpMode == 0 ? 1 : 2));
    }

    static String variableName(String requested, String groupReference) {
        String value = requested == null ? "" : requested.trim();
        if (value.isEmpty()) {
            String slug = groupReference == null ? "" : groupReference.toLowerCase(java.util.Locale.ROOT)
                    .replaceAll("[^a-z0-9]+", "_")
                    .replaceAll("^_+|_+$", "");
            value = slug.isEmpty() ? "text_group" : "text_group_" + slug;
            value += "_index";
        }
        value = value.replaceAll("[^a-zA-Z0-9_.-]+", "_");
        if (value.isEmpty()) value = "text_group_index";
        return value.length() > 80 ? value.substring(0, 80) : value;
    }

    private static int clamp(int value, int min, int max) {
        return Math.max(min, Math.min(max, value));
    }
}
