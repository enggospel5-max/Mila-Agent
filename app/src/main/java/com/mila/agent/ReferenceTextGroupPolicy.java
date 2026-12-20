package com.mila.agent;

/**
 * Evidence-bounded rules for imported AutoClicker+ text groups.
 * Multiple items are only executable when the source explicitly marks a paste group random.
 */
final class ReferenceTextGroupPolicy {
    private ReferenceTextGroupPolicy() { }

    static boolean isSupported(int itemCount, boolean hasVariableItems, String sourceAction, boolean randomSelection) {
        if (itemCount < 1 || hasVariableItems || sourceAction == null) return false;
        boolean paste = "paste".equalsIgnoreCase(sourceAction);
        boolean copy = "copy".equalsIgnoreCase(sourceAction) || "clipboard".equalsIgnoreCase(sourceAction);
        if (!paste && !copy) return false;
        // The runner has an explicit random-item path for paste_text_group. It has no proven
        // random clipboard operation, and non-random multi-item ordering is not in the fixture.
        return itemCount == 1 || (randomSelection && paste);
    }

    /** -1 is the existing runner's explicit random-item sentinel; otherwise use item zero. */
    static int selectionIndex(boolean randomSelection) {
        return randomSelection ? -1 : 0;
    }
}
