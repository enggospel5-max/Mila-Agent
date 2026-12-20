package com.mila.agent;

/** Host-side checks for selection normalization, handle detection, movement and resizing. */
public final class ScreenAreaPolicyHostTest {
    private static int checks;
    private static void check(boolean condition, String message) {
        checks++;
        if (!condition) throw new AssertionError(message);
    }

    public static void main(String[] args) {
        ScreenAreaPolicy.Bounds reverse = ScreenAreaPolicy.normalize(90, 80, 10, 20, 100, 100, 8);
        check(reverse != null && reverse.left == 10 && reverse.top == 20
                && reverse.right == 90 && reverse.bottom == 80, "reverse drag normalizes bounds");
        ScreenAreaPolicy.Bounds edge = ScreenAreaPolicy.normalize(-20, -10, 120, 110, 100, 100, 8);
        check(edge != null && edge.left == 0 && edge.top == 0
                && edge.right == 100 && edge.bottom == 100, "new selection clamps to display");
        check(ScreenAreaPolicy.normalize(1, 1, 7, 30, 100, 100, 8) == null,
                "narrow selections are rejected");
        check(ScreenAreaPolicy.normalize(1, 1, 30, 30, 0, 100, 8) == null,
                "zero-width display is rejected");

        ScreenAreaPolicy.Bounds original = new ScreenAreaPolicy.Bounds(20, 30, 80, 90);
        check(ScreenAreaPolicy.hitHandle(original, 20, 30, 12) == ScreenAreaPolicy.HANDLE_NW,
                "north-west resize handle is detected");
        check(ScreenAreaPolicy.hitHandle(original, 50, 30, 12) == ScreenAreaPolicy.HANDLE_N,
                "north edge handle is detected");
        check(ScreenAreaPolicy.hitHandle(original, 80, 60, 12) == ScreenAreaPolicy.HANDLE_E,
                "east edge handle is detected");
        check(ScreenAreaPolicy.hitHandle(original, 50, 90, 12) == ScreenAreaPolicy.HANDLE_S,
                "south edge handle is detected");
        check(ScreenAreaPolicy.hitHandle(original, 20, 60, 12) == ScreenAreaPolicy.HANDLE_W,
                "west edge handle is detected");
        check(ScreenAreaPolicy.hitHandle(original, 5, 5, 5) == ScreenAreaPolicy.HANDLE_NONE,
                "distant touch is not treated as a handle");
        check(ScreenAreaPolicy.hitHandle(null, 20, 30, 12) == ScreenAreaPolicy.HANDLE_NONE,
                "missing selection has no handles");

        ScreenAreaPolicy.Bounds moved = ScreenAreaPolicy.translate(original, 15, -50, 100, 100);
        check(moved != null && moved.left == 35 && moved.top == 0
                && moved.right == 95 && moved.bottom == 60, "move preserves size and clamps to top edge");
        ScreenAreaPolicy.Bounds movedFar = ScreenAreaPolicy.translate(original, 200, 200, 100, 100);
        check(movedFar.left == 40 && movedFar.top == 40
                && movedFar.right == 100 && movedFar.bottom == 100, "move clamps to bottom-right edge");

        ScreenAreaPolicy.Bounds resized = ScreenAreaPolicy.resize(original, ScreenAreaPolicy.HANDLE_NW,
                5, 10, 100, 100, 8);
        check(resized.left == 5 && resized.top == 10 && resized.right == 80 && resized.bottom == 90,
                "corner handle resizes in both axes");
        ScreenAreaPolicy.Bounds east = ScreenAreaPolicy.resize(original, ScreenAreaPolicy.HANDLE_E,
                95, 60, 100, 100, 8);
        check(east.left == 20 && east.right == 95 && east.top == 30 && east.bottom == 90,
                "edge handle resizes only its axis");
        ScreenAreaPolicy.Bounds min = ScreenAreaPolicy.resize(original, ScreenAreaPolicy.HANDLE_NW,
                100, 100, 100, 100, 8);
        check(min.width() == 8 && min.height() == 8, "resize preserves minimum area size");
        ScreenAreaPolicy.Bounds bounded = ScreenAreaPolicy.resize(original, ScreenAreaPolicy.HANDLE_SE,
                500, 500, 100, 100, 8);
        check(bounded.right == 100 && bounded.bottom == 100, "resize clamps to display edges");
        check(ScreenAreaPolicy.resize(original, ScreenAreaPolicy.HANDLE_NONE, 1, 1, 100, 100, 8) == null,
                "invalid handle is rejected");

        System.out.println("PASS: " + checks + " screen-area selection policy checks");
    }
}
