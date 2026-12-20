package com.mila.agent;

/** Host-side tests for the evidence-backed CMmBK click-type adapter. */
public final class ReferenceClickTypeMapperHostTest {
    private static void check(boolean condition, String message) {
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        check("tap".equals(ReferenceClickTypeMapper.map("click")),
                "reference click must map to a single tap");
        check("double_tap".equals(ReferenceClickTypeMapper.map("double")),
                "reference double must map to two taps");
        check("long_press".equals(ReferenceClickTypeMapper.map("longPress")),
                "reference longPress must map to a long press");
        check(ReferenceClickTypeMapper.map("random") == null,
                "random mode must not be guessed");
        check(ReferenceClickTypeMapper.map("unknown") == null,
                "unknown click types must stay unsupported");
        check(ReferenceClickTypeMapper.map(null) == null,
                "missing click type must stay unsupported");
        System.out.println("PASS: 6 evidence-backed reference click-type mapping checks");
    }
}
