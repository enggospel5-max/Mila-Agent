package com.mila.agent;

/** Host-side checks for the deterministic parts of the CMmBK button adapter. */
public final class ReferenceButtonMatcherHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        int[] rect = ReferenceButtonMatcher.parseRect("912 116 1056 260");
        check(rect != null && rect[0] == 912 && rect[1] == 116 && rect[2] == 1056 && rect[3] == 260,
                "valid source rectangle should parse");
        check(ReferenceButtonMatcher.parseRect("912 116 1056") == null, "incomplete rectangle rejected");
        check(ReferenceButtonMatcher.parseRect("0 0 0 10") == null, "zero-width rectangle rejected");
        check(ReferenceButtonMatcher.resultIndex(1) == 0, "source click index one maps to first result");
        check(ReferenceButtonMatcher.resultIndex(2) == 1, "source click index two maps to second result");
        check(ReferenceButtonMatcher.resultIndex(9999) == 500, "result index remains bounded");
        int[] scaled = ReferenceButtonMatcher.scaleRect(rect, 1200, 2670, 1080, 2400);
        check(scaled != null && scaled[0] == 821 && scaled[1] == 104 && scaled[2] == 950 && scaled[3] == 234,
                "source rectangle scales to target display coordinates");
        check(ReferenceButtonMatcher.matches("Search", "Search", true), "exact match succeeds");
        check(!ReferenceButtonMatcher.matches("Search contacts", "Search", true), "exact match rejects partial text");
        check(ReferenceButtonMatcher.matches("Search contacts", "Search", false), "partial match succeeds");
        check(ReferenceButtonMatcher.matchesByPriority("Search", "Other", "id/search", "Search", "Other", "id/search", true),
                "text takes priority over description and ID");
        check(!ReferenceButtonMatcher.matchesByPriority("Other", "Search", "id/search", "Search", "Search", "id/search", true),
                "a lower-priority description does not override configured text");
        check(ReferenceButtonMatcher.matchesByPriority("", "Search", "id/search", "", "Search", "id/search", true),
                "description is used when text is empty");
        check(ReferenceButtonMatcher.matchesByPriority("", "", "id/search", "", "", "id/search", true),
                "resource ID is used when text and description are empty");
        check(ReferenceButtonMatcher.matchesCriterion("", "", "", "android.widget.RelativeLayout",
                        "", "", "", "android.widget.RelativeLayout", true),
                "class-only recognition criterion succeeds without a configured text label");
        check(!ReferenceButtonMatcher.matchesCriterion("", "", "", "android.widget.TextView",
                        "", "", "", "android.widget.RelativeLayout", true),
                "class-only recognition criterion rejects a different widget class");
        check(ReferenceButtonMatcher.matchesCriterion("Video call", "", "", "android.widget.TextView",
                        "Video", "", "", "android.widget.TextView", false),
                "partial text plus class recognition succeeds");
        check(ReferenceButtonMatcher.pointInside(10, 10, new int[]{0, 0, 20, 20}, 0), "point inside rectangle");
        check(!ReferenceButtonMatcher.pointInside(30, 30, new int[]{0, 0, 20, 20}, 0), "point outside rectangle rejected");
        check(ActionRepeatPolicy.boundedTotal(0) == 1, "repeat minimum is one");
        check(ActionRepeatPolicy.boundedTotal(500) == 100, "repeat maximum is bounded");
        check(ActionRepeatPolicy.completedAfterSuccess(0) == 1, "successful action increments completion count");
        check(ActionRepeatPolicy.shouldRepeat(1, 2), "repeat continues until required successful count");
        check(!ActionRepeatPolicy.shouldRepeat(2, 2), "repeat stops at required successful count");
        System.out.println("PASS: 18 reference matcher checks and 5 repeat-policy checks");
    }
}
