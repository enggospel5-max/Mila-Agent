package com.mila.agent;

/** Host tests for the raw recorder's tap / long-press / path classification. */
public final class RecordedGesturePolicyHostTest {
    private static void check(String actual, String expected, String message) {
        if (!expected.equals(actual)) throw new AssertionError(message + ": " + actual);
    }

    public static void main(String[] args) {
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 90L, 500L),
                RecordedGesturePolicy.TAP, "stationary short touch becomes a tap");
        check(RecordedGesturePolicy.classify(1, 8f, 8f, 100L, 500L),
                RecordedGesturePolicy.TAP, "movement exactly at touch slop remains a tap");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 649L, 500L),
                RecordedGesturePolicy.TAP, "a hold below the 650ms runner minimum remains a tap");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 650L, 500L),
                RecordedGesturePolicy.LONG_PRESS, "a stationary hold at 650ms becomes a long press");
        check(RecordedGesturePolicy.classify(1, 2f, 8f, 800L, 800L),
                RecordedGesturePolicy.LONG_PRESS, "device long-press timeout is respected when it is longer");
        check(RecordedGesturePolicy.classify(1, 9f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "movement beyond touch slop stays a path");
        check(RecordedGesturePolicy.classify(2, 0f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "multi-pointer gestures stay paths");
        check(RecordedGesturePolicy.classify(10, 0f, 8f, 800L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "multi-finger holds are never flattened into long press");
        check(RecordedGesturePolicy.classify(0, 0f, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "empty gesture input is rejected as a path");
        check(RecordedGesturePolicy.classify(1, Float.NaN, 8f, 90L, 500L),
                RecordedGesturePolicy.MULTI_SWIPE, "non-finite displacement is rejected");
        System.out.println("PASS: 10 raw recorder tap/long-press/path classification checks");
    }
}
