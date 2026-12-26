package com.mila.agent;

/** Host-side regression checks for resumable text-group cursor bounds. */
public final class TextGroupCursorPolicyHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        check(TextGroupCursorPolicy.normalizeIndex("0", 5) == 0, "initial cursor");
        check(TextGroupCursorPolicy.normalizeIndex("3", 5) == 3, "resume cursor");
        check(TextGroupCursorPolicy.normalizeIndex("-7", 5) == 0, "negative cursor clamps to zero");
        check(TextGroupCursorPolicy.normalizeIndex("broken", 5) == 0, "malformed cursor resets safely");
        check(TextGroupCursorPolicy.normalizeIndex("999", 5) == 5, "cursor clamps to group size");
        check(TextGroupCursorPolicy.normalizeIndex("501", 501) == 500, "item count is capped at 500");
        check(TextGroupCursorPolicy.exhausted(0, 0), "empty list is exhausted");
        check(!TextGroupCursorPolicy.exhausted(4, 5), "last item remains available");
        check(TextGroupCursorPolicy.exhausted(5, 5), "end cursor is exhausted");
        check(TextGroupCursorPolicy.nextIndex(0, 5) == 1, "success advances by one");
        check(TextGroupCursorPolicy.nextIndex(4, 5) == 5, "last success reaches end");
        check(TextGroupCursorPolicy.nextIndex(5, 5) == 5, "cursor never exceeds end");
        check(TextGroupCursorPolicy.variableName("", "text-My List").equals("text_group_text_my_list_index"),
                "default cursor variable is derived from group reference");
        check(TextGroupCursorPolicy.variableName("custom.index", "group").equals("custom.index"),
                "custom cursor variable is preserved");
        check(TextGroupCursorPolicy.variableName("a".repeat(100), "group").length() == 80,
                "cursor variable name is bounded");
        System.out.println("PASS: text group cursor policy");
    }
}
