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
        check(TextGroupCursorPolicy.selectionIndex("0", 5, 0) == 0, "normal mode starts at message 1");
        check(TextGroupCursorPolicy.selectionIndex("1", 5, 0) == 1, "normal mode continues at message 2");
        check(TextGroupCursorPolicy.selectionIndex("0", 5, 1) == 1, "Jump 1 starts at message 2");
        check(TextGroupCursorPolicy.selectionIndex("2", 5, 1) == 3, "Jump 1 continues at message 4");
        check(TextGroupCursorPolicy.selectionIndex("4", 5, 1) == 5, "Jump 1 exhausts after message 5");
        check(TextGroupCursorPolicy.selectionIndex("500", 500, 1) == 500, "jump cursor ends safely at item 500");
        int cursor = 0;
        for (int expected = 0; expected < 500; expected++) {
            int selected = TextGroupCursorPolicy.selectionIndex(String.valueOf(cursor), 500, 0);
            check(selected == expected, "sequential item " + (expected + 1));
            cursor = TextGroupCursorPolicy.nextIndex(selected, 500);
        }
        check(cursor == 500, "500 messages are processed one at a time");
        cursor = 0;
        for (int expected = 1; expected < 500; expected += 2) {
            int selected = TextGroupCursorPolicy.selectionIndex(String.valueOf(cursor), 500, 1);
            check(selected == expected, "jump message " + (expected + 1));
            cursor = TextGroupCursorPolicy.nextIndex(selected, 500);
        }
        check(cursor == 500, "Jump 1 reaches message 500 without exceeding the list");
        check(TextGroupCursorPolicy.variableName("", "text-My List").equals("text_group_text_my_list_index"),
                "default cursor variable is derived from group reference");
        check(TextGroupCursorPolicy.variableName("custom.index", "group").equals("custom.index"),
                "custom cursor variable is preserved");
        check(TextGroupCursorPolicy.variableName("a".repeat(100), "group").length() == 80,
                "cursor variable name is bounded");
        System.out.println("PASS: text group cursor policy");
    }
}
