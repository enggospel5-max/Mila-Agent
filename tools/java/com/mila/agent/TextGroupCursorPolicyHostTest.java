package com.mila.agent;

/** Host-side regression checks for shared, resumable text-list progress. */
public final class TextGroupCursorPolicyHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        check(TextGroupCursorPolicy.normalizeIndex("0", 5) == 0, "initial cursor");
        check(TextGroupCursorPolicy.normalizeIndex("3", 5) == 3, "resume cursor");
        check(TextGroupCursorPolicy.normalizeIndex("-7", 5) == 0, "negative cursor");
        check(TextGroupCursorPolicy.normalizeIndex("broken", 5) == 0, "malformed cursor");
        check(TextGroupCursorPolicy.normalizeIndex("999", 5) == 5, "cursor clamps to size");
        check(TextGroupCursorPolicy.normalizeIndex("750", 900) == 750, "no 500 item cap");

        check(TextGroupCursorPolicy.selectionIndex("0", 5, 0) == 0, "Next starts at message 1");
        check(TextGroupCursorPolicy.nextIndex(0, 5, 0) == 1, "Next advances one");
        check(TextGroupCursorPolicy.selectionIndex("1", 5, 0) == 1, "Next resumes");

        check(TextGroupCursorPolicy.selectionIndex("0", 8, 1) == 0, "Jump 1 begins on 1");
        check(TextGroupCursorPolicy.nextIndex(0, 8, 1) == 2, "Jump 1 advances to 3");
        check(TextGroupCursorPolicy.selectionIndex("1", 8, 1) == 2, "Jump 1 aligns to odd");
        check(TextGroupCursorPolicy.selectionIndex("0", 8, 2) == 1, "Jump 2 begins on 2");
        check(TextGroupCursorPolicy.nextIndex(1, 8, 2) == 3, "Jump 2 advances to 4");

        int cursor = 0, count = 0;
        while (cursor < 500) {
            int index = TextGroupCursorPolicy.selectionIndex(String.valueOf(cursor), 500, 1);
            if (index >= 500) break;
            check(index % 2 == 0, "Jump 1 selects odd messages");
            cursor = TextGroupCursorPolicy.nextIndex(index, 500, 1);
            count++;
        }
        check(count == 250 && cursor == 500, "Jump 1 reaches message 499");
        cursor = 0; count = 0;
        while (cursor < 500) {
            int index = TextGroupCursorPolicy.selectionIndex(String.valueOf(cursor), 500, 2);
            if (index >= 500) break;
            check(index % 2 == 1, "Jump 2 selects even messages");
            cursor = TextGroupCursorPolicy.nextIndex(index, 500, 2);
            count++;
        }
        check(count == 250 && cursor == 500, "Jump 2 reaches message 500");

        cursor = TextGroupCursorPolicy.nextIndex(0, 500, 0);
        check(TextGroupCursorPolicy.selectionIndex(String.valueOf(cursor), 500, 1) == 2,
                "intervening actions preserve shared cursor");
        check(TextGroupCursorPolicy.nextIndex(2, 500, 1) == 4, "next Jump 1 item is 5");
        check(TextGroupCursorPolicy.variableName("", "text-My List").equals("text_group_text_my_list_index"),
                "cursor variable derives from group reference");
        check(TextGroupCursorPolicy.variableName("custom.index", "group").equals("custom.index"),
                "custom cursor variable is preserved");
        System.out.println("PASS: text group cursor policy");
    }
}
