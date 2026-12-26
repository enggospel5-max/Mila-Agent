package com.mila.agent;

/** Pure bounds and naming policy for persisted one-item text-group progress. */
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

    static boolean exhausted(int index, int itemCount) {
        return normalizeIndex(String.valueOf(index), itemCount) >= clamp(itemCount, 0, MAX_ITEMS);
    }

    static int nextIndex(int index, int itemCount) {
        int safeCount = clamp(itemCount, 0, MAX_ITEMS);
        return Math.min(safeCount, normalizeIndex(String.valueOf(index), safeCount) + 1);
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
