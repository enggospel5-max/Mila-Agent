package com.mila.agent;

/** Host tests for native tap, long-press, multi-tap and path classification. */
public final class RecordedGesturePolicyHostTest {
    private static void check(String actual, String expected, String message) {
        if (!expected.equals(actual)) throw new AssertionError(message + ": " + actual);
    }

    public static void main(String[] args) {
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 90L, 500L),
                RecordedGesturePolicy.TAP, "stationary short touch becomes a tap");
        check(RecordedGesturePolicy.classify(1, 8f, 8f, 499L, 500L),
                RecordedGesturePolicy.TAP, "movement exactly at touch slop remains a tap");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 499L, 500L),
                RecordedGesturePolicy.TAP, "hold below platform timeout remains a timed tap");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 500L, 500L),
                RecordedGesturePolicy.LONG_PRESS, "platform timeout boundary becomes long press");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 799L, 800L),
                RecordedGesturePolicy.TAP, "longer device timeout is respected");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 800L, 800L),
                RecordedGesturePolicy.LONG_PRESS, "longer platform timeout boundary becomes long press");
        check(RecordedGesturePolicy.classify(1, 9f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "movement beyond touch slop stays a path");
        check(RecordedGesturePolicy.classify(2, 0f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_TAP, "stationary short two-finger touch becomes multi-tap");
        check(RecordedGesturePolicy.classify(10, 0f, 8f, 400L, 500L),
                RecordedGesturePolicy.MULTI_TAP, "stationary short ten-finger touch remains multi-tap");
        check(RecordedGesturePolicy.classify(2, 0f, 8f, 500L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "long multi-finger hold preserves the path");
        check(RecordedGesturePolicy.classify(2, 9f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "moving multi-finger input remains a path");
        check(RecordedGesturePolicy.classify(0, 0f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "empty pointer input is rejected");
        check(RecordedGesturePolicy.classify(1, Float.NaN, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "non-finite displacement is rejected");
        System.out.println("PASS: 13 raw recorder tap/long-press/multi-tap/path classification checks");
    }
}
