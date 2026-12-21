package com.mila.agent;

/** Bounded page-size policy for rendering long run-history lists incrementally. */
final class HistoryPagePolicy {
    static final int PAGE_SIZE = 50;

    private HistoryPagePolicy() { }

    static int visibleCount(int matchingCount, int limit) {
        return Math.min(Math.max(0, matchingCount), Math.max(0, limit));
    }

    static int nextLimit(int currentLimit, int matchingCount) {
        int current = Math.max(0, currentLimit);
        int total = Math.max(0, matchingCount);
        long candidate = (long) current + PAGE_SIZE;
        return (int) Math.min(total, candidate);
    }

    static boolean hasMore(int matchingCount, int visibleCount) {
        return Math.max(0, matchingCount) > Math.max(0, visibleCount);
    }
}
