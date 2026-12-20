package com.mila.agent;

/**
 * Maps only the ClickType enum values observed in the AutoClicker+ AOT string table.
 * Unknown modes deliberately remain unsupported rather than being silently converted.
 */
final class ReferenceClickTypeMapper {
    private ReferenceClickTypeMapper() { }

    static String map(String sourceType) {
        if (sourceType == null) return null;
        switch (sourceType.trim()) {
            case "click": return "tap";
            case "double": return "double_tap";
            case "longPress": return "long_press";
            default: return null;
        }
    }
}
