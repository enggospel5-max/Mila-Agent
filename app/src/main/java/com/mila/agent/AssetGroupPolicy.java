package com.mila.agent;

import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/** Canonical group-name normalization for shared recognition-resource imports. */
final class AssetGroupPolicy {
    private AssetGroupPolicy() { }

    static String key(String value) {
        return value == null ? "" : value.trim().toLowerCase(Locale.ROOT);
    }

    static boolean sameName(String left, String right) {
        String a = key(left);
        return !a.isEmpty() && a.equals(key(right));
    }

    private static List<String> uniqueNames(List<String> candidates, boolean includeDefault) {
        Map<String, String> unique = new LinkedHashMap<>();
        if (includeDefault) unique.put("default", "Default");
        if (candidates != null) for (String candidate : candidates) {
            if (candidate == null) continue;
            String display = candidate.trim();
            String normalized = key(display);
            if (!normalized.isEmpty() && !unique.containsKey(normalized)) unique.put(normalized, display);
        }
        return new ArrayList<>(unique.values());
    }

    /** Adds Default first, trims names, keeps first display spelling and removes case/space duplicates. */
    static List<String> normalize(List<String> candidates) {
        return uniqueNames(candidates, true);
    }

    /** De-duplicates a share package's actual group references without inventing an unused Default group. */
    static List<String> distinct(List<String> candidates) {
        return uniqueNames(candidates, false);
    }

    static List<String> merge(List<String> existing, List<String> incoming) {
        List<String> combined = new ArrayList<>();
        if (existing != null) combined.addAll(existing);
        if (incoming != null) combined.addAll(incoming);
        return normalize(combined);
    }

    /** Returns the existing display name for an equivalent group or a trimmed new name. */
    static String canonicalName(List<String> canonicalNames, String candidate) {
        String display = candidate == null ? "" : candidate.trim();
        String wanted = key(display);
        if (wanted.isEmpty()) return "Default";
        if (canonicalNames != null) for (String current : canonicalNames) {
            if (sameName(current, display)) return current.trim();
        }
        return display;
    }
}
