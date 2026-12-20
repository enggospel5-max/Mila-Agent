package com.mila.agent;

/** Host checks for accurate routing of action-builder visual previews. */
public final class ActionPreviewPolicyHostTest {
    private static void check(boolean actual, boolean expected, String message) {
        if (actual != expected) throw new AssertionError(message + ": " + actual);
    }

    public static void main(String[] args) {
        check(ActionPreviewPolicy.isRecognitionAction("if_button"), true, "button recognition");
        check(ActionPreviewPolicy.isRecognitionAction("tap_text"), true, "text tap recognition");
        check(ActionPreviewPolicy.isRecognitionAction("if_ocr_text"), true, "OCR recognition");
        check(ActionPreviewPolicy.isRecognitionAction("tap_image"), true, "image recognition");
        check(ActionPreviewPolicy.isRecognitionAction("if_color"), true, "color recognition");
        check(ActionPreviewPolicy.isRecognitionAction("if_node_enabled"), true, "accessibility-node recognition");
        check(ActionPreviewPolicy.isRecognitionAction("set_variable"), false, "variable operation is not screen recognition");
        check(ActionPreviewPolicy.isGestureAction("long_press"), true, "long press is a gesture");
        check(ActionPreviewPolicy.isGestureAction("multi_swipe"), true, "multi-swipe is a gesture");
        check(ActionPreviewPolicy.isGestureAction("area_click"), true, "area click is a gesture");
        check(ActionPreviewPolicy.isGestureAction("if_app"), false, "app-state condition is not a touch gesture");
        check(ActionPreviewPolicy.isAreaGesture("random_tap"), true, "random tap draws a selected area");
        check(ActionPreviewPolicy.isAreaGesture("area_click"), true, "area click draws a selected area");
        check(ActionPreviewPolicy.isAreaGesture("tap"), false, "point tap is not an area gesture");
        check(ActionPreviewPolicy.isRecognitionAction(null), false, "null action is not recognition");
        check(ActionPreviewPolicy.isGestureAction(null), false, "null action is not a gesture");
        System.out.println("PASS: 16 action preview classification checks");
    }
}
