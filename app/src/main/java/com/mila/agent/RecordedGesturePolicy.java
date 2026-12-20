package com.mila.agent;

/** Classifies a captured one-pointer path without flattening moving or multi-finger gestures. */
final class RecordedGesturePolicy {
    static final String TAP = "tap";
    static final String LONG_PRESS = "long_press";
    static final String MULTI_SWIPE = "multi_swipe";

    private RecordedGesturePolicy() { }

    static String classify(int pointerCount, float maxDisplacementPx, float touchSlopPx,
                           long durationMs, long longPressTimeoutMs) {
        if (pointerCount != 1 || Float.isNaN(maxDisplacementPx) || Float.isInfinite(maxDisplacementPx)
                || maxDisplacementPx > Math.max(1f, touchSlopPx)) {
            return MULTI_SWIPE;
        }
        long holdThreshold = Math.max(650L, Math.max(1L, longPressTimeoutMs));
        return durationMs >= holdThreshold ? LONG_PRESS : TAP;
    }
}
