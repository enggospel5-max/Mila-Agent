package com.mila.agent;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;

/**
 * Compatibility entry point for older shortcuts, task links and exported intents.
 * All user-visible Mila screens are rendered by MilaFlutterActivity.
 */
public final class MainActivity extends Activity {
    static final String ACTION_SHORTCUT = "com.mila.agent.RUN_SHORTCUT";
    static final String ACTION_OPEN_PANEL = "com.mila.agent.OPEN_PANEL";
    static final String ACTION_OPEN_SETTINGS = "com.mila.agent.OPEN_SETTINGS_FROM_FLOATING";
    static final String ACTION_OPEN_BUTTON_PICKER = "com.mila.agent.OPEN_BUTTON_PICKER_FROM_FLOATING";
    static final String ACTION_OPEN_IMAGE_RECOGNITION = "com.mila.agent.OPEN_IMAGE_RECOGNITION_FROM_FLOATING";
    static final String ACTION_OPEN_TEXT_RECOGNITION = "com.mila.agent.OPEN_TEXT_RECOGNITION_FROM_FLOATING";
    static final String ACTION_OPEN_COLOR_RECOGNITION = "com.mila.agent.OPEN_COLOR_RECOGNITION_FROM_FLOATING";
    static final String ACTION_EXTERNAL_RUN_TASK = "com.mila.agent.EXTERNAL_RUN_TASK";
    static final String ACTION_FLUTTER_ROUTE = "com.mila.agent.FLUTTER_ROUTE";
    static final String ACTION_PROMPT_INPUT = "com.mila.agent.PROMPT_INPUT";
    static final String ACTION_PROMPT_CHOICE = "com.mila.agent.PROMPT_CHOICE";
    static final String EXTRA_CHOICE_ITEMS = "choice_items";
    static final String EXTRA_PROMPT_TEXT = "prompt_text";
    static final String EXTRA_PROMPT_VARIABLE = "prompt_variable";
    static final String EXTRA_PROMPT_DEFAULT = "prompt_default";
    static final String EXTRA_PROMPT_TIMEOUT_SECONDS = "prompt_timeout_seconds";

    private LinearLayout root;
    private JSONArray draftSteps = new JSONArray();
    private JSONArray draftTriggers = new JSONArray();
    private final Set<String> selectedStepIds = new LinkedHashSet<>();
    private EditText taskName, repeat, folder, x1, y1, x2, y2, target, delay, duration, min, max, count,
            variableName, variableValue, color, tolerance, imageUri, width, height, x3, y3, x4, y4,
            actionGroup, successCheckVariable, successCheckValue, broadcastPackage, targetPackage, targetClass;
    private Spinner actionType;
    private LinearLayout stepsSummary;
    private TextView triggerSummaryView;
    private Spinner matchModeSelect, operatorSelect, failureModeSelect, valueTypeSelect;
    private EditText viewId, description, matchIndex, successSkip, failSkip, jumpTarget, successTarget, failTarget, retryCount, retryDelay, randomOffset, tapInterval, threshold, timeoutMs, pointsCsv, fingersCsv, notificationTitle, timerSeconds;
    private EditText choiceSourceVariable;
    private String editingId;
    private JSONObject pendingRunTask;
    private int pendingImageIndex = -1;
    private EditText pendingPickTarget, pendingPickViewId, pendingPickDescription, pendingPickPackage, pendingPickClass, pendingPickX, pendingPickY;
    private EditText pendingAreaLeft, pendingAreaTop, pendingAreaRight, pendingAreaBottom;
    private EditText pendingRecognitionLeft, pendingRecognitionTop, pendingRecognitionRight, pendingRecognitionBottom;
    private EditText recognitionRegionLeft, recognitionRegionTop, recognitionRegionRight, recognitionRegionBottom;
    private final android.content.BroadcastReceiver nodePickReceiver = new android.content.BroadcastReceiver() {
        @Override public void onReceive(android.content.Context context, Intent intent) {
            if (AutomationAccessibilityService.ACTION_AREA_PICKED.equals(intent.getAction())) {
                int left=intent.getIntExtra("area_left",0), top=intent.getIntExtra("area_top",0), right=intent.getIntExtra("area_right",left), bottom=intent.getIntExtra("area_bottom",top);
                if (pendingAreaLeft != null) pendingAreaLeft.setText(String.valueOf(left));
                if (pendingAreaTop != null) pendingAreaTop.setText(String.valueOf(top));
                if (pendingAreaRight != null) pendingAreaRight.setText(String.valueOf(right));
                if (pendingAreaBottom != null) pendingAreaBottom.setText(String.valueOf(bottom));
                if (pendingRecognitionLeft != null) pendingRecognitionLeft.setText(String.valueOf(left));
                if (pendingRecognitionTop != null) pendingRecognitionTop.setText(String.valueOf(top));
                if (pendingRecognitionRight != null) pendingRecognitionRight.setText(String.valueOf(right));
                if (pendingRecognitionBottom != null) pendingRecognitionBottom.setText(String.valueOf(bottom));
                pendingAreaLeft=pendingAreaTop=pendingAreaRight=pendingAreaBottom=null;
                pendingRecognitionLeft=pendingRecognitionTop=pendingRecognitionRight=pendingRecognitionBottom=null;
                toast("Screen region captured · review bounds before saving");
                return;
            }
            if (!AutomationAccessibilityService.ACTION_NODE_PICKED.equals(intent.getAction())) return;
            String label = intent.getStringExtra("node_label");
            String resourceId = intent.getStringExtra("node_view_id");
            String nodeDescription = intent.getStringExtra("node_description");
            String nodePackage = intent.getStringExtra("node_package");
            String nodeClass = intent.getStringExtra("node_class");
            int left = intent.getIntExtra("node_left", 0), top = intent.getIntExtra("node_top", 0);
            int right = intent.getIntExtra("node_right", left), bottom = intent.getIntExtra("node_bottom", top);
            if (pendingPickTarget != null) pendingPickTarget.setText(label == null ? "" : label);
            if (pendingPickViewId != null) pendingPickViewId.setText(resourceId == null ? "" : resourceId);
            if (pendingPickDescription != null) pendingPickDescription.setText(nodeDescription == null ? "" : nodeDescription);
            if (pendingPickPackage != null) pendingPickPackage.setText(nodePackage == null ? "" : nodePackage);
            if (pendingPickClass != null) pendingPickClass.setText(nodeClass == null ? "" : nodeClass);
            if (pendingPickX != null) pendingPickX.setText(String.valueOf((left + right) / 2));
            if (pendingPickY != null) pendingPickY.setText(String.valueOf((top + bottom) / 2));
            pendingPickTarget = pendingPickViewId = pendingPickDescription = pendingPickPackage = pendingPickClass = pendingPickX = pendingPickY = null;
            toast("Control selected · package, class, label, ID and bounds filled for review");
        }
    };
    private boolean exporting;
    private boolean pendingColorPicker;
    private boolean homeVisible;
    private CheckBox allowNetworkRequest;
    private CheckBox allowBroadcastAction;
    private CheckBox allowIntentUriAction;
    private CheckBox persistentVariableAction;
    private Spinner recognitionRepeatModeSelect, recognitionPrecisionSelect, recognitionScriptSelect, requestMethodSelect;
    private EditText recognitionRepeatCount, requestHeaders, statusVariableName, microtaskStepsJson;
    private EditText beforeDelay, matchedOffsetX, matchedOffsetY, followSuccess, followFailure, retryActionsJson;
    private CheckBox notificationSound, notificationVibrate, useVariableOptions;
    private CheckBox previewOnlyAction;
    private Spinner builtInVariableSelect;
    private Spinner counterOperationSelect, counterScopeSelect, counterUnitSelect;
    private EditText counterKey, counterAmountValue;
    private EditText branchGroupsJson, branchElseActionsJson;
    private EditText actionRepeatCount;
    private EditText promptTimeoutSeconds;

    private static final String[] ACTION_LABELS = {
            "Tap coordinates", "Double tap", "Multi-touch tap", "Long press", "Swipe", "Two-finger / multi-finger swipe",
            "Random tap in area", "Repeat clicks", "Scroll", "Wait", "Random wait", "Tap text",
            "Tap button (text / ID / description)", "If text exists", "If button exists", "If app is foreground",
            "If color matches", "Tap matching color area", "If image matches", "Tap matching image area",
            "If OCR text exists", "Tap OCR text area", "Wait for text", "Wait for button", "Set focused text", "Paste text", "Set clipboard",
            "Copy matched text", "Launch app", "Open URL", "Back", "Home", "Recent apps",
            "Set variable", "Set multiple variables (JSON)", "Scan all visible text into a variable", "Change number variable", "Edit text variable", "Generate random number variable", "If variable matches", "Run subtask", "Jump to step",
            "Loop start", "Loop end", "Break loop", "Continue loop", "Jump to action group", "Send broadcast to app", "Stop current subtask", "Interrupt subtask", "Loop jump", "Wait for user input", "Pause for manual resume", "Send notification", "Open system timer", "Stop automation",
            "Check current time window", "Check current app page", "Choose one option and store it", "Choose random item from list", "HTTPS request · GET / POST / PUT / DELETE (opt-in)", "Show popup message", "Paste text group item", "Paste all text group items", "Open app settings", "Lock screen", "Open notification shade", "Open quick settings", "Open power menu", "Toggle split screen", "Take screenshot",
            "Search web", "Read accessible page text into a variable", "Get text from input field number", "Set text in input field number", "Wait for app to become foreground", "Send sound / vibration reminder", "Wait for matching notification", "Microtask · run inline steps", "Wake screen (manual unlock still required)", "Wait until manually unlocked", "Online image recognition · HTTPS", "Open phone dialer · user confirms call", "Read built-in device/app value into a variable",
            "Focus matching UI element", "Clear focus from UI element", "Select matching UI element", "Copy matching UI element text",
            "Scroll matching container forward", "Scroll matching container backward", "Expand matching UI element", "Collapse matching UI element",
            "Show matching UI element on screen", "Set matching slider progress", "Long-click matching UI element",
            "Set text in matching UI field", "Set matching checkbox / radio state", "If matching element is checked",
            "If matching element is enabled", "If matching element is selected",
            "Execution Counter", "Task Counter", "Time Counter", "Conditional Branch Group · first matching rule",
            "Open Android Intent URI · explicit approval", "Preserved reference action · review required", "Area click · repeated random taps inside rectangle", "Open contacts"
    };
    private static final String[] ACTION_TYPES = {
            "tap", "double_tap", "multi_tap", "long_press", "swipe", "multi_swipe", "random_tap", "repeat_click", "scroll",
            "wait", "random_wait", "tap_text", "tap_button", "if_text", "if_button", "if_app", "if_color",
            "tap_color", "if_image", "tap_image", "if_ocr_text", "tap_ocr_text", "wait_text", "wait_button", "set_text", "paste_text",
            "set_clipboard", "copy_text", "launch_app", "open_url", "back", "home", "recents", "set_variable",
            "math_variable", "set_variables", "scan_text", "text_variable", "random_number", "if_variable", "run_subtask", "jump", "loop", "loop_end", "break_loop", "continue_loop", "jump_group", "send_broadcast", "stop_subtask", "interrupt_subtask", "loop_jump", "wait_input", "pause", "notification", "set_timer", "stop",
            "if_time", "if_page", "choice_dialog", "random_from_list", "request_get", "popup_message", "paste_text_group", "paste_text_group_all", "open_app_settings", "lock_screen", "notifications_panel", "quick_settings", "power_dialog", "split_screen", "take_screenshot",
            "search_web", "read_page_text", "get_input_text", "set_input_text_index", "wait_app", "reminder", "wait_notification", "microtask", "wake_screen", "wait_unlock", "online_recognition", "open_dialer", "device_variable", "focus_node", "clear_focus_node", "select_node", "copy_node_text",
            "scroll_node_forward", "scroll_node_backward", "expand_node", "collapse_node", "show_node", "set_node_progress",
            "long_click_node", "set_node_text", "set_node_checked", "if_node_checked", "if_node_enabled", "if_node_selected",
            "execution_counter", "task_counter", "time_counter", "conditional_branch_group", "intent_uri", "reference_unsupported", "area_click", "open_contacts"
    };

    static String[] flutterActionLabels() { return ACTION_LABELS.clone(); }
    static String[] flutterActionTypes() { return ACTION_TYPES.clone(); }

    static String actionLabelForType(String type) {
        if (type == null) return "Unknown action";
        for (int i = 0; i < ACTION_TYPES.length; i++) if (ACTION_TYPES[i].equals(type)) return ACTION_LABELS[i];
        return type.replace('_', ' ');
    }


    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        forwardToFlutter(getIntent());
    }

    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        forwardToFlutter(intent);
    }

    private void forwardToFlutter(Intent source) {
        Intent target = new Intent(this, MilaFlutterActivity.class);
        if (source != null) {
            target.setAction(source.getAction());
            if (source.getData() != null) target.setDataAndType(source.getData(), source.getType());
            else if (source.getType() != null) target.setType(source.getType());
            if (source.getExtras() != null) target.putExtras(new Bundle(source.getExtras()));
            if (source.getClipData() != null) target.setClipData(source.getClipData());
            target.addFlags(source.getFlags() & (Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION
                    | Intent.FLAG_GRANT_PREFIX_URI_PERMISSION));
        }
        target.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
        try {
            startActivity(target);
        } finally {
            finish();
        }
    }
}
