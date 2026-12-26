package com.mila.agent;

/** Exhaustive host regression for all action types exposed by the action builder. */
public final class ActionPreviewPolicyHostTest {
    private static final String[] ALL_ACTION_TYPES = {
            "tap",
            "double_tap",
            "multi_tap",
            "long_press",
            "swipe",
            "multi_swipe",
            "random_tap",
            "repeat_click",
            "scroll",
            "wait",
            "random_wait",
            "tap_text",
            "tap_button",
            "if_text",
            "if_button",
            "if_app",
            "if_color",
            "tap_color",
            "if_image",
            "tap_image",
            "if_ocr_text",
            "tap_ocr_text",
            "wait_text",
            "wait_button",
            "set_text",
            "paste_text",
            "set_clipboard",
            "copy_text",
            "launch_app",
            "open_url",
            "back",
            "home",
            "recents",
            "set_variable",
            "math_variable",
            "set_variables",
            "scan_text",
            "text_variable",
            "random_number",
            "if_variable",
            "run_subtask",
            "jump",
            "loop",
            "loop_end",
            "break_loop",
            "continue_loop",
            "jump_group",
            "send_broadcast",
            "stop_subtask",
            "interrupt_subtask",
            "loop_jump",
            "wait_input",
            "pause",
            "notification",
            "set_timer",
            "stop",
            "if_time",
            "if_page",
            "choice_dialog",
            "random_from_list",
            "request_get",
            "popup_message",
            "paste_text_group",
            "paste_text_group_all",
            "open_app_settings",
            "lock_screen",
            "notifications_panel",
            "quick_settings",
            "power_dialog",
            "split_screen",
            "take_screenshot",
            "search_web",
            "read_page_text",
            "get_input_text",
            "set_input_text_index",
            "wait_app",
            "reminder",
            "wait_notification",
            "microtask",
            "wake_screen",
            "wait_unlock",
            "online_recognition",
            "open_dialer",
            "device_variable",
            "focus_node",
            "clear_focus_node",
            "select_node",
            "copy_node_text",
            "scroll_node_forward",
            "scroll_node_backward",
            "expand_node",
            "collapse_node",
            "show_node",
            "set_node_progress",
            "long_click_node",
            "set_node_text",
            "set_node_checked",
            "if_node_checked",
            "if_node_enabled",
            "if_node_selected",
            "execution_counter",
            "task_counter",
            "time_counter",
            "conditional_branch_group",
            "intent_uri",
            "reference_unsupported",
            "area_click",
            "open_contacts"
    };

    private static void check(boolean actual, boolean expected, String message) {
        if (actual != expected) throw new AssertionError(message + ": " + actual);
    }

    public static void main(String[] args) {
        java.util.HashSet<String> unique = new java.util.HashSet<>();
        for (String type : ALL_ACTION_TYPES) {
            check(unique.add(type), true, "action catalog has a unique type: " + type);
            check(!"UNCLASSIFIED".equals(ActionPreviewPolicy.category(type)), true,
                    "action type has a preview category: " + type);
            check(!"Unclassified action".equals(ActionPreviewPolicy.categoryLabel(type)), true,
                    "action category has a display label: " + type);
        }
        check(ALL_ACTION_TYPES.length == 108, true, "preview policy covers the entire current action catalog");
        check(ActionPreviewPolicy.isRecognitionAction("if_button"), true, "button lookup uses screen region");
        check(ActionPreviewPolicy.isRecognitionAction("tap_ocr_text"), true, "OCR lookup uses screen region");
        check(ActionPreviewPolicy.isRecognitionAction("set_node_checked"), true, "node action uses accessibility target region");
        check(ActionPreviewPolicy.isNodeAction("set_node_checked"), true, "node operation is categorized as node action");
        check(ActionPreviewPolicy.isNodeAction("if_node_enabled"), true, "node condition is categorized as node action");
        check(ActionPreviewPolicy.isNodeAction("tap_button"), false, "button matching remains a distinct category");
        check(ActionPreviewPolicy.requiresScreenRegion("read_page_text"), true, "page text read shows accessible target area");
        check(ActionPreviewPolicy.isGestureAction("multi_swipe"), true, "multi-finger gestures retain gesture preview");
        check(ActionPreviewPolicy.isGestureAction("area_click"), true, "area click remains a gesture preview");
        check(ActionPreviewPolicy.isAreaGesture("random_tap"), true, "random tap renders area bounds");
        check(ActionPreviewPolicy.isAreaGesture("tap"), false, "point tap does not render area bounds");
        check("SYSTEM_CONTROL".equals(ActionPreviewPolicy.category("quick_settings")), true, "system controls have their own category");
        check("APPLICATION".equals(ActionPreviewPolicy.category("intent_uri")), true, "app launch/integration actions have their own category");
        check("LOGIC_FLOW".equals(ActionPreviewPolicy.category("conditional_branch_group")), true, "logic actions have their own category");
        check("VARIABLES".equals(ActionPreviewPolicy.category("set_variables")), true, "variable actions have their own category");
        check("TIMING".equals(ActionPreviewPolicy.category("random_wait")), true, "timing actions have their own category");
        check("NOTIFICATIONS".equals(ActionPreviewPolicy.category("wait_notification")), true, "notification actions have their own category");
        check("NETWORK".equals(ActionPreviewPolicy.category("request_get")), true, "network actions have their own category");
        check("REVIEW_REQUIRED".equals(ActionPreviewPolicy.category("reference_unsupported")), true, "unsupported imported records remain marked for review");
        check("UNCLASSIFIED".equals(ActionPreviewPolicy.category(null)), true, "null type remains unclassified");
        check("Accessibility node action".equals(ActionPreviewPolicy.categoryLabel("set_node_checked")), true, "node banner label is distinct");
        check("Text and accessibility matching".equals(ActionPreviewPolicy.categoryLabel("tap_button")), true, "button banner label is distinct");
        check("Image / color / OCR recognition".equals(ActionPreviewPolicy.categoryLabel("online_recognition")), true, "online visual-recognition banner label is distinct");
        check("Android system control".equals(ActionPreviewPolicy.categoryLabel("quick_settings")), true, "system-control banner label is distinct");
        System.out.println("PASS: exhaustive 108-action preview categorization and 25 behavior checks");
    }
}
