package com.mila.agent;

/**
 * Rules for imported AutoClicker+ text groups.
 * Multi-item paste groups now use Mila's shared sequential cursor by default;
 * random paste remains available when the source explicitly requests it.
 */
final class ReferenceTextGroupPolicy {
    private ReferenceTextGroupPolicy() { }

    static boolean isSupported(int itemCount, boolean hasVariableItems, String sourceAction, boolean randomSelection) {
        if (itemCount < 1 || hasVariableItems || sourceAction == null) return false;
        boolean paste = "paste".equalsIgnoreCase(sourceAction);
        boolean copy = "copy".equalsIgnoreCase(sourceAction) || "clipboard".equalsIgnoreCase(sourceAction);
        if (!paste && !copy) return false;
        // Paste supports all saved items one at a time. Random mode changes item selection;
        // it does not change the one-item-per-action contract. Copy remains single-item only.
        return paste || itemCount == 1;
    }

    /** -1 is the existing runner's explicit random-item sentinel; otherwise use item zero. */
    static int selectionIndex(boolean randomSelection) {
        return randomSelection ? -1 : 0;
    }
}
