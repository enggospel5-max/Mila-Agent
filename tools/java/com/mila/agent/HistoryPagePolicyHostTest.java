package com.mila.agent;

/** Host regressions for run-history incremental paging. */
public final class HistoryPagePolicyHostTest {
    private static void check(int actual, int expected, String message) {
        if (actual != expected) throw new AssertionError(message + ": expected " + expected + ", got " + actual);
    }

    private static void check(boolean actual, boolean expected, String message) {
        if (actual != expected) throw new AssertionError(message + ": " + actual);
    }

    public static void main(String[] args) {
        check(HistoryPagePolicy.PAGE_SIZE, 50, "history renders at most 50 records per page");
        check(HistoryPagePolicy.visibleCount(0, 50), 0, "empty history renders no records");
        check(HistoryPagePolicy.visibleCount(12, 50), 12, "short history renders all matching records");
        check(HistoryPagePolicy.visibleCount(75, 50), 50, "first page caps rendered records at 50");
        check(HistoryPagePolicy.visibleCount(75, 100), 75, "second page can render remaining matches");
        check(HistoryPagePolicy.visibleCount(-4, 50), 0, "negative match count is treated as empty");
        check(HistoryPagePolicy.visibleCount(20, -1), 0, "negative page limit is treated as zero");
        check(HistoryPagePolicy.nextLimit(50, 120), 100, "load more advances by 50");
        check(HistoryPagePolicy.nextLimit(100, 120), 120, "last page clamps to remaining records");
        check(HistoryPagePolicy.nextLimit(100, 100), 100, "completed list does not grow");
        check(HistoryPagePolicy.nextLimit(0, 20), 20, "short list clamps the first page");
        check(HistoryPagePolicy.nextLimit(-10, 120), 50, "invalid current limit recovers to first page");
        check(HistoryPagePolicy.nextLimit(Integer.MAX_VALUE - 5, Integer.MAX_VALUE), Integer.MAX_VALUE,
                "large limits do not overflow while advancing");
        check(HistoryPagePolicy.hasMore(51, 50), true, "more button appears when hidden matches remain");
        check(HistoryPagePolicy.hasMore(50, 50), false, "more button disappears when all matches are visible");
        check(HistoryPagePolicy.hasMore(3, 10), false, "more button is hidden for short lists");
        check(HistoryPagePolicy.hasMore(-2, 0), false, "empty history has no next page");
        System.out.println("PASS: 16 history pagination policy checks");
    }
}
