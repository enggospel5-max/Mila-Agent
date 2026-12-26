package com.mila.agent;

/** Pure bounds and cursor-selection policy for one-item saved text groups. */
final class TextGroupCursorPolicy {
    static final int MAX_ITEMS = 500;

    private TextGroupCursorPolicy() {}

    static int normalizeIndex(String storedValue, int itemCount) {
        int safeCount = clamp(itemCount, 0, MAX_ITEMS);
        int parsed;
        try {
            parsed = Integer.parseInt(storedValue == null ? "0" : storedValue.trim());
        } catch (NumberFormatException invalid) {
            parsed = 0;
        }
        return clamp(parsed, 0, safeCount);
    }

    /**
     * Returns the zero-based item to paste. Jump N skips N items before the first paste
     * and after every successful paste: Jump 1 therefore yields items 2, 4, 6, ...
     * The stored cursor is the next unconsumed base index, shared by all paste actions.
     */
    static int selectionIndex(String storedValue, int itemCount, int jumpCount) {
        int safeCount = clamp(itemCount, 0, MAX_ITEMS);
        int cursor = normalizeIndex(storedValue, safeCount);
        if (cursor >= safeCount) return safeCount;
        int jump = clamp(jumpCount, 0, MAX_ITEMS - 1);

        // A new Jump-mode list starts after the first skipped item (Jump 1 => message 2).
        // If an earlier Paste already consumed message 1, resume exactly at message 2.
        // Once an item is pasted, nextIndex applies the stride for subsequent messages.
        return cursor == 0 ? Math.min(safeCount, jump) : cursor;
    }

    static boolean exhausted(int index, int itemCount) {
        return normalizeIndex(String.valueOf(index), itemCount) >= clamp(itemCount, 0, MAX_ITEMS);
    }

    /** Cursor advances after the pasted item and skips the configured number of messages. */
    static int nextIndex(int selectedIndex, int itemCount) {
        return nextIndex(selectedIndex, itemCount, 0);
    }

    static int nextIndex(int selectedIndex, int itemCount, int jumpCount) {
        int safeCount = clamp(itemCount, 0, MAX_ITEMS);
        if (safeCount == 0) return 0;
        int safeSelected = clamp(selectedIndex, 0, safeCount - 1);
        int jump = clamp(jumpCount, 0, MAX_ITEMS - 1);
        return Math.min(safeCount, safeSelected + 1 + jump);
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
