package com.mila.agent;

/** Host-side tests for evidence-bounded imported text-group selection. */
public final class ReferenceTextGroupPolicyHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        check(ReferenceTextGroupPolicy.isSupported(1, false, "paste", false),
                "single-item paste groups remain supported");
        check(ReferenceTextGroupPolicy.isSupported(4, false, "paste", true),
                "explicitly random multi-item paste groups are supported");
        check(ReferenceTextGroupPolicy.isSupported(4, false, "paste", false),
                "non-random multi-item paste groups use sequential order");
        check(!ReferenceTextGroupPolicy.isSupported(4, false, "copy", true),
                "random multi-item clipboard behavior is not implemented");
        check(!ReferenceTextGroupPolicy.isSupported(2, true, "paste", true),
                "variable-backed text items remain unsupported");
        check(!ReferenceTextGroupPolicy.isSupported(0, false, "paste", true),
                "empty text groups remain unsupported");
        check(!ReferenceTextGroupPolicy.isSupported(2, false, "unknown", true),
                "unknown text actions remain unsupported");
        check(ReferenceTextGroupPolicy.selectionIndex(true) == -1,
                "random selection uses the runner random-index sentinel");
        check(ReferenceTextGroupPolicy.selectionIndex(false) == 0,
                "non-random selection uses the first text item");
        System.out.println("PASS: 9 evidence-bounded imported text-group policy checks");
    }
}
