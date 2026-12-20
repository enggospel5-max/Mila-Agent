package com.mila.agent;

/** Pure helpers used by the CMmBK button-recognition adapter. */
final class ReferenceButtonMatcher {
    private ReferenceButtonMatcher() {}

    static int[] parseRect(String flattened) {
        if (flattened == null) return null;
        String value = flattened.trim();
        if (value.isEmpty() || "null".equalsIgnoreCase(value)) return null;
        String[] parts = value.split("[\\s,;]+", -1);
        if (parts.length != 4) return null;
        try {
            int left = Integer.parseInt(parts[0]);
            int top = Integer.parseInt(parts[1]);
            int right = Integer.parseInt(parts[2]);
            int bottom = Integer.parseInt(parts[3]);
            if (right <= left || bottom <= top) return null;
            return new int[] {left, top, right, bottom};
        } catch (NumberFormatException invalid) {
            return null;
        }
    }

    static int[] scaleRect(int[] rect, int sourceWidth, int sourceHeight, int targetWidth, int targetHeight) {
        if (rect == null || sourceWidth <= 0 || sourceHeight <= 0 || targetWidth <= 0 || targetHeight <= 0) return null;
        double sx = targetWidth / (double) sourceWidth;
        double sy = targetHeight / (double) sourceHeight;
        return new int[] {
                (int) Math.round(rect[0] * sx),
                (int) Math.round(rect[1] * sy),
                (int) Math.round(rect[2] * sx),
                (int) Math.round(rect[3] * sy)
        };
    }

    /** The reference backup records clickIndex=1 for the first matched result. */
    static int resultIndex(int sourceClickIndex) {
        return sourceClickIndex <= 1 ? 0 : Math.min(500, sourceClickIndex - 1);
    }

    static boolean matches(String actual, String expected, boolean fullMatch) {
        if (expected == null || expected.isEmpty()) return true;
        if (actual == null) return false;
        String a = actual.trim();
        String e = expected.trim();
        return fullMatch ? a.equals(e) : a.contains(e);
    }

    /** Class/rectangle-only criteria are valid; a label is optional when the source supplied none. */
    static boolean matchesCriterion(String actualText, String actualDescription, String actualId, String actualClass,
                                    String wantedText, String wantedDescription, String wantedId, String wantedClass,
                                    boolean fullMatch) {
        if (wantedClass != null && !wantedClass.trim().isEmpty()
                && !wantedClass.trim().equals(actualClass == null ? "" : actualClass.trim())) return false;
        boolean hasLabel = (wantedText != null && !wantedText.trim().isEmpty())
                || (wantedDescription != null && !wantedDescription.trim().isEmpty())
                || (wantedId != null && !wantedId.trim().isEmpty());
        return !hasLabel || matchesByPriority(actualText, actualDescription, actualId,
                wantedText, wantedDescription, wantedId, fullMatch);
    }

    /** The reference explicitly documents text > description > resource ID priority. */
    static boolean matchesByPriority(String actualText, String actualDescription, String actualId,
                                     String wantedText, String wantedDescription, String wantedId,
                                     boolean fullMatch) {
        if (wantedText != null && !wantedText.trim().isEmpty())
            return matches(actualText, wantedText, fullMatch);
        if (wantedDescription != null && !wantedDescription.trim().isEmpty())
            return matches(actualDescription, wantedDescription, fullMatch);
        if (wantedId != null && !wantedId.trim().isEmpty())
            return matches(actualId, wantedId, fullMatch);
        return false;
    }

    static boolean pointInside(int x, int y, int[] rect, int tolerancePx) {
        if (rect == null) return true;
        int t = Math.max(0, tolerancePx);
        return x >= rect[0] - t && x <= rect[2] + t && y >= rect[1] - t && y <= rect[3] + t;
    }
}
