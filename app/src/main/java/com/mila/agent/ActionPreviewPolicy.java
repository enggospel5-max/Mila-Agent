package com.mila.agent;

/** Classifies action types for a non-executing visual editor preview. */
final class ActionPreviewPolicy {
    private ActionPreviewPolicy() { }

    static boolean isRecognitionAction(String type) {
        if (type == null) return false;
        switch (type) {
            case "tap_text": case "tap_button": case "if_text": case "if_button":
            case "wait_text": case "wait_button": case "if_color": case "tap_color":
            case "if_image": case "tap_image": case "if_ocr_text": case "tap_ocr_text":
            case "online_recognition": case "focus_node": case "select_node":
            case "copy_node_text": case "if_node_checked": case "if_node_enabled":
            case "if_node_selected":
                return true;
            default:
                return false;
        }
    }

    static boolean isGestureAction(String type) {
        if (type == null) return false;
        switch (type) {
            case "tap": case "double_tap": case "multi_tap": case "long_press":
            case "swipe": case "multi_swipe": case "scroll": case "random_tap":
            case "repeat_click": case "area_click":
                return true;
            default:
                return false;
        }
    }

    static boolean isAreaGesture(String type) {
        return "random_tap".equals(type) || "area_click".equals(type);
    }
}
