package com.mila.agent;

/** Exhaustive, non-executing preview classification for Mila's complete action catalog. */
final class ActionPreviewPolicy {
    private ActionPreviewPolicy() { }

    static String category(String type) {
        if (type == null) return "UNCLASSIFIED";
        switch (type) {
            case "tap":
            case "double_tap":
            case "multi_tap":
            case "long_press":
            case "swipe":
            case "multi_swipe":
            case "random_tap":
            case "repeat_click":
            case "scroll":
            case "area_click":
                return "GESTURE";
            case "if_color":
            case "tap_color":
            case "if_image":
            case "tap_image":
            case "if_ocr_text":
            case "tap_ocr_text":
            case "online_recognition":
                return "SCREEN_RECOGNITION";
            case "tap_text":
            case "tap_button":
            case "if_text":
            case "if_button":
            case "wait_text":
            case "wait_button":
            case "set_text":
            case "copy_text":
            case "scan_text":
            case "read_page_text":
            case "get_input_text":
            case "set_input_text_index":
                return "ACCESSIBILITY_MATCH";
            case "focus_node":
            case "clear_focus_node":
            case "select_node":
            case "copy_node_text":
            case "scroll_node_forward":
            case "scroll_node_backward":
            case "expand_node":
            case "collapse_node":
            case "show_node":
            case "set_node_progress":
            case "long_click_node":
            case "set_node_text":
            case "set_node_checked":
            case "if_node_checked":
            case "if_node_enabled":
            case "if_node_selected":
                return "ACCESSIBILITY_NODE";
            case "back":
            case "home":
            case "recents":
            case "open_app_settings":
            case "lock_screen":
            case "notifications_panel":
            case "quick_settings":
            case "power_dialog":
            case "split_screen":
            case "take_screenshot":
            case "wake_screen":
            case "open_dialer":
            case "open_contacts":
                return "SYSTEM_CONTROL";
            case "launch_app":
            case "open_url":
            case "wait_app":
            case "intent_uri":
                return "APPLICATION";
            case "if_app":
            case "if_time":
            case "if_page":
            case "if_variable":
            case "run_subtask":
            case "jump":
            case "loop":
            case "loop_end":
            case "break_loop":
            case "continue_loop":
            case "jump_group":
            case "stop_subtask":
            case "interrupt_subtask":
            case "loop_jump":
            case "microtask":
            case "conditional_branch_group":
                return "LOGIC_FLOW";
            case "set_variable":
            case "math_variable":
            case "set_variables":
            case "text_variable":
            case "random_number":
            case "device_variable":
            case "execution_counter":
            case "task_counter":
            case "time_counter":
                return "VARIABLES";
            case "paste_text":
            case "set_clipboard":
            case "paste_text_group":
            case "paste_text_group_all":
                return "TEXT_ENTRY";
            case "wait_input":
            case "choice_dialog":
            case "random_from_list":
            case "popup_message":
                return "USER_INTERACTION";
            case "wait":
            case "random_wait":
            case "pause":
            case "set_timer":
            case "wait_unlock":
                return "TIMING";
            case "notification":
            case "wait_notification":
            case "reminder":
                return "NOTIFICATIONS";
            case "send_broadcast":
            case "request_get":
            case "search_web":
                return "NETWORK";
            case "stop":
                return "TASK_CONTROL";
            case "reference_unsupported":
                return "REVIEW_REQUIRED";
            default:
                return "UNCLASSIFIED";
        }
    }

    static String categoryLabel(String type) {
        switch (category(type)) {
            case "GESTURE": return "Touch gesture";
            case "SCREEN_RECOGNITION": return "Image / color / OCR recognition";
            case "ACCESSIBILITY_MATCH": return "Text and accessibility matching";
            case "ACCESSIBILITY_NODE": return "Accessibility node action";
            case "SYSTEM_CONTROL": return "Android system control";
            case "APPLICATION": return "App and navigation action";
            case "LOGIC_FLOW": return "Automation logic and flow";
            case "VARIABLES": return "Variables and counters";
            case "TEXT_ENTRY": return "Text and clipboard";
            case "USER_INTERACTION": return "User interaction";
            case "TIMING": return "Wait and timing";
            case "NOTIFICATIONS": return "Notifications and reminders";
            case "NETWORK": return "Network and app integration";
            case "TASK_CONTROL": return "Automation control";
            case "REVIEW_REQUIRED": return "Reference action · review required";
            default: return "Unclassified action";
        }
    }

    static boolean isRecognitionAction(String type) {
        String category = category(type);
        return "SCREEN_RECOGNITION".equals(category)
                || "ACCESSIBILITY_MATCH".equals(category)
                || "ACCESSIBILITY_NODE".equals(category);
    }

    static boolean isNodeAction(String type) {
        return "ACCESSIBILITY_NODE".equals(category(type));
    }

    static boolean requiresScreenRegion(String type) {
        return isRecognitionAction(type);
    }

    static boolean isGestureAction(String type) {
        return "GESTURE".equals(category(type));
    }

    static boolean isAreaGesture(String type) {
        return "random_tap".equals(type) || "area_click".equals(type);
    }
}
