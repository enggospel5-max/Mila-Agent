package com.mila.agent;

/** Bounded, success-driven repetition policy shared by imported and user-created steps. */
final class ActionRepeatPolicy {
    static final int MAX_REPEAT_COUNT = 100;
    private ActionRepeatPolicy() {}

    static int boundedTotal(int count) {
        return Math.max(1, Math.min(MAX_REPEAT_COUNT, count));
    }

    static int completedAfterSuccess(int completed) {
        return Math.max(0, completed) + 1;
    }

    static boolean shouldRepeat(int completed, int total) {
        return completed < boundedTotal(total);
    }
}
