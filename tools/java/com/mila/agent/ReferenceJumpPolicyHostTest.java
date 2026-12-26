package com.mila.agent;

import java.util.Arrays;
import java.util.Collections;
import java.util.List;

/** Host tests for strict same-sequence CMmBK jump-target resolution. */
public final class ReferenceJumpPolicyHostTest {
    private static ReferenceJumpPolicy.ActionRef ref(String uuid, int index) {
        return new ReferenceJumpPolicy.ActionRef(uuid, index);
    }

    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        List<ReferenceJumpPolicy.ActionRef> siblings = Arrays.asList(
                ref("first", 0), ref("middle", 1), ref("last", 2));
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "middle") == 1,
                "a unique sibling UUID resolves to its local sequence position");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "last") == 2,
                "last sibling UUID resolves to the correct local position");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "") == -1,
                "empty UUID remains unresolved; a numeric source index is not assumed");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, null) == -1,
                "missing UUID remains unresolved");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "missing") == -1,
                "unknown target UUID remains unresolved");
        check(ReferenceJumpPolicy.resolveTargetIndex(
                Arrays.asList(ref("first", 0), ref("gap", 2)), "gap") == -1,
                "non-contiguous sibling indices are rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(
                Arrays.asList(ref("duplicate", 0), ref("duplicate", 1)), "duplicate") == -1,
                "duplicate sibling UUIDs are rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(Collections.emptyList(), "first") == -1,
                "missing sibling scope is rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(
                Arrays.asList(ref("first", -1), ref("second", -1)), "second") == -1,
                "shared action records with unscoped indexes are rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(
                Arrays.asList(ref("first", 0), null), "first") == -1,
                "incomplete sibling records are rejected");
        System.out.println("PASS: 10 verified same-sequence UUID jump policy checks");
    }
}
