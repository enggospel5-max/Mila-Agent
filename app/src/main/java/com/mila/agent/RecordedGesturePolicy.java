package com.mila.agent;

/** Classifies captured touch paths without flattening moving or multi-finger gestures. */
final class RecordedGesturePolicy {
    static final String TAP = "tap";
    static final String LONG_PRESS = "long_press";
    static final String MULTI_TAP = "multi_tap";
    static final String MULTI_SWIPE = "multi_swipe";

    private RecordedGesturePolicy() { }

    static String classify(int pointerCount, float maxDisplacementPx, float touchSlopPx,
                           long maxPointerDurationMs, long longPressTimeoutMs) {
        if (pointerCount <= 0 || Float.isNaN(maxDisplacementPx) || Float.isInfinite(maxDisplacementPx)
                || maxDisplacementPx > Math.max(1f, touchSlopPx)) {
            return MULTI_SWIPE;
        }
        long holdThreshold = Math.max(1L, longPressTimeoutMs);
        if (pointerCount == 1) {
            return maxPointerDurationMs >= holdThreshold ? LONG_PRESS : TAP;
        }
        // Stationary multi-pointer gestures are taps only while every finger is below
        // the platform long-press threshold; longer holds retain their full paths.
        return maxPointerDurationMs < holdThreshold ? MULTI_TAP : MULTI_SWIPE;
    }
}
