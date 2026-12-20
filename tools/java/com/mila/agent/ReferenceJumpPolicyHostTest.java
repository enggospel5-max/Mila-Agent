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
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "middle", -1) == 1,
                "a unique sibling UUID resolves to its local sequence position");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "last", 2) == 2,
                "UUID and explicit local index resolve when they agree");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "last", 1) == -1,
                "conflicting UUID and explicit index remain unresolved");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "", 0) == 0,
                "an explicit index resolves only inside a complete sibling sequence");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "", -1) == -1,
                "empty jump destinations remain unresolved");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "missing", -1) == -1,
                "unknown target UUIDs remain unresolved");
        check(ReferenceJumpPolicy.resolveTargetIndex(
                Arrays.asList(ref("first", 0), ref("gap", 2)), "gap", -1) == -1,
                "non-contiguous sibling indices are rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(
                Arrays.asList(ref("duplicate", 0), ref("duplicate", 1)), "duplicate", -1) == -1,
                "duplicate sibling UUIDs are rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(siblings, "first", 9) == -1,
                "out-of-range explicit target indices are rejected");
        check(ReferenceJumpPolicy.resolveTargetIndex(Collections.emptyList(), "first", -1) == -1,
                "missing sibling scope is rejected");
        System.out.println("PASS: 10 verified same-sequence jump target policy checks");
    }
}
