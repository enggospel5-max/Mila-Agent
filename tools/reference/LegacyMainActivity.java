package com.mila.agent;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.DatePickerDialog;
import android.app.TimePickerDialog;
import android.content.Intent;
import android.content.ComponentName;
import android.content.pm.ShortcutInfo;
import android.content.pm.ShortcutManager;
import android.graphics.Color;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.media.projection.MediaProjectionManager;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.SystemClock;
import android.provider.Settings;
import android.app.WallpaperManager;
import android.view.Gravity;
import android.view.View;
import android.widget.ArrayAdapter;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.ListView;
import android.widget.ImageView;
import android.widget.ScrollView;
import android.widget.Spinner;
import android.widget.TextView;
import android.widget.Toast;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.InputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.nio.charset.StandardCharsets;
import java.util.Calendar;
import java.util.LinkedHashSet;
import java.util.Set;

/** Main local-first automation workspace. */
public class MainActivity extends Activity {
    private int BG = Color.rgb(247, 247, 252);
    private int INK = Color.rgb(31, 32, 51);
    private int MUTED = Color.rgb(111, 113, 137);
    private int PURPLE = Color.rgb(104, 96, 210);
    private int CARD = Color.WHITE;
    private MilaTheme.Palette palette;
    private static final int REQ_CAPTURE = 7101, REQ_EXPORT = 7102, REQ_IMPORT = 7103, REQ_IMAGE = 7104, REQ_CMMBK_IMPORT = 7105, REQ_WALLPAPER_IMAGE = 7106;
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
        applyThemePalette();
        setContentView(R.layout.activity_main);
        root = (LinearLayout) findViewById(R.id.main_root); root.setBackgroundColor(BG);
        TaskStore.performAutoBackup(this);
        android.content.IntentFilter pickFilter = new android.content.IntentFilter(AutomationAccessibilityService.ACTION_NODE_PICKED);
        pickFilter.addAction(AutomationAccessibilityService.ACTION_AREA_PICKED);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(nodePickReceiver, pickFilter, android.content.Context.RECEIVER_NOT_EXPORTED);
        else registerReceiver(nodePickReceiver, pickFilter);
        showHome();
        handleIncomingIntent(getIntent());
    }

    @Override protected void onDestroy() {
        try { unregisterReceiver(nodePickReceiver); } catch (Exception ignored) { }
        super.onDestroy();
    }

    @Override protected void onResume() {
        super.onResume();
        if (homeVisible && root != null) showHome();
    }

    @Override protected void onPause() {
        super.onPause();
    }

    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent); setIntent(intent); handleIncomingIntent(intent);
    }

    private void handleIncomingIntent(Intent intent) {
        if (intent == null) return;
        if (ACTION_SHORTCUT.equals(intent.getAction())) {
            String raw = intent.getStringExtra(AutomationAccessibilityService.EXTRA_TASK);
            // Base64 extras avoid shell/launcher quoting damage when a full JSON task is
            // delivered through Android's command-line intent tooling.
            if (raw == null) {
                String encoded = intent.getStringExtra("task_json_base64");
                if (encoded != null) try {
                    raw = new String(android.util.Base64.decode(encoded, android.util.Base64.DEFAULT), java.nio.charset.StandardCharsets.UTF_8);
                } catch (Exception ignored) { raw = null; }
            }
            if (raw != null) try { requestTaskRun(new JSONObject(raw)); } catch (Exception ignored) { }
        } else if (ACTION_OPEN_PANEL.equals(intent.getAction())) {
            showHome();
        } else if (ACTION_OPEN_SETTINGS.equals(intent.getAction())) {
            showSettings();
        } else if (ACTION_OPEN_BUTTON_PICKER.equals(intent.getAction())) {
            openFloatingButtonPicker();
        } else if (ACTION_OPEN_IMAGE_RECOGNITION.equals(intent.getAction())) {
            openFloatingImageRecognition();
        } else if (ACTION_OPEN_TEXT_RECOGNITION.equals(intent.getAction())) {
            openFloatingTextRecognition();
        } else if (ACTION_OPEN_COLOR_RECOGNITION.equals(intent.getAction())) {
            openFloatingColorRecognition();
        } else if (ACTION_PROMPT_INPUT.equals(intent.getAction())) {
            showInputPrompt(intent.getStringExtra(EXTRA_PROMPT_TEXT), intent.getStringExtra(EXTRA_PROMPT_VARIABLE),
                    intent.getStringExtra(EXTRA_PROMPT_DEFAULT), intent.getIntExtra(EXTRA_PROMPT_TIMEOUT_SECONDS, 30));
        } else if (ACTION_PROMPT_CHOICE.equals(intent.getAction())) {
            showChoicePrompt(intent.getStringExtra(EXTRA_PROMPT_TEXT), intent.getStringExtra(EXTRA_PROMPT_VARIABLE),
                    intent.getStringExtra(EXTRA_CHOICE_ITEMS), intent.getIntExtra(EXTRA_PROMPT_TIMEOUT_SECONDS, 30));
        } else if (ACTION_EXTERNAL_RUN_TASK.equals(intent.getAction())) {
            JSONObject task = TaskStore.task(this, intent.getStringExtra("task_id"));
            if (task != null && task.optBoolean("external_run_enabled", false)) requestTaskRun(task);
            else toast("External launch is not enabled for this automation");
        } else if (Intent.ACTION_VIEW.equals(intent.getAction()) && intent.getData() != null) {
            Uri data = intent.getData();
            if ("cmm".equalsIgnoreCase(data.getScheme()) && "action".equalsIgnoreCase(data.getHost())
                    && "/task".equals(data.getPath())) {
                String sourceKey = data.getQueryParameter("key");
                JSONObject task = TaskStore.taskByReferenceKey(this, sourceKey);
                if (task != null && task.optBoolean("external_run_enabled", false) && task.optBoolean("enabled", true)) requestTaskRun(task);
                else toast("This external task link is not enabled or its source task has not been imported");
            } else if (data.getLastPathSegment() != null && data.getLastPathSegment().toLowerCase(java.util.Locale.ROOT).endsWith(".cmmbk")) {
                previewCmmbkImport(data);
            }
        } else if (Intent.ACTION_SEND.equals(intent.getAction())) {
            String shared = intent.getStringExtra(Intent.EXTRA_TEXT);
            if (SecureTaskShare.isEncrypted(shared)) promptEncryptedImport(shared.trim());
            else if (shared != null && shared.trim().startsWith("{")) importSharedTask(shared);
        } else if (ACTION_FLUTTER_ROUTE.equals(intent.getAction())) {
            String route = intent.getStringExtra("flutter_route");
            if ("newAutomation".equals(route)) showBuilder(null);
            else if ("editAutomation".equals(route)) showBuilder(TaskStore.task(this, intent.getStringExtra("task_id")));
            else if ("automations".equals(route)) showAutomations();
            else if ("history".equals(route)) showHistory();
            else if ("settings".equals(route)) showSettings();
            else if ("variables".equals(route)) showVariables();
            else if ("textGroups".equals(route)) showTextGroups();
            else if ("recognitionLibrary".equals(route)) showAssetLibrary();
            else if ("foldersAndSchedules".equals(route)) showSchedulesAndFolders();
            else if ("dailyTasks".equals(route)) showDailyTasks();
            else if ("backup".equals(route)) showBackupTools();
            else if ("more".equals(route)) showMore();
            else if ("permissions".equals(route)) startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS));
            else showHome();
        }
    }

    private void promptEncryptedImport(String encrypted) {
        EditText password = new EditText(this); password.setSingleLine(true);
        password.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        new AlertDialog.Builder(this).setTitle("Unlock shared Mila task")
                .setMessage("Enter the password supplied by the sender. Mila does not store it.")
                .setView(password).setNegativeButton("Cancel", null)
                .setPositiveButton("Decrypt and review", (dialog, which) -> {
                    char[] secret = password.getText().toString().toCharArray();
                    try { importSharedTask(SecureTaskShare.decrypt(encrypted, secret)); }
                    catch (Exception failure) { toast("Incorrect password or damaged encrypted task"); }
                    finally { java.util.Arrays.fill(secret, '\0'); password.setText(""); }
                }).show();
    }

    private void shareEncryptedTask(JSONObject task) {
        LinearLayout form = new LinearLayout(this); form.setPadding(dp(18), dp(8), dp(18), dp(4)); form.setOrientation(LinearLayout.VERTICAL);
        EditText first = new EditText(this); first.setSingleLine(true); first.setHint("Password · at least 8 characters");
        first.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        EditText second = new EditText(this); second.setSingleLine(true); second.setHint("Confirm password");
        second.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        form.addView(first); form.addView(second);
        new AlertDialog.Builder(this).setTitle("Password-protect task")
                .setMessage("The recipient needs this password to import the task. Mila never stores it.")
                .setView(form).setNegativeButton("Cancel", null).setPositiveButton("Encrypt and share", (d, w) -> {
                    char[] a = first.getText().toString().toCharArray(), b = second.getText().toString().toCharArray();
                    try {
                        if (a.length < 8 || !java.util.Arrays.equals(a, b)) { toast("Passwords must match and contain at least 8 characters"); return; }
                        JSONObject export = buildTaskSharePackage(task);
                        String encrypted = SecureTaskShare.encrypt(export.toString(), a);
                        Intent share = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, encrypted);
                        startActivity(Intent.createChooser(share, "Share encrypted Mila task"));
                    } catch (Exception e) { toast("Could not encrypt this task"); }
                    finally { java.util.Arrays.fill(a, '\0'); java.util.Arrays.fill(b, '\0'); first.setText(""); second.setText(""); }
                }).show();
    }

    private JSONObject buildTaskSharePackage(JSONObject task) throws Exception {
        JSONArray sharedAssets = TaskStore.recognitionAssetsForTask(this, task);
        return new JSONObject().put("format", "mila-task").put("schema", 2).put("task", task)
                .put("recognition_assets", sharedAssets).put("asset_groups", TaskStore.assetGroupsForAssets(this, sharedAssets));
    }

    private void importSharedTask(String raw) {
        try {
            JSONObject data = new JSONObject(raw);
            if (!"mila-task".equals(data.optString("format"))) return;
            JSONObject task = data.optJSONObject("task");
            if (task == null || task.optJSONArray("steps") == null) return;
            JSONObject copy = TaskStore.sanitizeImportedTask(task);
            copy.put("id", "imported-" + System.currentTimeMillis());
            copy.put("name", copy.optString("name", "Imported automation") + " (imported)");
            int disabledEffects = countImportedExternalActions(copy.optJSONArray("steps"), 0)
                    + countImportedExternalActions(copy.optJSONArray("on_task_success_actions"), 0)
                    + countImportedExternalActions(copy.optJSONArray("on_task_failure_actions"), 0);
            new AlertDialog.Builder(this).setTitle("Review imported automation")
                    .setMessage("Mila will import this automation with schedules, notification/app triggers, remote requests, broadcasts and external launching disabled. " + disabledEffects + " network/broadcast actions need your review and manual re-approval in the editor. Recognition resources are merged into their groups without duplicating matching items.")
                    .setNegativeButton("Cancel", null).setPositiveButton("Import", (dialog, which) -> {
                        try {
                            int addedAssets = TaskStore.mergeSharedRecognitionAssets(this, data.optJSONArray("recognition_assets"), data.optJSONArray("asset_groups"));
                            TaskStore.saveTask(this, copy); showHome();
                            toast("Imported safely · " + addedAssets + " new recognition resource(s) added");
                        } catch (Exception mergeError) { toast("Could not import recognition resources"); }
                    }).show();
        } catch (Exception ignored) { toast("This shared file is not a Mila automation"); }
    }

    private int countImportedExternalActions(JSONArray steps, int depth) {
        if (steps == null || depth > 8) return 0;
        int total = 0;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i); if (step == null) continue;
            String type = step.optString("type", "");
            if ("request_get".equals(type) || "online_recognition".equals(type) || "send_broadcast".equals(type)) total++;
            total += countImportedExternalActions(step.optJSONArray("microtask_steps"), depth + 1);
            total += countImportedExternalActions(step.optJSONArray("retry_actions"), depth + 1);
            total += countImportedExternalActions(step.optJSONArray("on_success_actions"), depth + 1);
            total += countImportedExternalActions(step.optJSONArray("on_failure_actions"), depth + 1);
            total += countImportedExternalActions(step.optJSONArray("else_actions"), depth + 1);
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null && depth < 8) {
                for (int branchIndex = 0; branchIndex < branches.length(); branchIndex++) {
                    JSONObject branch = branches.optJSONObject(branchIndex);
                    if (branch != null) total += countImportedExternalActions(branch.optJSONArray("actions"), depth + 1);
                }
            }
        }
        return total;
    }

    private void showInputPrompt(String prompt, String variable, String initial, int timeoutSeconds) {
        EditText input = new EditText(this);
        input.setSingleLine(true);
        input.setText(PromptCountdownPolicy.inputFallback(initial));
        input.setSelection(input.getText().length());

        LinearLayout panel = new LinearLayout(this);
        panel.setOrientation(LinearLayout.VERTICAL);
        panel.setPadding(dp(8), dp(4), dp(8), dp(4));
        panel.addView(input, new LinearLayout.LayoutParams(-1, -2));
        TextView countdown = text("Auto continue in 30s", 12, MUTED, false);
        countdown.setPadding(0, dp(10), 0, 0);
        panel.addView(countdown, new LinearLayout.LayoutParams(-1, -2));

        AlertDialog dialog = new AlertDialog.Builder(this)
                .setTitle(prompt == null || prompt.isEmpty() ? "Mila needs input" : prompt)
                .setView(panel)
                .setCancelable(false)
                .setPositiveButton("Continue", (d, w) -> sendInputResult(variable, input.getText().toString()))
                .setNegativeButton("Use default", (d, w) -> sendInputResult(variable, PromptCountdownPolicy.inputFallback(initial)))
                .create();
        dialog.show();
        startPromptCountdown(dialog, countdown, timeoutSeconds,
                () -> sendInputResult(variable, PromptCountdownPolicy.inputFallback(initial)));
    }

    private void showChoicePrompt(String prompt, String variable, String rawChoices, int timeoutSeconds) {
        try {
            JSONArray choices = new JSONArray(rawChoices == null ? "[]" : rawChoices);
            String[] labels = new String[choices.length()];
            for (int i = 0; i < choices.length(); i++) labels[i] = choices.optString(i, "");
            if (labels.length == 0) { sendInputResult(variable, ""); return; }

            LinearLayout panel = new LinearLayout(this);
            panel.setOrientation(LinearLayout.VERTICAL);
            panel.setPadding(dp(8), dp(4), dp(8), dp(4));
            TextView countdown = text("Auto choose first option in 30s", 12, MUTED, false);
            countdown.setPadding(0, dp(4), 0, dp(10));
            panel.addView(countdown, new LinearLayout.LayoutParams(-1, -2));

            ListView list = new ListView(this);
            list.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_list_item_1, labels));
            int listHeight = Math.min(dp(320), Math.max(dp(140), getResources().getDisplayMetrics().heightPixels / 2));
            panel.addView(list, new LinearLayout.LayoutParams(-1, listHeight));

            AlertDialog dialog = new AlertDialog.Builder(this)
                    .setTitle(prompt == null || prompt.isEmpty() ? "Choose an option" : prompt)
                    .setView(panel)
                    .setCancelable(false)
                    .create();
            list.setOnItemClickListener((parent, view, position, id) -> {
                if (position < 0 || position >= labels.length) return;
                sendInputResult(variable, labels[position]);
                dialog.dismiss();
            });
            dialog.show();
            startPromptCountdown(dialog, countdown, timeoutSeconds,
                    () -> sendInputResult(variable, PromptCountdownPolicy.choiceFallback(labels)));
        } catch (Exception e) { sendInputResult(variable, ""); }
    }

    private void startPromptCountdown(AlertDialog dialog, TextView countdown, int requestedSeconds, Runnable onTimeout) {
        int seconds = PromptCountdownPolicy.normalizeSeconds(requestedSeconds);
        if (seconds <= 0) {
            if (countdown != null) countdown.setText("No automatic timeout · waiting for your input");
            return;
        }
        final Handler timer = new Handler(getMainLooper());
        final long deadline = SystemClock.elapsedRealtime() + seconds * 1000L;
        final Runnable[] tick = new Runnable[1];
        tick[0] = () -> {
            if (!dialog.isShowing()) return;
            long remainingMs = Math.max(0L, deadline - SystemClock.elapsedRealtime());
            int remaining = (int) Math.ceil(remainingMs / 1000.0d);
            if (countdown != null) countdown.setText("Auto continue in " + remaining + "s");
            if (remainingMs <= 0L) {
                timer.removeCallbacks(tick[0]);
                dialog.dismiss();
                onTimeout.run();
            } else {
                timer.postDelayed(tick[0], 250L);
            }
        };
        dialog.setOnDismissListener(d -> timer.removeCallbacks(tick[0]));
        tick[0].run();
    }

    private void sendInputResult(String variable, String value) {
        Intent result = new Intent(AutomationAccessibilityService.ACTION_INPUT_RESULT).setPackage(getPackageName())
                .putExtra(AutomationAccessibilityService.EXTRA_INPUT_VARIABLE, variable == null ? "user_input" : variable)
                .putExtra(AutomationAccessibilityService.EXTRA_INPUT_VALUE, value == null ? "" : value);
        sendBroadcast(result);
    }

    private void applyThemePalette() {
        palette = MilaTheme.load(this);
        BG = palette.background; INK = palette.ink; MUTED = palette.muted;
        PURPLE = palette.accent; CARD = palette.card;
        getWindow().setStatusBarColor(BG); getWindow().setNavigationBarColor(BG);
        int flags = palette.dark ? 0 : (View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        getWindow().getDecorView().setSystemUiVisibility(flags);
        if (root != null) root.setBackgroundColor(BG);
    }

    private void base(String section) {
        homeVisible = false;
        root.removeAllViews();
        TextView brand = text("mila", 27, INK, true);
        brand.setLetterSpacing(-0.04f);
        TextView sub = text(section, 10, MUTED, true);
        LinearLayout top = new LinearLayout(this);
        top.setGravity(Gravity.CENTER_VERTICAL);
        top.setPadding(dp(20), dp(15), dp(20), dp(14));
        top.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout labels = new LinearLayout(this);
        labels.setOrientation(LinearLayout.VERTICAL);
        labels.addView(brand);
        if (section != null && !section.trim().isEmpty()) labels.addView(sub);
        top.addView(labels, new LinearLayout.LayoutParams(0, -2, 1));
        ImageView logo = new ImageView(this);
        logo.setImageResource(R.drawable.ic_mila_brand);
        logo.setScaleType(android.widget.ImageView.ScaleType.CENTER_INSIDE);
        top.addView(logo, new LinearLayout.LayoutParams(dp(42), dp(42)));
        root.addView(top);
        View divider = new View(this);
        divider.setBackgroundColor(palette.border);
        root.addView(divider, new LinearLayout.LayoutParams(-1, dp(1)));
    }

    private ScrollView page() {
        ScrollView scroll = new ScrollView(this); scroll.setFillViewport(true);
        LinearLayout content = new LinearLayout(this); content.setOrientation(LinearLayout.VERTICAL); content.setPadding(dp(18), dp(18), dp(18), dp(28));
        scroll.addView(content); root.addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1)); scroll.setTag(content); return scroll;
    }
    private LinearLayout content(ScrollView s) { return (LinearLayout) s.getTag(); }

    private void showHome() {
        base("HOME");
        homeVisible = true;
        LinearLayout c = content(page());

        LinearLayout actionsCard = card(c);
        actionsCard.setPadding(dp(12), dp(12), dp(12), dp(12));
        LinearLayout actionRow = new LinearLayout(this);
        actionRow.setOrientation(LinearLayout.HORIZONTAL);
        Button record = smallButton("Record", true);
        Button create = smallButton("New automation", false);
        actionRow.addView(record, new LinearLayout.LayoutParams(0, dp(48), 1f));
        LinearLayout.LayoutParams createParams = new LinearLayout.LayoutParams(0, dp(48), 1f);
        createParams.leftMargin = dp(8);
        actionRow.addView(create, createParams);
        actionsCard.addView(actionRow);
        record.setOnClickListener(v -> {
            if (!requireService()) return;
            sendService(AutomationAccessibilityService.ACTION_RECORD_START, null);
            toast("Recording started");
        });
        create.setOnClickListener(v -> showBuilder(null));

        Button floating = smallButton("Floating controls", false);
        actionsCard.addView(floating, new LinearLayout.LayoutParams(-1, dp(42)));
        floating.setOnClickListener(v -> {
            if (!requireService()) return;
            sendService(AutomationAccessibilityService.ACTION_TOGGLE_OVERLAY, null);
        });

        if (!isAccessibilityEnabled()) {
            LinearLayout access = card(c);
            access.setPadding(dp(14), dp(12), dp(14), dp(12));
            addText(access, "Allow Mila automation access", 14, INK, true, 0, 0, 0, 8);
            Button enable = smallButton("Enable", true);
            access.addView(enable);
            enable.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
        }

        JSONArray allTasks = TaskStore.tasks(this);
        java.util.ArrayList<JSONObject> orderedTasks = orderedAutomationTasks();
        TextView heading = text("Your automations", 19, INK, true);
        heading.setPadding(dp(2), dp(10), 0, dp(8));
        LinearLayout headingRow = new LinearLayout(this);
        headingRow.setGravity(Gravity.CENTER_VERTICAL);
        headingRow.addView(heading, new LinearLayout.LayoutParams(0, -2, 1f));
        Button seeAll = navButton("See all");
        headingRow.addView(seeAll, new LinearLayout.LayoutParams(-2, dp(38)));
        seeAll.setOnClickListener(v -> showAutomations());
        c.addView(headingRow);

        if (orderedTasks.isEmpty()) {
            LinearLayout empty = card(c);
            empty.setPadding(dp(16), dp(16), dp(16), dp(16));
            addText(empty, "No automations yet", 16, INK, true, 0, 0, 0, 6);
            Button first = button("Create automation", true);
            empty.addView(first);
            first.setOnClickListener(v -> showBuilder(null));
        } else {
            int shown = Math.min(4, orderedTasks.size());
            for (int i = 0; i < shown; i++) addTaskCard(c, orderedTasks.get(i));
            if (orderedTasks.size() > shown) {
                Button all = smallButton("View all " + orderedTasks.size() + " automations", false);
                c.addView(all);
                all.setOnClickListener(v -> showAutomations());
            }
        }

        int pendingCount = TaskScheduler.pendingCount(this);
        if (pendingCount > 0) {
            Button pending = smallButton("Continue " + pendingCount + " queued automation(s)", false);
            c.addView(pending);
            pending.setOnClickListener(v -> {
                if (!requireService()) return;
                TaskScheduler.runPendingAfterUnlock(this);
                showHome();
            });
        }
        addBottomNav();
    }

    private java.util.ArrayList<JSONObject> orderedAutomationTasks() {
        JSONArray tasks = TaskStore.tasks(this);
        java.util.ArrayList<JSONObject> ordered = new java.util.ArrayList<>();
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.optJSONObject(i);
            if (task != null) ordered.add(task);
        }
        String mode = TaskStore.taskSortMode(this);
        if ("name".equals(mode)) {
            java.util.Collections.sort(ordered, (a, b) -> a.optString("name").compareToIgnoreCase(b.optString("name")));
        } else if ("priority".equals(mode)) {
            java.util.Collections.sort(ordered, (a, b) -> {
                int p = Integer.compare(b.optInt("priority", 0), a.optInt("priority", 0));
                return p != 0 ? p : Long.compare(a.optLong("order", 0), b.optLong("order", 0));
            });
        } else if ("favorites".equals(mode)) {
            java.util.Collections.sort(ordered, (a, b) -> {
                int favorite = Boolean.compare(b.optBoolean("favorite", false), a.optBoolean("favorite", false));
                return favorite != 0 ? favorite : Long.compare(a.optLong("order", 0), b.optLong("order", 0));
            });
        } else {
            java.util.Collections.sort(ordered, (a, b) -> Long.compare(a.optLong("order", 0), b.optLong("order", 0)));
        }
        return ordered;
    }

    private void showAutomations() {
        base("AUTOMATIONS");
        LinearLayout c = content(page());
        Button create = button("New automation", true);
        c.addView(create);
        create.setOnClickListener(v -> showBuilder(null));

        Spinner sort = new Spinner(this);
        String[] modes = {"Custom order", "Name A–Z", "Priority", "Favorites first"};
        sort.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, modes));
        String saved = TaskStore.taskSortMode(this);
        sort.setSelection("name".equals(saved) ? 1 : ("priority".equals(saved) ? 2 : ("favorites".equals(saved) ? 3 : 0)));
        c.addView(sort, new LinearLayout.LayoutParams(-1, dp(44)));
        sort.setOnItemSelectedListener(new android.widget.AdapterView.OnItemSelectedListener() {
            private int previous = -1;
            @Override public void onItemSelected(android.widget.AdapterView<?> parent, View view, int position, long id) {
                if (previous == -1) { previous = position; return; }
                if (previous != position) {
                    previous = position;
                    TaskStore.setTaskSortMode(MainActivity.this, position == 1 ? "name" :
                            (position == 2 ? "priority" : (position == 3 ? "favorites" : "order")));
                    showAutomations();
                }
            }
            @Override public void onNothingSelected(android.widget.AdapterView<?> parent) { }
        });

        java.util.ArrayList<JSONObject> tasks = orderedAutomationTasks();
        if (tasks.isEmpty()) {
            LinearLayout empty = card(c);
            addText(empty, "Your automations will appear here", 15, INK, true, 0, 0, 0, 5);
            addText(empty, "Create a task or record actions on your screen", 12, MUTED, false, 0, 0, 0, 0);
        } else {
            for (JSONObject task : tasks) addTaskCard(c, task);
        }
        addBottomNav();
    }

    private void showMore() {
        base("MORE");
        LinearLayout c = content(page());
        addText(c, "Tools", 18, INK, true, 2, 0, 0, 8);
        addHubRow(c, "Variables", "Text groups", this::showVariables, this::showTextGroups);
        addHubRow(c, "Recognition library", "Folders and schedules", this::showAssetLibrary, this::showSchedulesAndFolders);
        addHubRow(c, "Daily checklist", "Backup and import", this::showDailyTasks, this::showBackupTools);
        addHubRow(c, "Settings", "Run history", this::showSettings, this::showHistory);
        Button record = smallButton("Record actions", true);
        c.addView(record);
        record.setOnClickListener(v -> {
            if (!requireService()) return;
            sendService(AutomationAccessibilityService.ACTION_RECORD_START, null);
            toast("Recording started");
        });
        addBottomNav();
    }

    private void addHubRow(LinearLayout parent, String first, String second, Runnable firstAction, Runnable secondAction) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        Button a = smallButton(first, false);
        Button b = smallButton(second, false);
        row.addView(a, new LinearLayout.LayoutParams(0, dp(48), 1f));
        LinearLayout.LayoutParams bp = new LinearLayout.LayoutParams(0, dp(48), 1f);
        bp.leftMargin = dp(8);
        row.addView(b, bp);
        LinearLayout.LayoutParams rp = new LinearLayout.LayoutParams(-1, -2);
        rp.bottomMargin = dp(8);
        parent.addView(row, rp);
        a.setOnClickListener(v -> firstAction.run());
        b.setOnClickListener(v -> secondAction.run());
    }

    private String formatTrackedTime(long millis) {
        long seconds = Math.max(0L, millis / 1000L);
        long days = seconds / 86400L; seconds %= 86400L;
        long hours = seconds / 3600L; seconds %= 3600L;
        long minutes = seconds / 60L; seconds %= 60L;
        if (days > 0) return days + "d " + hours + "h";
        if (hours > 0) return hours + "h " + minutes + "m";
        if (minutes > 0) return minutes + "m " + seconds + "s";
        return seconds + "s";
    }

    private LinearLayout statusRow(String title, String detail, boolean good) {
        LinearLayout row = new LinearLayout(this); row.setOrientation(LinearLayout.VERTICAL); row.setPadding(0, dp(4), 0, dp(7));
        addText(row, title, 13, INK, true, 0, 0, 0, 2); addText(row, detail, 12, good ? Color.rgb(37, 133, 99) : MUTED, false, 0, 0, 0, 0); return row;
    }

    private void addToolButton(LinearLayout parent, String title, String detail, Runnable action) {
        Button b = smallButton(title + "  ·  " + detail, false); b.setGravity(Gravity.CENTER_VERTICAL | Gravity.START); parent.addView(b); b.setOnClickListener(v -> action.run());
    }

    private void addBottomNav() {
        LinearLayout nav = new LinearLayout(this);
        nav.setPadding(dp(8), dp(7), dp(8), dp(9));
        nav.setGravity(Gravity.CENTER);
        nav.setBackgroundColor(CARD);
        Button home = navButton("Home");
        Button tasks = navButton("Tasks");
        Button history = navButton("History");
        Button more = navButton("More");
        nav.addView(home, new LinearLayout.LayoutParams(0, dp(44), 1));
        nav.addView(tasks, new LinearLayout.LayoutParams(0, dp(44), 1));
        nav.addView(history, new LinearLayout.LayoutParams(0, dp(44), 1));
        nav.addView(more, new LinearLayout.LayoutParams(0, dp(44), 1));
        home.setOnClickListener(v -> showHome());
        tasks.setOnClickListener(v -> showAutomations());
        history.setOnClickListener(v -> showHistory());
        more.setOnClickListener(v -> showMore());
        root.addView(nav);
    }

    private void addTaskCard(LinearLayout parent, JSONObject task) {
        LinearLayout box = card(parent);
        box.setPadding(dp(14), dp(12), dp(14), dp(12));
        String name = task.optString("name", "Untitled automation");
        JSONArray steps = task.optJSONArray("steps");
        int count = steps == null ? 0 : steps.length();
        TextView title = text((task.optBoolean("favorite", false) ? "★  " : "") + name, 16, INK, true);
        title.setMaxLines(1);
        title.setEllipsize(android.text.TextUtils.TruncateAt.END);
        box.addView(title);
        String folderName = task.optString("folder", "").trim();
        String summary = count + (count == 1 ? " step" : " steps");
        if (!folderName.isEmpty()) summary += "  ·  " + folderName;
        addText(box, summary, 11, MUTED, false, 0, 3, 0, 9);

        if (!task.optBoolean("enabled", true)) {
            addText(box, "Disabled", 10, MUTED, true, 0, 0, 0, 6);
        }
        if ("cmmbk".equals(task.optString("reference_format"))) {
            int unsupported = 0;
            if (steps != null) for (int i = 0; i < steps.length(); i++) {
                JSONObject action = steps.optJSONObject(i);
                if (action != null && "reference_unsupported".equals(action.optString("type"))) unsupported++;
            }
            if (unsupported > 0 || !task.optBoolean("enabled", true))
                addText(box, "Imported task · review required", 10, Color.rgb(165, 100, 32), true, 0, 0, 0, 7);
        }

        LinearLayout actions = new LinearLayout(this);
        actions.setOrientation(LinearLayout.HORIZONTAL);
        Button run = smallButton("Run", true);
        Button edit = smallButton("Edit", false);
        Button more = smallButton("•••", false);
        actions.addView(run, new LinearLayout.LayoutParams(0, dp(40), 1.25f));
        LinearLayout.LayoutParams editParams = new LinearLayout.LayoutParams(0, dp(40), 1f);
        editParams.leftMargin = dp(7);
        actions.addView(edit, editParams);
        LinearLayout.LayoutParams moreParams = new LinearLayout.LayoutParams(dp(48), dp(40));
        moreParams.leftMargin = dp(7);
        actions.addView(more, moreParams);
        box.addView(actions);

        run.setEnabled(task.optBoolean("enabled", true));
        if (!task.optBoolean("enabled", true)) run.setText("Off");
        run.setOnClickListener(v -> requestTaskRun(task));
        edit.setOnClickListener(v -> showBuilder(task));
        more.setOnClickListener(v -> {
            java.util.ArrayList<String> menu = new java.util.ArrayList<>(java.util.Arrays.asList(
                    task.optBoolean("favorite", false) ? "Remove favorite" : "Add favorite",
                    task.optBoolean("enabled", true) ? "Disable automation" : "Enable automation",
                    task.optBoolean("external_run_enabled", false) ? "Disable external app launch" : "Allow external app launch",
                    "Duplicate", "Share task JSON", "Create home-screen shortcut", "Delete", "Share password-protected task"));
            final int sourceDataIndex = "cmmbk".equals(task.optString("reference_format")) ? menu.size() : -1;
            if (sourceDataIndex >= 0) menu.add("Review preserved AutoClicker source data");
            new AlertDialog.Builder(this).setTitle(name).setItems(menu.toArray(new String[0]), (d, which) -> {
                if (which == 0) { try { task.put("favorite", !task.optBoolean("favorite", false)); TaskStore.saveTask(this, task); showHome(); } catch (Exception ignored) { } }
                else if (which == 1) { try { boolean enabled = !task.optBoolean("enabled", true); task.put("enabled", enabled); TaskStore.saveTask(this, task); if (enabled) TaskScheduler.refresh(this, task); else TaskScheduler.cancelTask(this, task.optString("id")); showHome(); } catch (Exception ignored) { } }
                else if (which == 2) { try { task.put("external_run_enabled", !task.optBoolean("external_run_enabled", false)); TaskStore.saveTask(this, task); toast(task.optBoolean("external_run_enabled") ? "External launch enabled" : "External launch disabled"); showHome(); } catch (Exception ignored) { } }
                else if (which == 3) duplicateTask(task);
                else if (which == 4) shareTask(task);
                else if (which == 5) pinTaskShortcut(task);
                else if (which == 6) confirmDeleteTask(task);
                else if (which == 7) shareEncryptedTask(task);
                else if (which == sourceDataIndex && sourceDataIndex >= 0) showReferenceSourceData(task);
            }).show();
        });
    }

    private void showReferenceSourceData(JSONObject task) {
        if (task == null || !"cmmbk".equals(task.optString("reference_format"))) return;
        JSONObject source = new JSONObject();
        try {
            source.put("source_task", task.optJSONObject("reference_source_task"));
            source.put("source_stop_info", task.opt("reference_stop_info"));
            source.put("source_schedule", task.optJSONObject("reference_schedule"));
            source.put("source_display", task.optJSONObject("reference_display"));
            source.put("source_variables", task.optJSONArray("reference_source_variables"));
            source.put("source_folder_tasks", task.optJSONArray("reference_source_folder_tasks"));
            source.put("archive_manifest", task.optJSONArray("reference_archive_manifest"));
            source.put("import_state", task.optString("reference_import_state", "review_required"));
        } catch (Exception ignored) { }
        TextView contents = new TextView(this);
        String sourceText;
        try { sourceText = source.toString(2); }
        catch (org.json.JSONException ignored) { sourceText = source.toString(); }
        contents.setText(sourceText);
        contents.setTextColor(INK);
        contents.setTextSize(11);
        contents.setTypeface(android.graphics.Typeface.MONOSPACE);
        contents.setTextIsSelectable(true);
        contents.setPadding(dp(14), dp(10), dp(14), dp(10));
        android.widget.ScrollView scroll = new android.widget.ScrollView(this);
        scroll.setFillViewport(false);
        scroll.addView(contents);
        new AlertDialog.Builder(this)
                .setTitle("Preserved AutoClicker source data")
                .setMessage("Original stopInfo, schedules, variables, folders and archive records are preserved for inspection. Unknown stop/countdown semantics are not inferred or executed automatically.")
                .setView(scroll)
                .setPositiveButton("Close", null)
                .show();
    }

    private void confirmDeleteTask(JSONObject task) {
        String id = task.optString("id", "");
        JSONArray dependents = TaskStore.tasksReferencing(this, id);
        StringBuilder message = new StringBuilder("Delete ").append(task.optString("name", "this automation")).append("?");
        if (dependents.length() > 0) {
            message.append("\n\nThe following automations call it as a subtask and may stop working:");
            for (int i = 0; i < dependents.length(); i++) {
                JSONObject dependent = dependents.optJSONObject(i);
                if (dependent != null) message.append("\n• ").append(dependent.optString("name", "Untitled"));
            }
        }
        new AlertDialog.Builder(this).setTitle("Delete automation?").setMessage(message.toString())
                .setNegativeButton("Keep", null).setPositiveButton("Delete anyway", (dialog, which) -> {
                    TaskScheduler.cancelTask(this, id); TaskStore.deleteTask(this, id); showHome();
                }).show();
    }

    private void shareTask(JSONObject task) {
        try {
            JSONObject export = buildTaskSharePackage(task);
            Intent share = new Intent(Intent.ACTION_SEND).setType("application/json").putExtra(Intent.EXTRA_TEXT, export.toString(2));
            startActivity(Intent.createChooser(share, "Share Mila automation"));
        } catch (Exception e) { toast("Could not prepare task export"); }
    }

    private void duplicateTask(JSONObject task) {
        try {
            JSONObject copy = new JSONObject(task.toString()); copy.put("id", "task-" + System.currentTimeMillis()); copy.put("name", task.optString("name") + " copy"); copy.put("created_at", System.currentTimeMillis());
            TaskStore.saveTask(this, copy); TaskScheduler.refresh(this, copy); toast("Automation duplicated"); showHome();
        } catch (Exception ignored) { toast("Could not duplicate task"); }
    }

    private void showBuilder(JSONObject existing) {
        base(existing == null ? "new automation" : "edit automation"); LinearLayout c = content(page());
        editingId = existing == null ? "task-" + System.currentTimeMillis() : existing.optString("id");
        draftSteps = existing == null ? new JSONArray() : existing.optJSONArray("steps"); if (draftSteps == null) draftSteps = new JSONArray();
        selectedStepIds.clear();
        draftTriggers = existing == null ? new JSONArray() : existing.optJSONArray("triggers"); if (draftTriggers == null) draftTriggers = new JSONArray();
        taskName = field(c, "Automation name", existing == null ? "My automation" : existing.optString("name"));
        LinearLayout taskOptions = collapsibleSection(c, "Task settings", false);
        repeat = field(taskOptions, "Repeat count", String.valueOf(existing == null ? 1 : existing.optInt("repeat", 1)));
        folder = field(taskOptions, "Folder (optional)", existing == null ? "" : existing.optString("folder", ""));
        EditText priority = field(taskOptions, "Priority", String.valueOf(existing == null ? 0 : existing.optInt("priority", 0)));
        EditText maxRuntimeSeconds = field(taskOptions, "Maximum run time in seconds (0 = unlimited)", String.valueOf(existing == null ? TaskStore.defaultTaskMaxRuntimeSeconds(this) : existing.optInt("max_runtime_seconds", 0)));
        EditText maxActionExecutions = field(taskOptions, "Maximum action attempts (0 = unlimited)", String.valueOf(existing == null ? TaskStore.defaultTaskMaxActionExecutions(this) : existing.optInt("max_action_executions", 0)));
        Spinner taskIcon = new Spinner(this); String[] taskIcons = {"●", "★", "⚡", "◉", "↗", "◷", "✉", "◎", "◆", "♥"};
        taskIcon.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, taskIcons));
        if (existing != null) for (int i = 0; i < taskIcons.length; i++) if (taskIcons[i].equals(existing.optString("icon", "●"))) taskIcon.setSelection(i);

        addText(taskOptions, "Task icon", 12, MUTED, false, 0, 2, 0, 0); taskOptions.addView(taskIcon);
        Button fav = smallButton(existing != null && existing.optBoolean("favorite", false) ? "★ Favorite" : "☆ Add to favorites", false); taskOptions.addView(fav);
        final boolean[] favorite = {existing != null && existing.optBoolean("favorite", false)};
        fav.setOnClickListener(v -> { favorite[0] = !favorite[0]; fav.setText(favorite[0] ? "★ Favorite" : "☆ Add to favorites"); });
        CheckBox retainVariables = new CheckBox(this); retainVariables.setText("Keep variable values after this task ends");
        retainVariables.setTextColor(INK); retainVariables.setTextSize(13); retainVariables.setChecked(existing == null || existing.optBoolean("retain_variables", true));
        taskOptions.addView(retainVariables);
        CheckBox resetTemporary = new CheckBox(this); resetTemporary.setText("Delete temporary variables after this task ends");
        resetTemporary.setTextColor(INK); resetTemporary.setTextSize(13); resetTemporary.setChecked(existing != null && existing.optBoolean("reset_temporary_variables", false)); taskOptions.addView(resetTemporary);
        CheckBox dailyRequired = new CheckBox(this); dailyRequired.setText("Require this automation to run once each day");
        dailyRequired.setTextColor(INK); dailyRequired.setTextSize(13); dailyRequired.setChecked(existing != null && existing.optBoolean("daily_required", false)); taskOptions.addView(dailyRequired);
        CheckBox stopAfterSuccess = new CheckBox(this); stopAfterSuccess.setText("Stop repeating after the first successful cycle");
        stopAfterSuccess.setTextColor(INK); stopAfterSuccess.setTextSize(13); stopAfterSuccess.setChecked(existing != null && existing.optBoolean("stop_after_success", false)); taskOptions.addView(stopAfterSuccess);
        CheckBox notifyResult = new CheckBox(this); notifyResult.setText("Notify after completion or failure");
        notifyResult.setTextColor(INK); notifyResult.setTextSize(13); notifyResult.setChecked(existing == null || existing.optBoolean("notify_result", true)); taskOptions.addView(notifyResult);
        CheckBox saveResultScreenshot = new CheckBox(this); saveResultScreenshot.setText("Save a local screenshot when this run ends (requires active screen capture)");
        saveResultScreenshot.setTextColor(INK); saveResultScreenshot.setTextSize(13);
        saveResultScreenshot.setChecked(existing != null && existing.optBoolean("save_result_screenshot", false)); taskOptions.addView(saveResultScreenshot);
        EditText taskSuccessActions = addFollowupComposer(taskOptions, "Run actions when this automation succeeds", existing == null || existing.optJSONArray("on_task_success_actions") == null ? "[]" : existing.optJSONArray("on_task_success_actions").toString());
        EditText taskFailureActions = addFollowupComposer(taskOptions, "Run actions when this automation fails its success check", existing == null || existing.optJSONArray("on_task_failure_actions") == null ? "[]" : existing.optJSONArray("on_task_failure_actions").toString());
        Spinner successCheckType = new Spinner(this); String[] checkTypes = {"variable", "page_text", "foreground_app"};
        successCheckType.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, checkTypes));
        if (existing != null) for (int i=0;i<checkTypes.length;i++) if (checkTypes[i].equals(existing.optString("success_check_type", "variable"))) successCheckType.setSelection(i);
        taskOptions.addView(successCheckType);
        successCheckVariable = field(taskOptions, "Task success check · variable name or optional", existing == null ? "" : existing.optString("success_check_var", ""));
        successCheckValue = field(taskOptions, "Task success check · expected value / text / app package", existing == null ? "true" : existing.optString("success_check_value", "true"));
        Spinner successCheckOperator = new Spinner(this);
        String[] successOperators = {"equals", "not_equals", "contains", "not_contains", "greater", "less", "greater_equal", "less_equal"};
        successCheckOperator.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, successOperators));
        if (existing != null) for (int i = 0; i < successOperators.length; i++) if (successOperators[i].equals(existing.optString("success_check_operator", "equals"))) successCheckOperator.setSelection(i);
        taskOptions.addView(successCheckOperator);
        taskOptions.setTag(successCheckOperator);

        LinearLayout editor = card(c); addText(editor, "Actions", 16, INK, true, 0, 0, 0, 8);
        actionType = new Spinner(this); actionType.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, ACTION_LABELS)); editor.addView(actionType, new LinearLayout.LayoutParams(-1, dp(48)));
        LinearLayout basics = collapsibleSection(editor, "Action target and timing", true);
        LinearLayout coordinates = collapsibleSection(editor, "Coordinates and gesture paths", false);
        LinearLayout variablesSection = collapsibleSection(editor, "Variables and text values", false);
        LinearLayout countersSection = collapsibleSection(editor, "Execution / task / time counters", false);
        LinearLayout recognitionSection = collapsibleSection(editor, "Image, color and OCR recognition", false);
        LinearLayout elementSection = collapsibleSection(editor, "Button and accessibility matching", false);
        LinearLayout logicSection = collapsibleSection(editor, "Conditions, branches and retries", false);
        LinearLayout followupSection = collapsibleSection(editor, "Follow-up and inline sequences", false);
        LinearLayout integrationSection = collapsibleSection(editor, "App, notification and network integrations", false);
        x1 = field(coordinates, "X / region left / first finger X", "540"); y1 = field(coordinates, "Y / region top / first finger Y", "960");
        x2 = field(coordinates, "End X / region width / tap area right", "700"); y2 = field(coordinates, "End Y / region height / tap area bottom", "1200");
        x3 = field(coordinates, "Second finger start X (multi-swipe)", "650"); y3 = field(coordinates, "Second finger start Y", "960");
        x4 = field(coordinates, "Second finger end X", "750"); y4 = field(coordinates, "Second finger end Y", "500");
        target = field(basics, "Text / package / URL / message / task ID", "");
        actionGroup = field(basics, "Action group name (optional)", "Main");
        broadcastPackage = field(integrationSection, "Broadcast target package (optional)", "");
        duration = field(basics, "Duration / wait milliseconds", String.valueOf(TaskStore.defaultSwipeDurationMs(this))); delay = field(basics, "Delay after action milliseconds", String.valueOf(TaskStore.defaultActionDelayMs(this)));
        beforeDelay = field(basics, "Delay before action milliseconds", "0");
        matchedOffsetX = field(coordinates, "Tap X offset from matched recognition point", "0");
        matchedOffsetY = field(coordinates, "Tap Y offset from matched recognition point", "0");
        min = field(basics, "Minimum milliseconds / interval minimum", String.valueOf(TaskStore.defaultRandomWaitMinMs(this))); max = field(basics, "Maximum milliseconds", String.valueOf(TaskStore.defaultRandomWaitMaxMs(this))); count = field(basics, "Repeat click / loop count", String.valueOf(TaskStore.defaultRepeatClickCount(this)));
        variableName = field(variablesSection, "Variable name", "counter"); variableValue = field(variablesSection, "Variable value / math amount / notification body keyword", "1");
        builtInVariableSelect = new Spinner(this);
        builtInVariableSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{
                "current_app", "current_app_name", "screen_package", "screen_class", "button_text", "clipboard", "date", "time", "weekday", "hour", "minute", "day", "month", "year", "now", "device_model", "android_version", "screen_width", "screen_height", "screen_density", "battery_percent", "timezone", "orientation", "is_charging", "battery_status", "battery_temperature", "battery_plugged", "wifi_enabled", "network_connected", "network_transport", "airplane_mode", "screen_interactive"
        }));
        variablesSection.addView(builtInVariableSelect);
        Button editVariableBatch = smallButton("Edit multiple variable assignments", false);
        variablesSection.addView(editVariableBatch);
        editVariableBatch.setOnClickListener(v -> showVariableBatchEditor(variableValue, actionType, variableName));
        Button editChoiceOptions = smallButton("Edit choice / random-list options", false);
        variablesSection.addView(editChoiceOptions);
        editChoiceOptions.setOnClickListener(v -> showChoiceOptionsEditor(variableValue, actionType));
        choiceSourceVariable = field(variablesSection, "Choice options source variable (optional)", "");
        addText(variablesSection, "Use the batch editor for set_variables. Use the options editor for choice_dialog or random_from_list. The named options variable is separate from the output variable.", 11, MUTED, false, 0, 3, 0, 6);

        addText(countersSection, "Counter action tools", 14, INK, true, 0, 10, 0, 4);
        addText(countersSection, "Execution Counter counts each time its step is reached. Task Counter records automation starts (the default key is runs). Time Counter is a stopwatch. Each tool supports count/read/increment/decrement/add/subtract/set/reset/start/pause/resume/stop.", 12, MUTED, false, 0, 0, 0, 6);
        counterKey = field(countersSection, "Counter key · actions with the same key share state", "main");
        counterAmountValue = field(countersSection, "Counter amount / set value", "1");
        counterOperationSelect = new Spinner(this);
        counterOperationSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item,
                new String[]{"count", "read", "increment", "decrement", "add", "subtract", "set", "reset", "start", "pause", "resume", "stop"}));
        countersSection.addView(counterOperationSelect, new LinearLayout.LayoutParams(-1, dp(46)));
        counterScopeSelect = new Spinner(this);
        counterScopeSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item,
                new String[]{"This automation", "Global"}));
        countersSection.addView(counterScopeSelect, new LinearLayout.LayoutParams(-1, dp(46)));
        counterUnitSelect = new Spinner(this);
        counterUnitSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item,
                new String[]{"milliseconds", "seconds", "minutes", "hours"}));
        countersSection.addView(counterUnitSelect, new LinearLayout.LayoutParams(-1, dp(46)));
        actionType.setOnItemSelectedListener(new android.widget.AdapterView.OnItemSelectedListener() {
            @Override public void onNothingSelected(android.widget.AdapterView<?> parent) { }
            @Override public void onItemSelected(android.widget.AdapterView<?> parent, View view, int position, long id) {
                if (position < 0 || position >= ACTION_TYPES.length) return;
                String selectedType = ACTION_TYPES[position];
                if ("intent_uri".equals(selectedType) && allowIntentUriAction != null) allowIntentUriAction.setChecked(false);
                boolean counterAction = selectedType.endsWith("_counter");
                boolean recognitionAction = selectedType.contains("image") || selectedType.contains("color") || selectedType.contains("ocr") || selectedType.contains("recognition");
                boolean elementAction = selectedType.contains("button") || selectedType.contains("text") || selectedType.contains("node");
                boolean variableAction = selectedType.contains("variable") || selectedType.equals("scan_text") || selectedType.equals("device_variable");
                boolean logicAction = selectedType.startsWith("if_") || selectedType.contains("loop") || selectedType.contains("jump") || selectedType.contains("subtask") || "conditional_branch_group".equals(selectedType);
                boolean coordinateAction = selectedType.contains("tap") || selectedType.contains("swipe") || selectedType.equals("scroll") || selectedType.equals("multi_tap") || selectedType.equals("random_tap") || selectedType.equals("area_click");
                for (LinearLayout section : new LinearLayout[]{coordinates, variablesSection, countersSection, recognitionSection, elementSection, logicSection, followupSection, integrationSection}) setSectionExpanded(section, false);
                setSectionExpanded(basics, true);
                if (counterAction) setSectionExpanded(countersSection, true);
                if (recognitionAction) setSectionExpanded(recognitionSection, true);
                if (elementAction) setSectionExpanded(elementSection, true);
                if (variableAction) setSectionExpanded(variablesSection, true);
                if (logicAction) setSectionExpanded(logicSection, true);
                if (coordinateAction) setSectionExpanded(coordinates, true);
                if ("microtask".equals(selectedType)) setSectionExpanded(followupSection, true);
                if (selectedType.contains("app") || selectedType.contains("notification") || selectedType.contains("request") || selectedType.contains("broadcast") || "intent_uri".equals(selectedType)) setSectionExpanded(integrationSection, true);
                if ("execution_counter".equals(selectedType)) {
                    counterKey.setText("main"); counterOperationSelect.setSelection(0); counterScopeSelect.setSelection(0);
                } else if ("task_counter".equals(selectedType)) {
                    counterKey.setText("runs"); counterOperationSelect.setSelection(1); counterScopeSelect.setSelection(0);
                } else if ("time_counter".equals(selectedType)) {
                    counterKey.setText("stopwatch"); counterOperationSelect.setSelection(8); counterScopeSelect.setSelection(0); counterUnitSelect.setSelection(1);
                }
            }
        });
        previewOnlyAction = new CheckBox(this);
        previewOnlyAction.setText("Preview only · show this action but do not execute it");
        previewOnlyAction.setTextColor(INK); previewOnlyAction.setTextSize(12); basics.addView(previewOnlyAction);
        persistentVariableAction = new CheckBox(this); persistentVariableAction.setText("Store values written by this action as persistent variables"); persistentVariableAction.setTextColor(INK); persistentVariableAction.setTextSize(12); persistentVariableAction.setChecked(true); variablesSection.addView(persistentVariableAction);
        color = field(recognitionSection, "Expected color (example #FFCC00)", "#FFFFFF"); tolerance = field(recognitionSection, "Color tolerance 0–255", "30");
        Button pickScreenColor = smallButton("Pick color from current screen", false); recognitionSection.addView(pickScreenColor);
        pickScreenColor.setOnClickListener(v -> beginScreenColorPick());
        width = field(recognitionSection, "Region width", "120"); height = field(recognitionSection, "Region height", "120");
        recognitionRegionLeft = field(recognitionSection, "Recognition region left", "0");
        recognitionRegionTop = field(recognitionSection, "Recognition region top", "0");
        recognitionRegionRight = field(recognitionSection, "Recognition region right", "0");
        recognitionRegionBottom = field(recognitionSection, "Recognition region bottom", "0");
        Button pickRecognitionArea = smallButton("Select recognition area on screen", false); recognitionSection.addView(pickRecognitionArea);
        pickRecognitionArea.setOnClickListener(v -> beginScreenAreaPick("Select visual recognition area", null, null, null, null, recognitionRegionLeft, recognitionRegionTop, recognitionRegionRight, recognitionRegionBottom));
        imageUri = field(recognitionSection, "Image template URI (choose image below)", "");
        threshold = field(recognitionSection, "Image match threshold 0.0–1.0", "0.88");
        recognitionPrecisionSelect = new Spinner(this); recognitionPrecisionSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"balanced", "fast", "accurate"})); recognitionSection.addView(recognitionPrecisionSelect);
        recognitionScriptSelect = new Spinner(this); recognitionScriptSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"latin", "chinese", "devanagari", "japanese", "korean"})); recognitionSection.addView(recognitionScriptSelect);
        recognitionRepeatModeSelect = new Spinner(this); recognitionRepeatModeSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"once", "until_success", "repeat_all_any", "repeat_all_every"})); recognitionSection.addView(recognitionRepeatModeSelect);
        recognitionRepeatCount = field(recognitionSection, "Repeated recognition checks (1–50)", "3");
        timeoutMs = field(recognitionSection, "Wait-for-text timeout milliseconds", "10000");
        viewId = field(elementSection, "Button resource ID (optional)", "");
        description = field(elementSection, "Content description (optional)", "");
        targetPackage = field(elementSection, "Target app package (optional)", "");
        targetClass = field(elementSection, "Target widget class (optional)", "");
        matchIndex = field(elementSection, "Matching item priority (0 = first matching item)", "0");
        Button pickButton = smallButton("Pick button/control from screen", false); elementSection.addView(pickButton);
        pickButton.setOnClickListener(v -> beginAccessibilityPick(false, target, viewId, description, targetPackage, targetClass, x1, y1));
        Button pickInput = smallButton("Pick input field from screen", false); elementSection.addView(pickInput);
        pickInput.setOnClickListener(v -> beginAccessibilityPick(true, target, viewId, description, targetPackage, targetClass, x1, y1));
        Button pickTapArea = smallButton("Select tap area on screen", false); coordinates.addView(pickTapArea);
        pickTapArea.setOnClickListener(v -> beginScreenAreaPick("Select tap area", x1, y1, x2, y2, null, null, null, null));
        pointsCsv = field(coordinates, "Multi-touch points x,y;x,y;... (optional)", "");
        fingersCsv = field(coordinates, "Multi-finger paths x,y>x,y|x,y>x,y (optional)", "");
        randomOffset = field(coordinates, "Random tap offset in pixels", String.valueOf(TaskStore.defaultRandomOffsetPx(this)));
        tapInterval = field(basics, "Repeated tap interval milliseconds", "90");
        actionRepeatCount = field(basics, "Action repeat count (1–100)", "1");
        promptTimeoutSeconds = field(basics, "Manual input / choice auto-continue seconds (0 disables, max 600)", "30");
        notificationTitle = field(integrationSection, "Notification title (for notification action)", "Mila automation");
        timerSeconds = field(integrationSection, "System timer seconds", "60");
        jumpTarget = field(logicSection, "Jump destination step number (0-based)", "");
        successTarget = field(logicSection, "Conditional jump destination on success (optional)", "");
        failTarget = field(logicSection, "Conditional jump destination on failure (optional)", "");
        successSkip = field(logicSection, "Conditional: steps to skip on success", "0");
        failSkip = field(logicSection, "Conditional: steps to skip on failure", "1");
        retryCount = field(logicSection, "Failure retry count", "1");
        retryDelay = field(logicSection, "Failure retry delay milliseconds", "700");
        addText(followupSection, "Follow-up actions are configured visually and saved with this action. Use retry steps before another attempt, success steps after a match, and failure steps when matching fails.", 11, MUTED, false, 0, 0, 0, 5);
        retryActionsJson = addFollowupComposer(followupSection, "Actions before retry", "[]");
        microtaskStepsJson = addFollowupComposer(followupSection, "Microtask inline sequence", "[]");
        followSuccess = addFollowupComposer(followupSection, "Actions after success", "[]");
        followFailure = addFollowupComposer(followupSection, "Actions after failure", "[]");
        matchModeSelect = new Spinner(this); matchModeSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"contains", "equals", "starts_with", "ends_with"})); elementSection.addView(matchModeSelect);
        operatorSelect = new Spinner(this); operatorSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"equals", "not_equals", "contains", "not_contains", "greater", "less", "greater_equal", "less_equal", "add", "subtract", "multiply", "divide", "set", "append", "prepend", "uppercase", "lowercase", "trim", "length"})); variablesSection.addView(operatorSelect);
        valueTypeSelect = new Spinner(this); valueTypeSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"string", "number", "boolean"})); variablesSection.addView(valueTypeSelect);
        failureModeSelect = new Spinner(this); failureModeSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"continue", "stop", "jump", "retry"})); logicSection.addView(failureModeSelect);
        Button chooseSubtask = smallButton("Choose a saved subtask", false); logicSection.addView(chooseSubtask);
        chooseSubtask.setOnClickListener(v -> chooseSubtask());
        Button chooseVariable = smallButton("Select a saved variable", false); variablesSection.addView(chooseVariable); chooseVariable.setOnClickListener(v -> chooseVariableForAction());
        Button chooseApp = smallButton("Choose installed app", false); integrationSection.addView(chooseApp); chooseApp.setOnClickListener(v -> chooseInstalledApp());
        addText(coordinates, "For multi-touch taps use x,y;x,y;... For multi-finger swipes use x,y>x,y|x,y>x,y. Leave these blank to use the two coordinate fields above.", 11, MUTED, false, 0, 2, 0, 8);
        addText(logicSection, "Condition and failure settings apply to recognition, matching, variables and retryable actions. Step indexes start at 0. Use Loop start + Loop end, then Break / Continue for loop control.", 11, MUTED, false, 0, 2, 0, 8);
        addText(integrationSection, "Send broadcast uses the target field as the intent action, optional package as the destination, and Variable value as a JSON extras object. External launch is disabled per task until you enable it in More.", 11, MUTED, false, 0, 2, 0, 8);
        Button chooseImage = smallButton("Choose image template", false); recognitionSection.addView(chooseImage); chooseImage.setOnClickListener(v -> { pendingImageIndex = -2; Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE); startActivityForResult(pick, REQ_IMAGE); });
        Button chooseResource = smallButton("Use saved recognition resource", false); recognitionSection.addView(chooseResource); chooseResource.setOnClickListener(v -> chooseRecognitionResource());
        Button saveResource = smallButton("Save current recognition input as resource", false); recognitionSection.addView(saveResource); saveResource.setOnClickListener(v -> saveCurrentRecognitionResource());
        Button chooseTextGroup = smallButton("Choose saved text group", false); variablesSection.addView(chooseTextGroup); chooseTextGroup.setOnClickListener(v -> chooseTextGroupForAction());
        requestMethodSelect = new Spinner(this); requestMethodSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"GET", "POST", "PUT", "DELETE"})); integrationSection.addView(requestMethodSelect);
        requestHeaders = multiLineField(integrationSection, "Optional HTTPS request headers · JSON object", "{}", 2);
        statusVariableName = field(integrationSection, "Optional variable for HTTP response status code", "http_status");
        allowNetworkRequest = new CheckBox(this); allowNetworkRequest.setText("I explicitly allow this action to send an HTTPS request or upload a screenshot"); allowNetworkRequest.setTextColor(INK); allowNetworkRequest.setTextSize(12); integrationSection.addView(allowNetworkRequest);
        allowBroadcastAction = new CheckBox(this); allowBroadcastAction.setText("I explicitly allow this action to send a broadcast to another app"); allowBroadcastAction.setTextColor(INK); allowBroadcastAction.setTextSize(12); integrationSection.addView(allowBroadcastAction);
        allowIntentUriAction = new CheckBox(this); allowIntentUriAction.setText("I reviewed this Android Intent URI and allow it to open its specified activity"); allowIntentUriAction.setTextColor(INK); allowIntentUriAction.setTextSize(12); integrationSection.addView(allowIntentUriAction);
        addText(integrationSection, "Intent URI actions can open external application screens. They remain disabled unless you explicitly approve the exact URI in the action editor. Broadcasts and arbitrary service launches are not accepted through this action.", 11, MUTED, false, 0, 2, 0, 8);
        addText(integrationSection, "HTTPS request: target is the URL; Variable value is the body for POST/PUT/DELETE; optional headers are a JSON object. Responses are limited to 512 KB and redirects are disabled.", 11, MUTED, false, 0, 2, 0, 8);
        useVariableOptions = new CheckBox(this); useVariableOptions.setText("Choice / random list: read saved options from the named variable"); useVariableOptions.setTextColor(INK); useVariableOptions.setTextSize(12); variablesSection.addView(useVariableOptions);
        notificationSound = new CheckBox(this); notificationSound.setText("Play notification sound for reminder"); notificationSound.setTextColor(INK); notificationSound.setTextSize(12); integrationSection.addView(notificationSound);
        notificationVibrate = new CheckBox(this); notificationVibrate.setText("Vibrate for reminder"); notificationVibrate.setTextColor(INK); notificationVibrate.setTextSize(12); integrationSection.addView(notificationVibrate);
        addText(integrationSection, "For Check current time window: target = HH:mm-HH:mm, value = weekday numbers 1=Sun to 7=Sat. For Check current app page: target = package name, description = optional activity class. Choice/random-list values are JSON arrays. Network GET is disabled unless the checkbox is selected.", 11, MUTED, false, 0, 2, 0, 8);
        addText(recognitionSection, "Recognition repeat modes: once checks once; until_success polls until a match or timeout; repeat_all_any succeeds if any attempt matches; repeat_all_every succeeds only if every attempt matches. Image precision trades speed for finer sampling. Input-field actions use Match index to select the nth editable control. Variable option lists can feed choice and random selection.", 11, MUTED, false, 0, 2, 0, 8);
        addText(followupSection, "Microtask runs the embedded JSON steps inline. Wake screen only wakes the display; wait-unlocked pauses until you unlock the device yourself. Online recognition uploads the current screen only when the per-action network consent checkbox is enabled and an HTTPS endpoint is configured in Settings.", 11, MUTED, false, 0, 2, 0, 8);
        CheckBox saveFailureScreenshot = new CheckBox(this); saveFailureScreenshot.setText("Save a screenshot if this action fails (when capture is active)"); saveFailureScreenshot.setTextColor(INK); saveFailureScreenshot.setTextSize(12); saveFailureScreenshot.setChecked(TaskStore.failureScreenshotDefault(this)); logicSection.addView(saveFailureScreenshot);
        branchGroupsJson = addConditionalBranchesComposer(logicSection, "Conditional branches · first matching rule wins", "[]");
        branchElseActionsJson = addFollowupComposer(logicSection, "When no branch matches", "[]");
        Button previewAction = smallButton("Preview selected action", false); basics.addView(previewAction);
        previewAction.setOnClickListener(v -> previewCurrentAction());
        Button add = button("Add action", true); basics.addView(add);
        add.setOnClickListener(v -> addDraftStep(saveFailureScreenshot.isChecked()));

        LinearLayout stepsCard = card(c); addText(stepsCard, "Sequence", 16, INK, true, 0, 0, 0, 6);
        LinearLayout batchTools = collapsibleSection(stepsCard, "Batch edit", false);
        EditText batchDelay = field(batchTools, "Set delay on all actions (milliseconds)", String.valueOf(TaskStore.defaultActionDelayMs(this)));
        Button applyDelay = smallButton("Apply delay to every action", false); batchTools.addView(applyDelay);
        applyDelay.setOnClickListener(v -> { int value = clamp(number(batchDelay, TaskStore.defaultActionDelayMs(this)), 0, 60000); for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step != null) try { step.put("delay_ms", value); } catch (Exception ignored) { } } updateStepSummary(); toast("Updated delays for all actions"); });
        EditText batchDuration = field(stepsCard, "Set duration for selected actions (milliseconds)", String.valueOf(TaskStore.defaultSwipeDurationMs(this)));
        Button selectAll = smallButton("Select all actions", false); stepsCard.addView(selectAll);
        selectAll.setOnClickListener(v -> { selectedStepIds.clear(); for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step != null) selectedStepIds.add(ensureStepId(step, i)); } updateStepSummary(); });
        Button clearSelection = smallButton("Clear action selection", false); stepsCard.addView(clearSelection);
        clearSelection.setOnClickListener(v -> { selectedStepIds.clear(); updateStepSummary(); });
        Button applySelectedDelay = smallButton("Apply delay to selected actions", false); stepsCard.addView(applySelectedDelay);
        applySelectedDelay.setOnClickListener(v -> applyBatchStepValue("delay_ms", clamp(number(batchDelay, TaskStore.defaultActionDelayMs(this)), 0, 60000)));
        Button applySelectedDuration = smallButton("Apply duration to selected actions", false); stepsCard.addView(applySelectedDuration);
        applySelectedDuration.setEnabled(TaskStore.batchDurationEditingEnabled(this));
        applySelectedDuration.setAlpha(TaskStore.batchDurationEditingEnabled(this) ? 1f : 0.45f);
        applySelectedDuration.setOnClickListener(v -> {
            if (!TaskStore.batchDurationEditingEnabled(this)) { toast("Batch duration editing is disabled in Settings"); return; }
            applyBatchStepValue("duration_ms", clamp(number(batchDuration, TaskStore.defaultSwipeDurationMs(this)), 0, 600000));
        });
        Button batchButtonRecognition = smallButton("Batch edit button recognition", false); stepsCard.addView(batchButtonRecognition);
        batchButtonRecognition.setOnClickListener(v -> showBatchButtonRecognitionEditor());
        Button batchImageRecognition = smallButton("Batch edit image / color recognition", false); stepsCard.addView(batchImageRecognition);
        batchImageRecognition.setOnClickListener(v -> showBatchImageRecognitionEditor());
        Button deleteSelected = smallButton("Delete selected actions", false); stepsCard.addView(deleteSelected);
        deleteSelected.setOnClickListener(v -> {
            if (selectedStepIds.isEmpty()) { toast("Select at least one action"); return; }
            new AlertDialog.Builder(this).setTitle("Delete selected actions?")
                    .setMessage("This removes " + selectedStepIds.size() + " selected action(s) from this draft.")
                    .setNegativeButton("Cancel", null).setPositiveButton("Delete", (d, w) -> deleteSelectedSteps()).show();
        });
        Button importActions = smallButton("Import actions from other automations", false); stepsCard.addView(importActions);
        importActions.setOnClickListener(v -> chooseActionsToImport());
        Button clearGroups = smallButton("Remove all action group labels", false); stepsCard.addView(clearGroups);
        clearGroups.setOnClickListener(v -> { for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step != null) step.remove("group_name"); } updateStepSummary(); });
        EditText batchGroup = field(stepsCard, "Action group name", "Main");
        Button applyGroup = smallButton("Apply group to every action", false); stepsCard.addView(applyGroup);
        applyGroup.setOnClickListener(v -> { String name = batchGroup.getText().toString().trim(); for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step != null) try { if (name.isEmpty()) step.remove("group_name"); else step.put("group_name", name); } catch (Exception ignored) { } } updateStepSummary(); });
        Button dissolveGroup = smallButton("Dissolve selected action group", false); stepsCard.addView(dissolveGroup);
        dissolveGroup.setOnClickListener(v -> {
            String selectedGroup = batchGroup.getText().toString().trim();
            if (selectedGroup.isEmpty()) { toast("Enter the group name first"); return; }
            int changed = 0;
            for (int i = 0; i < draftSteps.length(); i++) {
                JSONObject step = draftSteps.optJSONObject(i);
                if (step != null && step.optString("group_name").equalsIgnoreCase(selectedGroup)) { step.remove("group_name"); changed++; }
            }
            updateStepSummary(); toast(changed + " actions removed from group " + selectedGroup);
        });
        Button saveGroupTemplate = smallButton("Save selected group as reusable template", false); stepsCard.addView(saveGroupTemplate);
        saveGroupTemplate.setOnClickListener(v -> saveCurrentGroupTemplate(batchGroup.getText().toString()));
        Button importGroupTemplate = smallButton("Import saved action group template", false); stepsCard.addView(importGroupTemplate);
        importGroupTemplate.setOnClickListener(v -> chooseActionGroupTemplate(false, batchGroup));
        Button importFromTask = smallButton("Import action group from another automation", false); stepsCard.addView(importFromTask);
        importFromTask.setOnClickListener(v -> chooseGroupFromSavedTask(batchGroup));
        Button deleteGroupTemplate = smallButton("Delete saved group template", false); stepsCard.addView(deleteGroupTemplate);
        deleteGroupTemplate.setOnClickListener(v -> chooseActionGroupTemplate(true, batchGroup));
        Spinner batchFailure = new Spinner(this); batchFailure.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, new String[]{"continue", "stop", "retry", "jump"})); stepsCard.addView(batchFailure);
        Button applyFailure = smallButton("Apply failure rule to every action", false); stepsCard.addView(applyFailure);
        applyFailure.setOnClickListener(v -> { String mode = String.valueOf(batchFailure.getSelectedItem()); for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step != null) try { step.put("on_fail", mode); } catch (Exception ignored) { } } updateStepSummary(); });
        Button applySelectedFailure = smallButton("Apply failure rule to selected actions", false); stepsCard.addView(applySelectedFailure);
        applySelectedFailure.setOnClickListener(v -> {
            if (selectedStepIds.isEmpty()) { toast("Select at least one action"); return; }
            String mode = String.valueOf(batchFailure.getSelectedItem()); int changed = 0;
            for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step == null || !selectedStepIds.contains(ensureStepId(step, i))) continue; try { step.put("on_fail", mode); changed++; } catch (Exception ignored) { } }
            updateStepSummary(); toast("Updated failure rule on " + changed + " selected action(s)");
        });
        Button enableSelected = smallButton("Enable selected actions", false); stepsCard.addView(enableSelected);
        enableSelected.setOnClickListener(v -> setSelectedActionsEnabled(true));
        Button disableSelected = smallButton("Disable selected actions", false); stepsCard.addView(disableSelected);
        disableSelected.setOnClickListener(v -> setSelectedActionsEnabled(false));
        stepsSummary = new LinearLayout(this); stepsSummary.setOrientation(LinearLayout.VERTICAL); stepsCard.addView(stepsSummary); updateStepSummary();
        Button triggerBtn = button("Add schedule or trigger", false); c.addView(triggerBtn); triggerBtn.setOnClickListener(v -> showAddTriggerDialog());
        triggerSummaryView = text("", 12, MUTED, false); c.addView(triggerSummaryView); updateTriggerSummary(triggerSummaryView);
        Button manageTriggers = smallButton("Manage individual triggers", false); c.addView(manageTriggers); manageTriggers.setOnClickListener(v -> showManageTriggers());
        Button clearTriggers = smallButton("Remove all triggers", false); c.addView(clearTriggers);
        clearTriggers.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Remove all triggers?").setNegativeButton("Cancel", null).setPositiveButton("Remove", (d, w) -> { draftTriggers = new JSONArray(); updateTriggerSummary(triggerSummaryView); }).show());
        Button save = button("Save automation", true); c.addView(save);
        save.setOnClickListener(v -> {
            if (draftSteps.length() == 0) { toast("Add at least one action first"); return; }
            try {
                JSONObject task = existing == null ? new JSONObject() : new JSONObject(existing.toString());
                task.put("id", editingId); task.put("name", taskName.getText().toString().trim().isEmpty() ? "Mila automation" : taskName.getText().toString().trim());
                task.put("repeat", clamp(number(repeat, 1), 1, 999)); task.put("folder", folder.getText().toString().trim()); task.put("favorite", favorite[0]);
                task.put("priority", clamp(number(priority, 0), 0, 100)); task.put("icon", String.valueOf(taskIcon.getSelectedItem()));
                task.put("max_runtime_seconds", clamp(number(maxRuntimeSeconds, 0), 0, 86400));
                task.put("max_action_executions", clamp(number(maxActionExecutions, 0), 0, 50000));
                task.put("steps", draftSteps); task.put("triggers", draftTriggers); task.put("enabled", existing == null || existing.optBoolean("enabled", true));
                task.put("stop_after_success", stopAfterSuccess.isChecked());
                task.put("retain_variables", retainVariables.isChecked()).put("reset_temporary_variables", resetTemporary.isChecked());
                task.put("daily_required", dailyRequired.isChecked()).put("notify_result", notifyResult.isChecked());
                task.put("save_result_screenshot", saveResultScreenshot.isChecked());
                JSONArray taskSuccess = new JSONArray(taskSuccessActions.getText().toString().trim().isEmpty() ? "[]" : taskSuccessActions.getText().toString());
                JSONArray taskFailure = new JSONArray(taskFailureActions.getText().toString().trim().isEmpty() ? "[]" : taskFailureActions.getText().toString());
                task.put("on_task_success_actions", taskSuccess).put("on_task_failure_actions", taskFailure);
                Spinner successOperator = (Spinner) taskOptions.getTag();
                String checkVariable = successCheckVariable.getText().toString().trim();
                String checkType = String.valueOf(successCheckType.getSelectedItem());
                String checkValue = successCheckValue.getText().toString();
                boolean checkConfigured = "variable".equals(checkType) ? !checkVariable.isEmpty() : !checkValue.trim().isEmpty();
                if (!checkConfigured) { task.remove("success_check_var"); task.remove("success_check_value"); task.remove("success_check_operator"); task.remove("success_check_type"); }
                else task.put("success_check_type", checkType).put("success_check_var", checkVariable).put("success_check_value", checkValue)
                        .put("success_check_operator", String.valueOf(successOperator.getSelectedItem()));
                if (!folder.getText().toString().trim().isEmpty()) TaskStore.saveFolder(this, folder.getText().toString().trim());
                if (!task.has("created_at")) task.put("created_at", System.currentTimeMillis()); task.put("updated_at", System.currentTimeMillis());
                TaskStore.saveTask(this, task); TaskScheduler.refresh(this, task); toast("Automation saved on this device"); showHome();
            } catch (Exception ex) { toast("Check the task settings and try again"); }
        });
        Button back = button("Back to home", false); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private LinearLayout collapsibleSection(LinearLayout parent, String title, boolean expanded) {
        LinearLayout wrapper = new LinearLayout(this); wrapper.setOrientation(LinearLayout.VERTICAL);
        wrapper.setPadding(dp(9), dp(6), dp(9), dp(7)); wrapper.setBackground(round(palette.field, 13));
        LinearLayout.LayoutParams wp = new LinearLayout.LayoutParams(-1, -2); wp.bottomMargin = dp(7); parent.addView(wrapper, wp);
        LinearLayout heading = new LinearLayout(this); heading.setGravity(Gravity.CENTER_VERTICAL);
        TextView name = text(title, 13, INK, true); heading.addView(name, new LinearLayout.LayoutParams(0, dp(38), 1));
        TextView arrow = text(expanded ? "−" : "+", 20, PURPLE, true); arrow.setGravity(Gravity.CENTER); heading.addView(arrow, new LinearLayout.LayoutParams(dp(32), dp(38)));
        wrapper.addView(heading);
        LinearLayout body = new LinearLayout(this); body.setOrientation(LinearLayout.VERTICAL); body.setVisibility(expanded ? View.VISIBLE : View.GONE); body.setTag(arrow); wrapper.addView(body);
        heading.setOnClickListener(v -> { boolean show = body.getVisibility() != View.VISIBLE; body.setVisibility(show ? View.VISIBLE : View.GONE); arrow.setText(show ? "−" : "+"); });
        return body;
    }

    private void setSectionExpanded(LinearLayout body, boolean expanded) {
        if (body == null) return;
        body.setVisibility(expanded ? View.VISIBLE : View.GONE);
        Object tag = body.getTag(); if (tag instanceof TextView) ((TextView) tag).setText(expanded ? "−" : "+");
    }

    private EditText addFollowupComposer(LinearLayout parent, String title, String initialJson) {
        LinearLayout holder = new LinearLayout(this); holder.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams hp = new LinearLayout.LayoutParams(-1, -2); hp.bottomMargin = dp(8); parent.addView(holder, hp);
        TextView heading = text(title, 13, INK, true); heading.setPadding(0, dp(5), 0, dp(3)); holder.addView(heading);
        TextView summary = text("No actions", 11, MUTED, false); holder.addView(summary);
        EditText storage = new EditText(this); storage.setSingleLine(false); storage.setText(initialJson == null || initialJson.trim().isEmpty() ? "[]" : initialJson); storage.setVisibility(View.GONE); holder.addView(storage);
        Runnable refresh = () -> {
            try { JSONArray items = new JSONArray(storage.getText().toString()); summary.setText(items.length() == 0 ? "No actions" : items.length() + " action(s) · tap Edit sequence to manage order and settings"); }
            catch (Exception bad) { summary.setText("Sequence data needs repair before editing"); }
        };
        Button manage = smallButton("Edit sequence", false); holder.addView(manage); manage.setOnClickListener(v -> showFollowupManager(title, storage, summary));
        refresh.run();
        return storage;
    }

    private void showFollowupManager(String title, EditText storage, TextView summary) {
        final JSONArray[] sequence = {new JSONArray()};
        try { sequence[0] = new JSONArray(storage.getText().toString()); } catch (Exception ignored) { }
        LinearLayout panel = new LinearLayout(this); panel.setOrientation(LinearLayout.VERTICAL); panel.setPadding(dp(4), dp(4), dp(4), dp(4));
        LinearLayout list = new LinearLayout(this); list.setOrientation(LinearLayout.VERTICAL); panel.addView(list);
        AlertDialog dialog = new AlertDialog.Builder(this).setTitle(title).setView(panel).setNegativeButton("Done", (d, w) -> {
            storage.setText(sequence[0].toString()); summary.setText(sequence[0].length() == 0 ? "No actions" : sequence[0].length() + " action(s) · tap Edit sequence to manage order and settings");
        }).create();
        Runnable[] redraw = new Runnable[1];
        redraw[0] = () -> {
            list.removeAllViews();
            if (sequence[0].length() == 0) addText(list, "No follow-up actions yet", 12, MUTED, false, 0, 6, 0, 8);
            for (int i = 0; i < sequence[0].length(); i++) {
                final int at = i; JSONObject item = sequence[0].optJSONObject(i); if (item == null) continue;
                String label = (i + 1) + ". " + actionLabelForType(item.optString("type")) + (item.optString("target").isEmpty() ? "" : " · " + item.optString("target"));
                Button row = smallButton(label + "   ⋮", false); row.setGravity(Gravity.CENTER_VERTICAL | Gravity.START); list.addView(row);
                row.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Action " + (at + 1))
                    .setItems(new String[]{"Edit", "Move up", "Move down", "Delete"}, (d, choice) -> {
                        if (choice == 0) editFollowupAction(title, sequence[0].optJSONObject(at), edited -> {
                            try { sequence[0].put(at, edited); redraw[0].run(); }
                            catch (Exception failure) { toast("Could not update the follow-up action"); }
                        });
                        else if (choice == 1 && at > 0) { swapJson(sequence[0], at, at - 1); redraw[0].run(); }
                        else if (choice == 2 && at < sequence[0].length() - 1) { swapJson(sequence[0], at, at + 1); redraw[0].run(); }
                        else if (choice == 3) { JSONArray next = new JSONArray(); for (int j = 0; j < sequence[0].length(); j++) if (j != at) next.put(sequence[0].optJSONObject(j)); sequence[0] = next; redraw[0].run(); }
                    }).show());
            }
        };
        Button add = smallButton("+ Add follow-up action", true); panel.addView(add); add.setOnClickListener(v -> editFollowupAction(title, null, created -> { sequence[0].put(created); redraw[0].run(); }));
        dialog.setOnShowListener(d -> { redraw[0].run(); }); dialog.show();
    }

    private interface FollowupSave { void save(JSONObject action); }

    private void editFollowupAction(String title, JSONObject existing, FollowupSave save) {
        try {
            JSONObject action = existing == null ? new JSONObject().put("type", "tap") : new JSONObject(existing.toString());
            JSONArray temporary = new JSONArray().put(action);
            String editorTitle = existing == null ? "Add action to " + title : "Edit follow-up action";
            // Follow-up actions use the exact same full editor as primary actions.
            // This keeps nested retries, conditions, recognition, counters and integrations configurable.
            editStepJson(0, temporary, save, editorTitle);
        } catch (Exception failure) {
            toast("Could not open the follow-up action editor");
        }
    }

    private EditText addConditionalBranchesComposer(LinearLayout parent, String title, String initialJson) {
        LinearLayout holder = new LinearLayout(this); holder.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams hp = new LinearLayout.LayoutParams(-1, -2); hp.bottomMargin = dp(8); parent.addView(holder, hp);
        TextView heading = text(title, 13, INK, true); heading.setPadding(0, dp(5), 0, dp(3)); holder.addView(heading);
        TextView summary = text("No conditional branches", 11, MUTED, false); holder.addView(summary);
        EditText storage = new EditText(this); storage.setSingleLine(false); storage.setText(initialJson == null || initialJson.trim().isEmpty() ? "[]" : initialJson); storage.setVisibility(View.GONE); holder.addView(storage);
        Runnable refresh = () -> {
            try { JSONArray rows = new JSONArray(storage.getText().toString()); summary.setText(rows.length() == 0 ? "No conditional branches" : rows.length() + " rule(s) · first matching rule runs its action sequence"); }
            catch (Exception bad) { summary.setText("Branch data needs repair before editing"); }
        };
        Button edit = smallButton("Edit branch rules", false); holder.addView(edit); edit.setOnClickListener(v -> showBranchManager(title, storage, summary));
        refresh.run(); return storage;
    }

    private void showBranchManager(String title, EditText storage, TextView summary) {
        final JSONArray[] branches = {new JSONArray()};
        try { branches[0] = new JSONArray(storage.getText().toString()); } catch (Exception ignored) { }
        LinearLayout panel = new LinearLayout(this); panel.setOrientation(LinearLayout.VERTICAL); panel.setPadding(dp(4), dp(4), dp(4), dp(4));
        LinearLayout list = new LinearLayout(this); list.setOrientation(LinearLayout.VERTICAL); panel.addView(list);
        Runnable[] redraw = new Runnable[1];
        redraw[0] = () -> {
            list.removeAllViews();
            if (branches[0].length() == 0) addText(list, "No rules yet. Add a rule; the first true rule wins.", 12, MUTED, false, 0, 6, 0, 8);
            for (int i = 0; i < branches[0].length(); i++) {
                final int at = i; JSONObject branch = branches[0].optJSONObject(i); if (branch == null) continue;
                String label = (i + 1) + ". If " + branch.optString("condition_type", "condition") + " " + branch.optString("target", branch.optString("variable_name", ""));
                JSONArray actions = branch.optJSONArray("actions"); label += " · " + (actions == null ? 0 : actions.length()) + " action(s)";
                Button row = smallButton(label + "   ⋮", false); row.setGravity(Gravity.CENTER_VERTICAL | Gravity.START); list.addView(row);
                row.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Branch " + (at + 1))
                    .setItems(new String[]{"Edit rule and actions", "Move up", "Move down", "Delete"}, (d, choice) -> {
                        if (choice == 0) editConditionalBranch(title, branch, edited -> {
                            try { branches[0].put(at, edited); redraw[0].run(); }
                            catch (Exception failure) { toast("Could not update the condition branch"); }
                        });
                        else if (choice == 1 && at > 0) { swapJson(branches[0], at, at - 1); redraw[0].run(); }
                        else if (choice == 2 && at < branches[0].length() - 1) { swapJson(branches[0], at, at + 1); redraw[0].run(); }
                        else if (choice == 3) { JSONArray next = new JSONArray(); for (int j = 0; j < branches[0].length(); j++) if (j != at) next.put(branches[0].optJSONObject(j)); branches[0] = next; redraw[0].run(); }
                    }).show());
            }
        };
        Button add = smallButton("+ Add condition branch", true); panel.addView(add);
        add.setOnClickListener(v -> editConditionalBranch(title, null, created -> { branches[0].put(created); redraw[0].run(); }));
        AlertDialog dialog = new AlertDialog.Builder(this).setTitle(title).setView(panel).setNegativeButton("Cancel", null)
            .setPositiveButton("Save branches", (d, w) -> { storage.setText(branches[0].toString()); summary.setText(branches[0].length() == 0 ? "No conditional branches" : branches[0].length() + " rule(s) · first matching rule runs its action sequence"); })
            .create();
        dialog.setOnShowListener(d -> redraw[0].run()); dialog.show();
    }

    private interface BranchSave { void save(JSONObject branch); }

    private void editConditionalBranch(String title, JSONObject existing, BranchSave save) {
        String[] labels = {"Text appears", "Button appears", "Variable comparison", "Foreground app", "Current page", "Time window", "Element is checked", "Element is enabled", "Element is selected"};
        String[] ids = {"text", "button", "variable", "app", "page", "time", "element_checked", "element_enabled", "element_selected"};
        LinearLayout form = new LinearLayout(this); form.setOrientation(LinearLayout.VERTICAL); form.setPadding(dp(6), dp(6), dp(6), dp(6));
        Spinner condition = new Spinner(this); condition.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, labels));
        String current = existing == null ? "text" : existing.optString("condition_type", "text");
        for (int i = 0; i < ids.length; i++) if (ids[i].equals(current)) condition.setSelection(i);
        form.addView(condition, new LinearLayout.LayoutParams(-1, dp(44)));
        EditText targetValue = field(form, "Text / app package / page text / time window", existing == null ? "" : existing.optString("target", ""));
        EditText variableName = field(form, "Variable name (for variable comparison)", existing == null ? "" : existing.optString("variable_name", ""));
        Spinner operator = new Spinner(this); String[] operators = {"equals", "not_equals", "contains", "not_contains", "starts_with", "greater", "less", "greater_equal", "less_equal"};
        operator.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, operators));
        setSpinnerValue(operator, operators, existing == null ? "equals" : existing.optString("operator", "equals")); form.addView(operator);
        EditText expected = field(form, "Expected value / weekday list", existing == null ? "true" : existing.optString("expected", "true"));
        Spinner matchMode = new Spinner(this); String[] modes = {"contains", "equals", "starts_with", "ends_with"};
        matchMode.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, modes)); setSpinnerValue(matchMode, modes, existing == null ? "contains" : existing.optString("match_mode", "contains")); form.addView(matchMode);
        EditText viewIdValue = field(form, "Optional button resource ID", existing == null ? "" : existing.optString("view_id", ""));
        EditText descriptionValue = field(form, "Optional content description", existing == null ? "" : existing.optString("description", ""));
        EditText actionsStorage = addFollowupComposer(form, "Actions to run when this rule matches", existing == null ? "[]" : jsonArrayString(existing.optJSONArray("actions")));
        new AlertDialog.Builder(this).setTitle(existing == null ? "Add branch rule" : "Edit branch rule").setView(form)
            .setNegativeButton("Cancel", null).setPositiveButton("Save rule", (d, w) -> {
                try {
                    String type = ids[condition.getSelectedItemPosition()];
                    JSONObject out = existing == null ? new JSONObject() : new JSONObject(existing.toString());
                    out.put("condition_type", type).put("target", targetValue.getText().toString().trim())
                        .put("variable_name", variableName.getText().toString().trim()).put("operator", String.valueOf(operator.getSelectedItem()))
                        .put("expected", expected.getText().toString()).put("match_mode", String.valueOf(matchMode.getSelectedItem()))
                        .put("view_id", viewIdValue.getText().toString().trim()).put("description", descriptionValue.getText().toString().trim())
                        .put("actions", new JSONArray(actionsStorage.getText().toString()));
                    save.save(out);
                } catch (Exception failure) { toast("Could not save branch rule · check its action sequence"); }
            }).show();
    }

    private void swapJson(JSONArray array, int a, int b) {
        try { Object first = array.get(a), second = array.get(b); array.put(a, second); array.put(b, first); } catch (Exception ignored) { }
    }

    private void previewCurrentAction() {
        int selected = actionType == null ? -1 : actionType.getSelectedItemPosition();
        if (selected < 0 || selected >= ACTION_TYPES.length) return;
        String type = ACTION_TYPES[selected];
        String value = target == null ? "" : target.getText().toString().trim();
        android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
        try { getWindowManager().getDefaultDisplay().getRealMetrics(metrics); }
        catch (Exception ignored) { metrics = getResources().getDisplayMetrics(); }

        JSONObject preview = new JSONObject();
        StringBuilder details = new StringBuilder(ACTION_LABELS[selected]);
        try {
            preview.put("type", type).put("target", value)
                    .put("x", number(x1, 0)).put("y", number(y1, 0))
                    .put("x2", number(x2, 0)).put("y2", number(y2, 0))
                    .put("duration_ms", number(duration, 0))
                    .put("preview_label", ACTION_LABELS[selected])
                    .put("preview_category", ActionPreviewPolicy.category(type))
                    .put("screen_width_px", Math.max(1, metrics.widthPixels))
                    .put("screen_height_px", Math.max(1, metrics.heightPixels));

            if ("multi_tap".equals(type)) {
                JSONArray points = parseTapPoints(pointsCsv == null ? "" : pointsCsv.getText().toString());
                if (points.length() == 0) {
                    points.put(new JSONObject().put("x", number(x1, 540)).put("y", number(y1, 960)));
                    points.put(new JSONObject().put("x", number(x3, 650)).put("y", number(y3, 960)));
                }
                preview.put("points", points);
            } else if ("multi_swipe".equals(type)) {
                JSONArray paths = parseFingerPaths(fingersCsv == null ? "" : fingersCsv.getText().toString());
                if (paths.length() == 0) {
                    paths.put(new JSONObject().put("x", number(x1, 540)).put("y", number(y1, 960))
                            .put("x2", number(x2, 700)).put("y2", number(y2, 1200)));
                    paths.put(new JSONObject().put("x", number(x3, 650)).put("y", number(y3, 960))
                            .put("x2", number(x4, 750)).put("y2", number(y4, 500)));
                }
                preview.put("fingers", paths);
            }

            if (ActionPreviewPolicy.requiresScreenRegion(type)) {
                int left = number(recognitionRegionLeft, 0);
                int top = number(recognitionRegionTop, 0);
                int right = number(recognitionRegionRight, 0);
                int bottom = number(recognitionRegionBottom, 0);
                if (right > left && bottom > top) {
                    preview.put("recognition_region", new JSONObject()
                            .put("left", left).put("top", top).put("right", right).put("bottom", bottom));
                } else {
                    preview.put("preview_full_screen_recognition", true);
                }
            }
            if (ActionPreviewPolicy.isAreaGesture(type)) {
                preview.put("x", number(x1, 0)).put("y", number(y1, 0))
                        .put("x2", number(x2, 0)).put("y2", number(y2, 0));
            }
            if (color != null) preview.put("preview_color", color.getText().toString().trim());
            if (imageUri != null) preview.put("preview_image_uri", imageUri.getText().toString().trim());
        } catch (Exception invalidPreview) {
            toast("Could not prepare the visual action preview");
            return;
        }

        details.append("\n\nTarget: ").append(value.isEmpty() ? "Not set" : value);
        details.append("\nPosition: ").append(number(x1, 0)).append(", ").append(number(y1, 0));
        details.append("\nEnd position: ").append(number(x2, 0)).append(", ").append(number(y2, 0));
        details.append("\nDuration: ").append(number(duration, 0)).append(" ms");
        details.append("\nDelay before: ").append(number(beforeDelay, 0)).append(" ms");
        details.append("\nDelay after: ").append(number(delay, 0)).append(" ms");
        details.append("\nAction repeats: ").append(actionRepeatCount == null ? 1 : number(actionRepeatCount, 1));
        details.append("\nPreview category: ").append(ActionPreviewPolicy.categoryLabel(type));
        if (ActionPreviewPolicy.requiresScreenRegion(type)) {
            int left = number(recognitionRegionLeft, 0), top = number(recognitionRegionTop, 0);
            int right = number(recognitionRegionRight, 0), bottom = number(recognitionRegionBottom, 0);
            details.append("\nRecognition area: ").append(right > left && bottom > top
                    ? left + ", " + top + " → " + right + ", " + bottom : "Full screen");
        }
        if (type.contains("text") || type.contains("button") || type.contains("node")) {
            details.append("\nMatch mode: ").append(matchModeSelect.getSelectedItem());
            details.append("\nMatch index: ").append(number(matchIndex, 0));
            details.append("\nResource ID: ").append(viewId == null ? "" : viewId.getText().toString());
            details.append("\nContent description: ").append(description == null ? "" : description.getText().toString());
            details.append("\nTarget package: ").append(targetPackage == null ? "" : targetPackage.getText().toString());
            details.append("\nTarget class: ").append(targetClass == null ? "" : targetClass.getText().toString());
        }
        if ("SCREEN_RECOGNITION".equals(ActionPreviewPolicy.category(type))) {
            details.append("\nRecognition: ").append(recognitionPrecisionSelect.getSelectedItem());
            details.append("\nRepeat mode: ").append(recognitionRepeatModeSelect.getSelectedItem());
            details.append("\nImage template: ").append(imageUri == null ? "" : imageUri.getText().toString());
            details.append("\nExpected color: ").append(color == null ? "" : color.getText().toString());
            details.append("\nImage threshold: ").append(threshold == null ? "" : threshold.getText().toString());
            details.append("\nColor tolerance: ").append(tolerance == null ? "" : tolerance.getText().toString());
            details.append("\nOCR script: ").append(recognitionScriptSelect.getSelectedItem());
        }
        if (("execution_counter".equals(type) || "task_counter".equals(type) || "time_counter".equals(type))) {
            details.append("\nCounter key: ").append(counterKey.getText().toString());
            details.append("\nOperation: ").append(counterOperationSelect.getSelectedItem());
            details.append("\nScope: ").append(counterScopeSelect.getSelectedItem());
            if ("time_counter".equals(type)) details.append("\nTime unit: ").append(counterUnitSelect.getSelectedItem());
            details.append("\nAmount / set value: ").append(counterAmountValue.getText().toString());
            details.append("\nOutput variable: ").append(variableName.getText().toString());
        }
        if (previewOnlyAction != null && previewOnlyAction.isChecked())
            details.append("\n\nPreview-only is enabled; this step will not perform an action.");

        LinearLayout previewContent = new LinearLayout(this);
        previewContent.setOrientation(LinearLayout.VERTICAL);
        previewContent.setPadding(dp(8), dp(6), dp(8), dp(6));
        GesturePreviewView canvasPreview = new GesturePreviewView(this, preview);
        previewContent.addView(canvasPreview, new LinearLayout.LayoutParams(-1, dp(320)));
        TextView detailText = new TextView(this);
        detailText.setText(details.toString());
        detailText.setTextColor(INK);
        detailText.setTextSize(12);
        detailText.setPadding(dp(12), dp(8), dp(12), dp(12));
        detailText.setTextIsSelectable(true);
        previewContent.addView(detailText, new LinearLayout.LayoutParams(-1, -2));
        ScrollView scroll = new ScrollView(this);
        scroll.addView(previewContent);
        new AlertDialog.Builder(this).setTitle("Action preview · " + ACTION_LABELS[selected])
                .setView(scroll).setPositiveButton("Close", null).show();
    }

    private void addDraftStep(boolean saveFailureScreenshot) {
        try {
            int selected = actionType.getSelectedItemPosition(); String type = ACTION_TYPES[selected];
            if (("choice_dialog".equals(type) || "random_from_list".equals(type))
                    && useVariableOptions != null && useVariableOptions.isChecked()
                    && (choiceSourceVariable == null || choiceSourceVariable.getText().toString().trim().isEmpty())) {
                toast("Enter the variable that contains the choice options");
                return;
            }
            JSONObject step = new JSONObject().put("id", "step-" + System.currentTimeMillis()).put("type", type);
            step.put("x", number(x1, 540)).put("y", number(y1, 960)).put("x2", number(x2, 700)).put("y2", number(y2, 1200));
            step.put("target", target.getText().toString().trim()).put("delay_ms", clamp(number(delay, 250), 0, 60000));
            step.put("repeat_count", clamp(number(actionRepeatCount, 1), 1, 100));
            step.put("prompt_timeout_seconds", PromptCountdownPolicy.normalizeSeconds(number(promptTimeoutSeconds, 30)));
            step.put("allow_network", allowNetworkRequest != null && allowNetworkRequest.isChecked());
            step.put("allow_broadcast", allowBroadcastAction != null && allowBroadcastAction.isChecked());
            step.put("allow_intent_uri", allowIntentUriAction != null && allowIntentUriAction.isChecked());
            step.put("before_delay_ms", clamp(number(beforeDelay, 0), 0, 60000));
            step.put("match_offset_x", clamp(number(matchedOffsetX, 0), -5000, 5000)).put("match_offset_y", clamp(number(matchedOffsetY, 0), -5000, 5000));
            step.put("duration_ms", clamp(number(duration, 500), 0, 600000)).put("min_ms", clamp(number(min, 300), 0, 600000));
            step.put("max_ms", Math.max(number(min, 300), clamp(number(max, 1200), 0, 600000))).put("count", clamp(number(count, 3), 1, 100));
            step.put("var_name", variableName.getText().toString().trim()).put("value", variableValue.getText().toString());
            step.put("choice_source_variable", choiceSourceVariable == null ? "" : choiceSourceVariable.getText().toString().trim());
            step.put("builtin_name", String.valueOf(builtInVariableSelect.getSelectedItem()));
            step.put("counter_key", counterKey.getText().toString().trim().isEmpty() ? "main" : counterKey.getText().toString().trim());
            step.put("counter_operation", String.valueOf(counterOperationSelect.getSelectedItem()));
            step.put("counter_scope", "Global".equals(String.valueOf(counterScopeSelect.getSelectedItem())) ? "global" : "task");
            step.put("counter_unit", String.valueOf(counterUnitSelect.getSelectedItem()));
            step.put("counter_amount_expression", counterAmountValue.getText().toString().trim().isEmpty() ? "1" : counterAmountValue.getText().toString().trim());
            step.put("preview_only", previewOnlyAction != null && previewOnlyAction.isChecked());
            step.put("color", color.getText().toString().trim()).put("tolerance", clamp(number(tolerance, 30), 0, 255));
            step.put("width", clamp(number(width, 120), 0, 5000)).put("height", clamp(number(height, 120), 0, 5000));
            int rl=clamp(number(recognitionRegionLeft,0),0,20000), rt=clamp(number(recognitionRegionTop,0),0,20000);
            int rr=clamp(number(recognitionRegionRight,0),0,20000), rb=clamp(number(recognitionRegionBottom,0),0,20000);
            if (rr > rl && rb > rt) step.put("recognition_region", new JSONObject().put("left",rl).put("top",rt).put("right",rr).put("bottom",rb));
            if ("area_click".equals(type) && (number(x2,700) <= number(x1,540) || number(y2,1200) <= number(y1,960))) { toast("Select a valid screen rectangle for Area click"); return; }
            step.put("image_uri", imageUri.getText().toString().trim());
            step.put("threshold", Math.max(0.0, Math.min(1.0, parseDouble(threshold.getText().toString(), 0.88))));
            step.put("recognition_precision", String.valueOf(recognitionPrecisionSelect.getSelectedItem()));
            step.put("recognition_script", String.valueOf(recognitionScriptSelect.getSelectedItem()));
            step.put("recognition_repeat_mode", String.valueOf(recognitionRepeatModeSelect.getSelectedItem()));
            step.put("recognition_repeat_count", clamp(number(recognitionRepeatCount, 3), 1, 50));
            step.put("variable_persistent", persistentVariableAction == null || persistentVariableAction.isChecked());
            step.put("view_id", viewId.getText().toString().trim());
            step.put("description", description.getText().toString().trim());
            step.put("target_package", targetPackage.getText().toString().trim());
            step.put("target_class", targetClass.getText().toString().trim());
            step.put("match_index", clamp(number(matchIndex, 0), 0, 500));
            step.put("match_mode", String.valueOf(matchModeSelect.getSelectedItem()));
            step.put("operator", String.valueOf(operatorSelect.getSelectedItem()));
            step.put("value_type", String.valueOf(valueTypeSelect.getSelectedItem()));
            step.put("on_fail", String.valueOf(failureModeSelect.getSelectedItem()));
            step.put("success_skip", clamp(number(successSkip, 0), 0, 1000));
            step.put("fail_skip", clamp(number(failSkip, 1), 0, 1000));
            step.put("to_step", clamp(number(jumpTarget, 0), 0, 10000));
            String explicitSuccess = successTarget.getText().toString().trim();
            String explicitFailure = failTarget.getText().toString().trim();
            if (!explicitSuccess.isEmpty()) step.put("success_to_step", clamp(number(successTarget, 0), 0, 10000));
            if (!explicitFailure.isEmpty()) step.put("fail_to_step", clamp(number(failTarget, 0), 0, 10000));
            step.put("retry_count", clamp(number(retryCount, 1), 0, 20));
            step.put("retry_delay_ms", clamp(number(retryDelay, 700), 100, 30000));
            JSONArray successActions = new JSONArray(followSuccess.getText().toString().trim().isEmpty() ? "[]" : followSuccess.getText().toString());
            JSONArray failureActions = new JSONArray(followFailure.getText().toString().trim().isEmpty() ? "[]" : followFailure.getText().toString());
            JSONArray retryActions = new JSONArray(retryActionsJson.getText().toString().trim().isEmpty() ? "[]" : retryActionsJson.getText().toString());
            if ("microtask".equals(type)) {
                JSONArray inlineSteps = new JSONArray(microtaskStepsJson.getText().toString().trim().isEmpty() ? "[]" : microtaskStepsJson.getText().toString());
                if (inlineSteps.length() == 0 || inlineSteps.length() > 500) { toast("A microtask needs 1–500 valid action objects"); return; }
                for (int i = 0; i < inlineSteps.length(); i++) if (inlineSteps.optJSONObject(i) == null || inlineSteps.optJSONObject(i).optString("type").isEmpty()) { toast("Every microtask item must be an action object with a type"); return; }
                step.put("microtask_steps", inlineSteps);
            }
            if ("online_recognition".equals(type) && (allowNetworkRequest == null || !allowNetworkRequest.isChecked())) { toast("Enable the explicit network consent checkbox for online recognition"); return; }
            if (retryActions.length() > 0) step.put("retry_actions", retryActions);
            if (successActions.length() > 0) step.put("on_success_actions", successActions);
            if (failureActions.length() > 0) step.put("on_failure_actions", failureActions);
            step.put("random_offset", clamp(number(randomOffset, 0), 0, 300));
            step.put("interval_ms", clamp(number(tapInterval, 90), 20, 5000));
            step.put("notification_title", notificationTitle.getText().toString());
            step.put("duration_seconds", clamp(number(timerSeconds, 60), 1, 86400));
            step.put("timeout_ms", clamp(number(timeoutMs, 10000), 250, 600000)).put("poll_ms", clamp(number(tapInterval, 500), 100, 10000));
            step.put("save_failure_screenshot", saveFailureScreenshot);
            if ("wait_notification".equals(type)) step.put("body_contains", variableValue.getText().toString().trim());
            step.put("allow_network", allowNetworkRequest != null && allowNetworkRequest.isChecked());
            step.put("allow_broadcast", allowBroadcastAction != null && allowBroadcastAction.isChecked());
            step.put("allow_intent_uri", allowIntentUriAction != null && allowIntentUriAction.isChecked());
            if ("send_broadcast".equals(type) && !step.optBoolean("allow_broadcast", false)) { toast("Enable the explicit broadcast permission checkbox for this action"); return; }
            if ("intent_uri".equals(type) && !step.optBoolean("allow_intent_uri", false)) { toast("Review and approve this Intent URI before adding it"); return; }
            if (requestMethodSelect != null) step.put("http_method", String.valueOf(requestMethodSelect.getSelectedItem()));
            if (requestHeaders != null) step.put("http_headers", requestHeaders.getText().toString());
            if (statusVariableName != null) step.put("status_var", statusVariableName.getText().toString().trim());
            step.put("use_variable_options", useVariableOptions != null && useVariableOptions.isChecked());
            step.put("sound", notificationSound != null && notificationSound.isChecked());
            step.put("vibrate", notificationVibrate != null && notificationVibrate.isChecked());
            if (!broadcastPackage.getText().toString().trim().isEmpty()) step.put("package", broadcastPackage.getText().toString().trim());
            String group = actionGroup.getText().toString().trim();
            if (!group.isEmpty()) step.put("group_name", group); else step.remove("group_name");
            if ("multi_tap".equals(type)) {
                JSONArray points = parseTapPoints(pointsCsv.getText().toString());
                if (points.length() == 0) {
                    points.put(new JSONObject().put("x", number(x1, 540)).put("y", number(y1, 960)));
                    points.put(new JSONObject().put("x", number(x3, 650)).put("y", number(y3, 960)));
                }
                step.put("points", points);
            }
            if ("multi_swipe".equals(type)) {
                JSONArray paths = parseFingerPaths(fingersCsv.getText().toString());
                if (paths.length() == 0) {
                    paths.put(new JSONObject().put("x", number(x1, 540)).put("y", number(y1, 960)).put("x2", number(x2, 700)).put("y2", number(y2, 1200)).put("duration_ms", number(duration, 400)));
                    paths.put(new JSONObject().put("x", number(x3, 650)).put("y", number(y3, 960)).put("x2", number(x4, 750)).put("y2", number(y4, 500)).put("duration_ms", number(duration, 400)));
                }
                step.put("fingers", paths);
            }
            if ("run_subtask".equals(type)) step.put("task_id", target.getText().toString().trim());
            if ("jump".equals(type)) step.put("to_step", clamp(number(target, 0), 0, draftSteps.length()));
            if ("loop".equals(type)) step.put("count", clamp(number(count, 3), 1, 999));
            if ("set_variables".equals(type) || (("random_from_list".equals(type) || "choice_dialog".equals(type)) && !useVariableOptions.isChecked())) {
                try {
                    if ("set_variables".equals(type)) new JSONObject(variableValue.getText().toString());
                    else new JSONArray(variableValue.getText().toString());
                } catch (Exception badJson) { toast("Enter valid JSON for this action"); return; }
            }
            if ("request_get".equals(type)) {
                if (!step.optBoolean("allow_network", false)) { toast("Enable the HTTPS request opt-in checkbox for this action"); return; }
                try { new JSONObject(requestHeaders == null || requestHeaders.getText().toString().trim().isEmpty() ? "{}" : requestHeaders.getText().toString()); }
                catch (Exception badHeaders) { toast("Request headers must be a valid JSON object"); return; }
            }
            if ("notification".equals(type)) step.put("title", notificationTitle.getText().toString());
            if ("conditional_branch_group".equals(type)) {
                step.put("branches", new JSONArray(branchGroupsJson == null ? "[]" : branchGroupsJson.getText().toString()));
                step.put("else_actions", new JSONArray(branchElseActionsJson == null ? "[]" : branchElseActionsJson.getText().toString()));
                JSONArray rules = step.optJSONArray("branches");
                if (rules == null || rules.length() == 0) { toast("Add at least one conditional branch first"); return; }
            }
            draftSteps.put(step); updateStepSummary(); target.setText(""); if (previewOnlyAction != null) previewOnlyAction.setChecked(false); toast("Action added to sequence");
        } catch (Exception ex) { toast("Could not add this action"); }
    }

    private void chooseInstalledApp() {
        try {
            java.util.List<android.content.pm.ApplicationInfo> apps = getPackageManager().getInstalledApplications(0);
            java.util.ArrayList<String[]> entries = new java.util.ArrayList<>();
            for (android.content.pm.ApplicationInfo app : apps) if (getPackageManager().getLaunchIntentForPackage(app.packageName) != null)
                entries.add(new String[]{app.loadLabel(getPackageManager()).toString() + "  ·  " + app.packageName, app.packageName});
            java.util.Collections.sort(entries, (a, b) -> a[0].compareToIgnoreCase(b[0]));
            if (entries.isEmpty()) { toast("No launchable apps found"); return; }
            String[] choices = new String[entries.size()]; for (int i = 0; i < entries.size(); i++) choices[i] = entries.get(i)[0];
            new AlertDialog.Builder(this).setTitle("Choose app").setItems(choices, (d, which) -> target.setText(entries.get(which)[1])).show();
        } catch (Exception e) { toast("Could not list installed apps"); }
    }

    private void chooseSubtask() {
        JSONArray tasks = TaskStore.tasks(this); java.util.ArrayList<JSONObject> choices = new java.util.ArrayList<>();
        java.util.ArrayList<String> labels = new java.util.ArrayList<>();
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.optJSONObject(i);
            if (task == null || task.optString("id").equals(editingId)) continue;
            choices.add(task); labels.add(task.optString("name", "Automation") + "  ·  " + task.optString("id"));
        }
        if (choices.isEmpty()) { toast("Save another automation first to use it as a subtask"); return; }
        new AlertDialog.Builder(this).setTitle("Select subtask").setItems(labels.toArray(new String[0]), (d, which) -> {
            JSONObject chosen = choices.get(which); target.setText(chosen.optString("id")); toast("Subtask selected: " + chosen.optString("name"));
        }).show();
    }

    private JSONArray parseTapPoints(String raw) {
        JSONArray out = new JSONArray(); if (raw == null) return out;
        for (String pair : raw.split(";")) {
            String[] xy = pair.trim().split(","); if (xy.length != 2) continue;
            try { out.put(new JSONObject().put("x", Integer.parseInt(xy[0].trim())).put("y", Integer.parseInt(xy[1].trim()))); } catch (Exception ignored) { }
            if (out.length() >= 10) break;
        }
        return out;
    }

    private JSONArray parseFingerPaths(String raw) {
        JSONArray out = new JSONArray(); if (raw == null) return out;
        for (String path : raw.split("\\|")) {
            String[] ends = path.trim().split(">"); if (ends.length != 2) continue;
            String[] a = ends[0].trim().split(","), b = ends[1].trim().split(","); if (a.length != 2 || b.length != 2) continue;
            try { out.put(new JSONObject().put("x", Integer.parseInt(a[0].trim())).put("y", Integer.parseInt(a[1].trim()))
                    .put("x2", Integer.parseInt(b[0].trim())).put("y2", Integer.parseInt(b[1].trim())).put("duration_ms", number(duration, 400))); }
            catch (Exception ignored) { }
            if (out.length() >= 10) break;
        }
        return out;
    }

    private double parseDouble(String value, double fallback) { try { return Double.parseDouble(value.trim()); } catch (Exception ignored) { return fallback; } }

    private void updateStepSummary() {
        if (stepsSummary == null) return;
        stepsSummary.removeAllViews();
        for (int i = 0; i < draftSteps.length(); i++) {
            final int index = i; JSONObject s = draftSteps.optJSONObject(i); if (s == null) continue;
            LinearLayout row = new LinearLayout(this); row.setOrientation(LinearLayout.VERTICAL); row.setPadding(0, dp(8), 0, dp(8));
            String type = s.optString("type");
            String group = s.optString("group_name", "").trim();
            String selectionId = ensureStepId(s, i);
            CheckBox selectStep = new CheckBox(this); selectStep.setText((i + 1) + ".  " + friendlyAction(type) + (group.isEmpty() ? "" : "  ·  " + group));
            selectStep.setTextColor(INK); selectStep.setTextSize(14); selectStep.setTypeface(null, Typeface.BOLD);
            selectStep.setChecked(selectedStepIds.contains(selectionId));
            selectStep.setOnCheckedChangeListener((button, checked) -> { if (checked) selectedStepIds.add(selectionId); else selectedStepIds.remove(selectionId); });
            row.addView(selectStep);
            int followCount = (s.optJSONArray("on_success_actions") == null ? 0 : s.optJSONArray("on_success_actions").length())
                    + (s.optJSONArray("on_failure_actions") == null ? 0 : s.optJSONArray("on_failure_actions").length())
                    + (s.optJSONArray("retry_actions") == null ? 0 : s.optJSONArray("retry_actions").length());
            StringBuilder details = new StringBuilder("delay ").append(s.optInt("delay_ms", 0)).append(" ms");
            if (TaskStore.showDuration(this)) details.append("  ·  duration ").append(s.optInt("duration_ms", 0)).append(" ms");
            if (TaskStore.showRepeat(this) && s.optInt("count", 1) > 1) details.append("  ·  repeat ").append(s.optInt("count", 1)).append("×");
            if (!s.optString("target").isEmpty()) details.append("  ·  ").append(s.optString("target"));
            if (followCount > 0) details.append("  ·  ").append(followCount).append(" follow-up(s)");
            if (TaskStore.showPreview(this) && s.optBoolean("preview_only", false)) details.append("  ·  preview only");
            addText(row, details.toString(), 12, MUTED, false, 0, 0, 0, 6);
            LinearLayout buttons = new LinearLayout(this); buttons.setOrientation(LinearLayout.HORIZONTAL);
            Button enabled = smallButton(s.optBoolean("enabled", true) ? "On" : "Off", s.optBoolean("enabled", true));
            Button up = smallButton("↑", false), down = smallButton("↓", false), edit = smallButton("Edit", false), preview = smallButton("View", false), copy = smallButton("Copy", false), remove = smallButton("Delete", false);
            buttons.addView(enabled, new LinearLayout.LayoutParams(0, dp(34), 1)); buttons.addView(up, new LinearLayout.LayoutParams(0, dp(34), 1)); buttons.addView(down, new LinearLayout.LayoutParams(0, dp(34), 1)); buttons.addView(edit, new LinearLayout.LayoutParams(0, dp(34), 1)); buttons.addView(preview, new LinearLayout.LayoutParams(0, dp(34), 1)); buttons.addView(copy, new LinearLayout.LayoutParams(0, dp(34), 1)); buttons.addView(remove, new LinearLayout.LayoutParams(0, dp(34), 1)); row.addView(buttons);
            enabled.setOnClickListener(v -> toggleStepEnabled(index));
            up.setOnClickListener(v -> moveStep(index, -1)); down.setOnClickListener(v -> moveStep(index, 1)); edit.setOnClickListener(v -> editStepJson(index)); preview.setOnClickListener(v -> showGesturePreview(s)); copy.setOnClickListener(v -> duplicateStep(index)); remove.setOnClickListener(v -> deleteStep(index));
            stepsSummary.addView(row); View line = new View(this); line.setBackgroundColor(palette.border); stepsSummary.addView(line, new LinearLayout.LayoutParams(-1, dp(1)));
        }
        if (draftSteps.length() == 0) addText(stepsSummary, "No actions added", 13, MUTED, false, 0, 4, 0, 4);
    }

    private String ensureStepId(JSONObject step, int index) {
        String id = step.optString("id", "").trim();
        if (!id.isEmpty()) return id;
        id = "draft-step-" + System.currentTimeMillis() + "-" + index;
        try { step.put("id", id); } catch (Exception ignored) { }
        return id;
    }

    private void showVariableBatchEditor(EditText targetValue, Spinner typeSpinner, EditText defaultName) {
        if (targetValue == null) return;
        JSONObject existing = null;
        try { existing = new JSONObject(targetValue.getText().toString().trim()); }
        catch (Exception ignored) { }

        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(14), dp(8), dp(14), dp(8));
        addText(content, "Create typed variables with one row per name. The saved rows feed the existing set_variables runner action.", 12, MUTED, false, 0, 0, 0, 8);
        LinearLayout rows = new LinearLayout(this);
        rows.setOrientation(LinearLayout.VERTICAL);
        content.addView(rows);
        java.util.ArrayList<EditText[]> rowValues = new java.util.ArrayList<>();
        java.util.ArrayList<Spinner> rowTypes = new java.util.ArrayList<>();

        if (existing != null && existing.length() > 0) {
            java.util.Iterator<String> keys = existing.keys();
            while (keys.hasNext()) {
                String name = keys.next();
                Object raw = existing.opt(name);
                String kind = "string";
                String value = "";
                if (raw instanceof JSONObject) {
                    JSONObject spec = (JSONObject) raw;
                    kind = spec.optString("type", "string");
                    Object rawValue = spec.opt("value");
                    value = rawValue == null || rawValue == JSONObject.NULL ? "" : String.valueOf(rawValue);
                } else if (raw instanceof Number) {
                    kind = "number";
                    value = String.valueOf(raw);
                } else if (raw instanceof Boolean) {
                    kind = "boolean";
                    value = String.valueOf(raw);
                } else {
                    value = raw == null || raw == JSONObject.NULL ? "" : String.valueOf(raw);
                }
                addVariableBatchRow(rows, rowValues, rowTypes, name, value, kind);
            }
        }
        if (rowValues.isEmpty()) {
            addVariableBatchRow(rows, rowValues, rowTypes,
                    defaultName == null ? "" : defaultName.getText().toString().trim(),
                    targetValue.getText().toString(), "string");
        }

        Button add = smallButton("Add variable row", false);
        content.addView(add);
        add.setOnClickListener(v -> addVariableBatchRow(rows, rowValues, rowTypes, "", "", "string"));

        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(false);
        scroll.addView(content);
        new AlertDialog.Builder(this).setTitle("Multiple variable assignments").setView(scroll)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Save assignments", (dialog, which) -> {
                    JSONObject output = new JSONObject();
                    java.util.HashSet<String> names = new java.util.HashSet<>();
                    try {
                        for (int i = 0; i < rowValues.size(); i++) {
                            EditText[] pair = rowValues.get(i);
                            String name = pair[0].getText().toString().trim();
                            String value = pair[1].getText().toString();
                            if (name.isEmpty()) {
                                if (value.trim().isEmpty()) continue;
                                toast("Every non-empty row needs a variable name");
                                return;
                            }
                            if (!names.add(name)) {
                                toast("Variable names must be unique: " + name);
                                return;
                            }
                            String kind = String.valueOf(rowTypes.get(i).getSelectedItem());
                            output.put(name, new JSONObject().put("type", kind).put("value", value));
                        }
                        if (output.length() == 0) {
                            toast("Add at least one variable assignment");
                            return;
                        }
                        targetValue.setText(output.toString());
                        selectActionTypeSpinner(typeSpinner, "set_variables");
                        toast("Saved " + output.length() + " variable assignment(s)");
                    } catch (Exception invalid) {
                        toast("Could not create the variable assignment object");
                    }
                }).show();
    }

    private void addVariableBatchRow(LinearLayout rows, java.util.ArrayList<EditText[]> rowValues,
                                     java.util.ArrayList<Spinner> rowTypes,
                                     String name, String value, String type) {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(8), dp(5), dp(8), dp(5));

        LinearLayout fields = new LinearLayout(this);
        fields.setOrientation(LinearLayout.HORIZONTAL);
        EditText nameField = new EditText(this);
        nameField.setSingleLine(true);
        nameField.setTextSize(13);
        nameField.setTextColor(INK);
        nameField.setHint("Variable name");
        nameField.setText(name);
        EditText valueField = new EditText(this);
        valueField.setSingleLine(true);
        valueField.setTextSize(13);
        valueField.setTextColor(INK);
        valueField.setHint("Value");
        valueField.setText(value);
        fields.addView(nameField, new LinearLayout.LayoutParams(0, dp(48), 1f));
        fields.addView(valueField, new LinearLayout.LayoutParams(0, dp(48), 1.2f));
        card.addView(fields);

        LinearLayout controls = new LinearLayout(this);
        controls.setOrientation(LinearLayout.HORIZONTAL);
        Spinner typeSpinner = new Spinner(this);
        String[] types = {"string", "number", "boolean"};
        typeSpinner.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, types));
        setSpinnerValue(typeSpinner, types, type);
        controls.addView(typeSpinner, new LinearLayout.LayoutParams(0, dp(42), 1f));
        Button remove = smallButton("Remove row", false);
        controls.addView(remove, new LinearLayout.LayoutParams(-2, dp(42)));
        card.addView(controls);

        EditText[] pair = new EditText[]{nameField, valueField};
        rowValues.add(pair);
        rowTypes.add(typeSpinner);
        remove.setOnClickListener(v -> {
            rows.removeView(card);
            rowValues.remove(pair);
            rowTypes.remove(typeSpinner);
        });
        rows.addView(card);
    }

    private void showChoiceOptionsEditor(EditText targetValue, Spinner typeSpinner) {
        if (targetValue == null) return;
        JSONArray existing = null;
        try { existing = new JSONArray(targetValue.getText().toString().trim()); }
        catch (Exception ignored) { }

        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(14), dp(8), dp(14), dp(8));
        addText(content, "Build the options list used by choice_dialog or random_from_list.", 12, MUTED, false, 0, 0, 0, 8);
        LinearLayout rows = new LinearLayout(this);
        rows.setOrientation(LinearLayout.VERTICAL);
        content.addView(rows);
        java.util.ArrayList<EditText> options = new java.util.ArrayList<>();
        if (existing != null) {
            for (int i = 0; i < existing.length(); i++) addChoiceOptionRow(rows, options, existing.optString(i, ""));
        } else if (!targetValue.getText().toString().trim().isEmpty()) {
            addChoiceOptionRow(rows, options, targetValue.getText().toString().trim());
        }
        if (options.isEmpty()) addChoiceOptionRow(rows, options, "");

        Button add = smallButton("Add option", false);
        content.addView(add);
        add.setOnClickListener(v -> addChoiceOptionRow(rows, options, ""));
        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(false);
        scroll.addView(content);
        new AlertDialog.Builder(this).setTitle("Choice and random-list options").setView(scroll)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Save options", (dialog, which) -> {
                    JSONArray output = new JSONArray();
                    for (EditText option : options) {
                        String value = option.getText().toString().trim();
                        if (!value.isEmpty()) output.put(value);
                    }
                    if (output.length() == 0) {
                        toast("Add at least one non-empty option");
                        return;
                    }
                    targetValue.setText(output.toString());
                    String selected = typeSpinner == null ? "" : String.valueOf(typeSpinner.getSelectedItem());
                    if (!"choice_dialog".equals(selected) && !"random_from_list".equals(selected)) {
                        selectActionTypeSpinner(typeSpinner, "choice_dialog");
                    }
                    toast("Saved " + output.length() + " choice option(s)");
                }).show();
    }

    private void addChoiceOptionRow(LinearLayout rows, java.util.ArrayList<EditText> options, String value) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        EditText option = new EditText(this);
        option.setSingleLine(true);
        option.setTextSize(13);
        option.setTextColor(INK);
        option.setHint("Choice option");
        option.setText(value);
        row.addView(option, new LinearLayout.LayoutParams(0, dp(46), 1f));
        Button remove = smallButton("Remove", false);
        row.addView(remove, new LinearLayout.LayoutParams(-2, dp(42)));
        options.add(option);
        remove.setOnClickListener(v -> {
            rows.removeView(row);
            options.remove(option);
        });
        rows.addView(row);
    }

    private void selectActionTypeSpinner(Spinner spinner, String type) {
        if (spinner == null) return;
        for (int i = 0; i < ACTION_TYPES.length; i++) {
            if (ACTION_TYPES[i].equals(type)) {
                spinner.setSelection(i);
                return;
            }
        }
    }

    private void showBatchButtonRecognitionEditor() {
        if (selectedStepIds.isEmpty()) { toast("Select button/text recognition actions first"); return; }
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(dp(16), dp(8), dp(16), dp(8));
        addText(form, "Selected action count: " + selectedStepIds.size(), 12, MUTED, true, 0, 0, 0, 8);

        CheckBox applyText = new CheckBox(this); applyText.setText("Update text criterion"); applyText.setTextColor(INK); form.addView(applyText);
        EditText textValue = field(form, "Text to match (blank clears it)", "");
        CheckBox applyId = new CheckBox(this); applyId.setText("Update resource ID"); applyId.setTextColor(INK); form.addView(applyId);
        EditText idValue = field(form, "Resource ID (blank clears it)", "");
        CheckBox applyDescription = new CheckBox(this); applyDescription.setText("Update content description"); applyDescription.setTextColor(INK); form.addView(applyDescription);
        EditText descriptionValue = field(form, "Content description (blank clears it)", "");
        CheckBox applyPackage = new CheckBox(this); applyPackage.setText("Update target app package"); applyPackage.setTextColor(INK); form.addView(applyPackage);
        EditText packageValue = field(form, "Package name (blank clears it)", "");
        CheckBox applyClass = new CheckBox(this); applyClass.setText("Update widget class"); applyClass.setTextColor(INK); form.addView(applyClass);
        EditText classValue = field(form, "Widget class (blank clears it)", "");
        CheckBox applyMode = new CheckBox(this); applyMode.setText("Update exact / partial matching"); applyMode.setTextColor(INK); form.addView(applyMode);
        Spinner modeValue = new Spinner(this);
        String[] modes = {"contains", "equals"};
        modeValue.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, modes));
        form.addView(modeValue);
        CheckBox applyIndex = new CheckBox(this); applyIndex.setText("Update matching result index"); applyIndex.setTextColor(INK); form.addView(applyIndex);
        EditText indexValue = field(form, "Result index (0 = first)", "0");
        addText(form, "Only selected tap/button/text recognition actions are changed. Imported OR-button criteria are updated item-by-item; the original source archive remains untouched.", 11, MUTED, false, 0, 8, 0, 4);

        ScrollView scroll = new ScrollView(this); scroll.setFillViewport(false); scroll.addView(form);
        new AlertDialog.Builder(this).setTitle("Batch edit button recognition").setView(scroll)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Apply", (dialog, which) -> {
                    if (!(applyText.isChecked() || applyId.isChecked() || applyDescription.isChecked()
                            || applyPackage.isChecked() || applyClass.isChecked() || applyMode.isChecked()
                            || applyIndex.isChecked())) {
                        toast("Choose at least one recognition field to update");
                        return;
                    }
                    int changed = 0, skipped = 0;
                    for (int i = 0; i < draftSteps.length(); i++) {
                        JSONObject step = draftSteps.optJSONObject(i);
                        if (step == null || !selectedStepIds.contains(ensureStepId(step, i))) continue;
                        String type = step.optString("type", "");
                        boolean supported = "if_button".equals(type) || "tap_button".equals(type)
                                || "wait_button".equals(type) || "if_text".equals(type)
                                || "tap_text".equals(type) || "wait_text".equals(type);
                        if (!supported) { skipped++; continue; }
                        try {
                            JSONArray criteria = step.optJSONArray("reference_or_button_criteria");
                            if (criteria != null && criteria.length() > 0) {
                                for (int j = 0; j < criteria.length(); j++) {
                                    JSONObject criterion = criteria.optJSONObject(j);
                                    if (criterion == null) continue;
                                    if (applyText.isChecked()) criterion.put("text", textValue.getText().toString());
                                    if (applyId.isChecked()) criterion.put("id", idValue.getText().toString());
                                    if (applyDescription.isChecked()) criterion.put("desc", descriptionValue.getText().toString());
                                    if (applyPackage.isChecked()) criterion.put("packageName", packageValue.getText().toString().trim());
                                    if (applyClass.isChecked()) criterion.put("className", classValue.getText().toString().trim());
                                    if (applyMode.isChecked()) criterion.put("isFullMatch", "equals".equals(String.valueOf(modeValue.getSelectedItem())));
                                    if (applyIndex.isChecked()) criterion.put("clickIndex", clamp(number(indexValue, 0) + 1, 1, 501));
                                }
                            } else {
                                if (applyText.isChecked()) step.put("target", textValue.getText().toString());
                                if (applyId.isChecked()) step.put("view_id", idValue.getText().toString().trim());
                                if (applyDescription.isChecked()) step.put("description", descriptionValue.getText().toString());
                                if (applyPackage.isChecked()) step.put("target_package", packageValue.getText().toString().trim());
                                if (applyClass.isChecked()) step.put("target_class", classValue.getText().toString().trim());
                                if (applyMode.isChecked()) step.put("match_mode", String.valueOf(modeValue.getSelectedItem()));
                                if (applyIndex.isChecked()) step.put("match_index", clamp(number(indexValue, 0), 0, 500));
                            }
                            changed++;
                        } catch (Exception ignored) { skipped++; }
                    }
                    updateStepSummary();
                    toast("Updated button matching on " + changed + " action(s); skipped " + skipped);
                }).show();
    }

    private void showBatchImageRecognitionEditor() {
        if (selectedStepIds.isEmpty()) { toast("Select image/color/OCR recognition actions first"); return; }
        LinearLayout form = new LinearLayout(this);
        form.setOrientation(LinearLayout.VERTICAL);
        form.setPadding(dp(16), dp(8), dp(16), dp(8));
        addText(form, "Selected action count: " + selectedStepIds.size(), 12, MUTED, true, 0, 0, 0, 8);

        CheckBox applyImage = new CheckBox(this); applyImage.setText("Update image template URI"); applyImage.setTextColor(INK); form.addView(applyImage);
        EditText imageValue = field(form, "Image template URI", "");
        CheckBox applyThreshold = new CheckBox(this); applyThreshold.setText("Update image threshold"); applyThreshold.setTextColor(INK); form.addView(applyThreshold);
        EditText thresholdValue = field(form, "Threshold (0.0–1.0)", "0.88");
        CheckBox applyColor = new CheckBox(this); applyColor.setText("Update color value"); applyColor.setTextColor(INK); form.addView(applyColor);
        EditText colorValue = field(form, "Color value (hex)", "#FFFFFF");
        CheckBox applyTolerance = new CheckBox(this); applyTolerance.setText("Update color tolerance"); applyTolerance.setTextColor(INK); form.addView(applyTolerance);
        EditText toleranceValue = field(form, "Color tolerance (0–255)", "30");
        CheckBox applyPrecision = new CheckBox(this); applyPrecision.setText("Update recognition precision"); applyPrecision.setTextColor(INK); form.addView(applyPrecision);
        Spinner precisionValue = new Spinner(this);
        String[] precisionModes = {"balanced", "fast", "accurate"};
        precisionValue.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, precisionModes));
        form.addView(precisionValue);
        CheckBox applyRepeatMode = new CheckBox(this); applyRepeatMode.setText("Update recognition repeat mode"); applyRepeatMode.setTextColor(INK); form.addView(applyRepeatMode);
        Spinner repeatModeValue = new Spinner(this);
        String[] repeatModes = {"once", "until_success", "repeat_all_any", "repeat_all_every"};
        repeatModeValue.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, repeatModes));
        form.addView(repeatModeValue);
        CheckBox applyRepeatCount = new CheckBox(this); applyRepeatCount.setText("Update recognition repeat count"); applyRepeatCount.setTextColor(INK); form.addView(applyRepeatCount);
        EditText repeatCountValue = field(form, "Recognition repeat count (1–50)", "3");
        CheckBox applyRegion = new CheckBox(this); applyRegion.setText("Update / clear recognition rectangle"); applyRegion.setTextColor(INK); form.addView(applyRegion);
        EditText leftValue = field(form, "Region left (0 clears the full-screen region)", "0");
        EditText topValue = field(form, "Region top", "0");
        EditText rightValue = field(form, "Region right", "0");
        EditText bottomValue = field(form, "Region bottom", "0");
        Button pickRegion = smallButton("Select recognition area on screen", false); form.addView(pickRegion);
        pickRegion.setOnClickListener(v -> {
            applyRegion.setChecked(true);
            beginScreenAreaPick("Select batch recognition area", null, null, null, null,
                    leftValue, topValue, rightValue, bottomValue);
        });
        addText(form, "Only compatible selected image/color/OCR actions are changed. The region applies to local recognition; no screenshot is uploaded.", 11, MUTED, false, 0, 8, 0, 4);

        ScrollView scroll = new ScrollView(this); scroll.setFillViewport(false); scroll.addView(form);
        new AlertDialog.Builder(this).setTitle("Batch edit image / color recognition").setView(scroll)
                .setNegativeButton("Cancel", null)
                .setPositiveButton("Apply", (dialog, which) -> {
                    if (!(applyImage.isChecked() || applyThreshold.isChecked() || applyColor.isChecked()
                            || applyTolerance.isChecked() || applyPrecision.isChecked()
                            || applyRepeatMode.isChecked() || applyRepeatCount.isChecked() || applyRegion.isChecked())) {
                        toast("Choose at least one recognition field to update");
                        return;
                    }
                    int changed = 0, skipped = 0;
                    for (int i = 0; i < draftSteps.length(); i++) {
                        JSONObject step = draftSteps.optJSONObject(i);
                        if (step == null || !selectedStepIds.contains(ensureStepId(step, i))) continue;
                        String type = step.optString("type", "");
                        boolean image = "if_image".equals(type) || "tap_image".equals(type);
                        boolean color = "if_color".equals(type) || "tap_color".equals(type);
                        boolean ocr = "if_ocr_text".equals(type) || "tap_ocr_text".equals(type);
                        if (!(image || color || ocr)) { skipped++; continue; }
                        try {
                            if (applyImage.isChecked() && image) step.put("image_uri", imageValue.getText().toString().trim());
                            if (applyThreshold.isChecked() && image) step.put("threshold", Math.max(0.0, Math.min(1.0, parseDouble(thresholdValue.getText().toString(), 0.88))));
                            if (applyColor.isChecked() && color) step.put("color", colorValue.getText().toString().trim());
                            if (applyTolerance.isChecked() && color) step.put("tolerance", clamp(number(toleranceValue, 30), 0, 255));
                            if (applyPrecision.isChecked()) step.put("recognition_precision", String.valueOf(precisionValue.getSelectedItem()));
                            if (applyRepeatMode.isChecked()) step.put("recognition_repeat_mode", String.valueOf(repeatModeValue.getSelectedItem()));
                            if (applyRepeatCount.isChecked()) step.put("recognition_repeat_count", clamp(number(repeatCountValue, 3), 1, 50));
                            if (applyRegion.isChecked()) {
                                int left = clamp(number(leftValue, 0), 0, 20000);
                                int top = clamp(number(topValue, 0), 0, 20000);
                                int right = clamp(number(rightValue, 0), 0, 20000);
                                int bottom = clamp(number(bottomValue, 0), 0, 20000);
                                if (right > left && bottom > top) {
                                    step.put("recognition_region", new JSONObject().put("left", left).put("top", top).put("right", right).put("bottom", bottom));
                                } else {
                                    step.remove("recognition_region");
                                }
                            }
                            changed++;
                        } catch (Exception ignored) { skipped++; }
                    }
                    updateStepSummary();
                    toast("Updated visual recognition on " + changed + " action(s); skipped " + skipped);
                }).show();
    }

    private void applyBatchStepValue(String key, int value) {
        if (selectedStepIds.isEmpty()) { toast("Select at least one action"); return; }
        int changed = 0;
        for (int i = 0; i < draftSteps.length(); i++) {
            JSONObject step = draftSteps.optJSONObject(i);
            if (step == null || !selectedStepIds.contains(ensureStepId(step, i))) continue;
            try { step.put(key, value); changed++; } catch (Exception ignored) { }
        }
        updateStepSummary();
        toast("Updated " + key.replace('_', ' ') + " on " + changed + " selected action(s)");
    }

    private void setSelectedActionsEnabled(boolean enabled) {
        if (selectedStepIds.isEmpty()) { toast("Select at least one action"); return; }
        int changed = 0;
        for (int i = 0; i < draftSteps.length(); i++) {
            JSONObject step = draftSteps.optJSONObject(i);
            if (step == null || !selectedStepIds.contains(ensureStepId(step, i))) continue;
            try { step.put("enabled", enabled); changed++; } catch (Exception ignored) { }
        }
        updateStepSummary();
        toast((enabled ? "Enabled " : "Disabled ") + changed + " selected action(s)");
    }

    private void deleteSelectedSteps() {
        JSONArray next = new JSONArray();
        int removed = 0;
        for (int i = 0; i < draftSteps.length(); i++) {
            JSONObject step = draftSteps.optJSONObject(i);
            if (step == null) continue;
            String id = ensureStepId(step, i);
            if (selectedStepIds.contains(id)) { removed++; continue; }
            next.put(step);
        }
        selectedStepIds.clear();
        draftSteps = next;
        updateStepSummary();
        toast("Deleted " + removed + " selected action(s)");
    }

    private void toggleStepEnabled(int index) {
        JSONObject step = draftSteps.optJSONObject(index);
        if (step == null) return;
        try {
            step.put("enabled", !step.optBoolean("enabled", true));
            updateStepSummary();
            toast(step.optBoolean("enabled", true) ? "Action enabled" : "Action disabled");
        } catch (Exception ignored) { toast("Could not change action state"); }
    }

    private void chooseGroupFromSavedTask(EditText groupNameField) {
        JSONArray allTasks = TaskStore.tasks(this);
        java.util.ArrayList<JSONObject> validTasks = new java.util.ArrayList<>();
        java.util.ArrayList<String> labels = new java.util.ArrayList<>();
        for (int i = 0; i < allTasks.length(); i++) {
            JSONObject task = allTasks.optJSONObject(i);
            if (task == null) continue;
            JSONArray steps = task.optJSONArray("steps");
            if (steps == null || steps.length() == 0) continue;
            java.util.LinkedHashSet<String> groups = new java.util.LinkedHashSet<>();
            for (int j = 0; j < steps.length(); j++) {
                JSONObject step = steps.optJSONObject(j);
                if (step != null) { String g = step.optString("group_name", "").trim(); if (!g.isEmpty()) groups.add(g); }
            }
            if (!groups.isEmpty()) { validTasks.add(task); labels.add(task.optString("name", "Untitled automation") + "  ·  " + groups.size() + " groups"); }
        }
        if (validTasks.isEmpty()) { toast("No saved automations contain named action groups"); return; }
        new AlertDialog.Builder(this).setTitle("Choose an automation")
                .setItems(labels.toArray(new String[0]), (dialog, which) -> {
                    JSONObject sourceTask = validTasks.get(which);
                    JSONArray sourceSteps = sourceTask.optJSONArray("steps");
                    java.util.LinkedHashSet<String> groups = new java.util.LinkedHashSet<>();
                    if (sourceSteps != null) for (int i = 0; i < sourceSteps.length(); i++) {
                        JSONObject step = sourceSteps.optJSONObject(i);
                        if (step != null) { String g = step.optString("group_name", "").trim(); if (!g.isEmpty()) groups.add(g); }
                    }
                    String[] groupNames = groups.toArray(new String[0]);
                    new AlertDialog.Builder(this).setTitle("Choose an action group")
                            .setItems(groupNames, (d, groupIndex) -> {
                                String group = groupNames[groupIndex];
                                JSONArray selected = new JSONArray();
                                for (int i = 0; i < sourceSteps.length(); i++) {
                                    JSONObject step = sourceSteps.optJSONObject(i);
                                    if (step != null && step.optString("group_name").equals(group)) selected.put(step);
                                }
                                appendImportedSteps(selected, group, groupNameField);
                            }).setNegativeButton("Cancel", null).show();
                }).setNegativeButton("Cancel", null).show();
    }

    private void appendImportedSteps(JSONArray source, String groupName, EditText groupNameField) {
        if (source == null || source.length() == 0) { toast("The selected group is empty"); return; }
        if (draftSteps.length() + source.length() > 2000) { toast("Import would exceed the 2,000-action editor limit"); return; }
        try {
            long stamp = System.currentTimeMillis();
            for (int i = 0; i < source.length(); i++) {
                JSONObject original = source.optJSONObject(i);
                if (original == null) continue;
                JSONObject copy = new JSONObject(original.toString());
                copy.put("id", "step-import-" + stamp + "-" + i).put("group_name", groupName);
                draftSteps.put(copy);
            }
            if (groupNameField != null) groupNameField.setText(groupName);
            updateStepSummary(); toast("Imported " + source.length() + " actions from " + groupName);
        } catch (Exception e) { toast("Could not import action group"); }
    }

    private void saveCurrentGroupTemplate(String requestedName) {
        String groupName = requestedName == null ? "" : requestedName.trim();
        if (groupName.isEmpty()) { toast("Enter an action group name first"); return; }
        JSONArray selected = new JSONArray();
        for (int i = 0; i < draftSteps.length(); i++) {
            JSONObject step = draftSteps.optJSONObject(i);
            if (step != null && step.optString("group_name").equalsIgnoreCase(groupName)) selected.put(step);
        }
        if (selected.length() == 0) { toast("No actions use that group name; apply the group first"); return; }
        try {
            TaskStore.saveActionGroupTemplate(this, groupName, selected);
            toast("Saved " + selected.length() + " actions as a reusable template");
        } catch (Exception e) { toast(e.getMessage() == null ? "Could not save group template" : e.getMessage()); }
    }

    private void chooseActionGroupTemplate(boolean delete, EditText groupNameField) {
        JSONArray templates = TaskStore.actionGroupTemplates(this);
        if (templates.length() == 0) { toast("No saved action-group templates yet"); return; }
        java.util.ArrayList<JSONObject> valid = new java.util.ArrayList<>();
        java.util.ArrayList<String> labels = new java.util.ArrayList<>();
        for (int i = 0; i < templates.length(); i++) {
            JSONObject item = templates.optJSONObject(i);
            if (item == null || item.optJSONArray("steps") == null) continue;
            valid.add(item);
            labels.add(item.optString("name", "Action group") + "  ·  " + item.optJSONArray("steps").length() + " actions");
        }
        if (valid.isEmpty()) { toast("No valid saved templates"); return; }
        new AlertDialog.Builder(this).setTitle(delete ? "Delete action group template" : "Import action group")
                .setItems(labels.toArray(new String[0]), (dialog, which) -> {
                    JSONObject selected = valid.get(which);
                    String id = selected.optString("id");
                    String name = selected.optString("name", "Imported group");
                    if (delete) {
                        new AlertDialog.Builder(this).setTitle("Delete " + name + "?")
                                .setMessage("This removes the reusable template only. Existing automations are unchanged.")
                                .setNegativeButton("Cancel", null)
                                .setPositiveButton("Delete", (d, w) -> { TaskStore.deleteActionGroupTemplate(this, id); toast("Template deleted"); })
                                .show();
                        return;
                    }
                    JSONArray source = selected.optJSONArray("steps");
                    if (source == null || source.length() == 0) { toast("Template contains no actions"); return; }
                    appendImportedSteps(source, name, groupNameField);
                }).setNegativeButton("Cancel", null).show();
    }

    private void showGesturePreview(JSONObject step) {
        GesturePreviewView view = new GesturePreviewView(this, step);
        new AlertDialog.Builder(this).setTitle("Gesture preview · " + friendlyAction(step.optString("type")))
                .setView(view).setPositiveButton("Close", null).show();
    }

    private final class GesturePreviewView extends View {
        private final JSONObject step;
        private final android.graphics.Paint paint = new android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG);
        private final int screenWidth;
        private final int screenHeight;
        private final int[] palette = {0xff655bd2, 0xffe18b43, 0xff299b83, 0xffd45c83, 0xff467fc3};
        GesturePreviewView(android.content.Context context, JSONObject value) {
            super(context); step = value;
            screenWidth = Math.max(1, value.optInt("screen_width_px", getResources().getDisplayMetrics().widthPixels));
            screenHeight = Math.max(1, value.optInt("screen_height_px", getResources().getDisplayMetrics().heightPixels));
            setMinimumWidth(dp(280)); setMinimumHeight(dp(320));
        }
        @Override protected void onDraw(android.graphics.Canvas canvas) {
            super.onDraw(canvas); float pad = dp(22), w = getWidth() - pad * 2, h = getHeight() - pad * 2;
            float scale = Math.min(w / screenWidth, h / screenHeight); float dw = screenWidth * scale, dh = screenHeight * scale;
            float left = (getWidth() - dw) / 2f, top = (getHeight() - dh) / 2f;
            paint.setColor(0xfff2f2f8); paint.setStyle(android.graphics.Paint.Style.FILL); canvas.drawRoundRect(left, top, left + dw, top + dh, dp(16), dp(16), paint);
            paint.setColor(0xffc8c8d7); paint.setStyle(android.graphics.Paint.Style.STROKE); paint.setStrokeWidth(dp(1)); canvas.drawRoundRect(left, top, left + dw, top + dh, dp(16), dp(16), paint); paint.setStyle(android.graphics.Paint.Style.FILL);
            String type = step.optString("type");
            drawRecognitionOverlay(canvas, left, top, scale, dw, dh, type);
            if ("tap".equals(type) || "long_press".equals(type)) {
                JSONArray recordedPaths = step.optJSONArray("fingers");
                boolean drewRecordedPath = false;
                if (recordedPaths != null) for (int i = 0; i < recordedPaths.length(); i++) {
                    JSONObject recordedFinger = recordedPaths.optJSONObject(i);
                    JSONArray recordedPoints = recordedFinger == null ? null : recordedFinger.optJSONArray("points");
                    if (recordedPoints != null && recordedPoints.length() > 0) {
                        linePoints(canvas, left, top, scale, recordedPoints, palette[i % palette.length]);
                        drewRecordedPath = true;
                    }
                }
                if (!drewRecordedPath) dot(canvas, left, top, scale, step.optInt("x"), step.optInt("y"), palette[0]);
            } else if ("multi_tap".equals(type)) {
                JSONArray points = step.optJSONArray("points");
                if (points != null && points.length() > 0) {
                    for (int i = 0; i < points.length(); i++) { JSONObject pt = points.optJSONObject(i); if (pt != null) dot(canvas, left, top, scale, pt.optInt("x"), pt.optInt("y"), palette[i % palette.length]); }
                } else {
                    JSONArray recordedFingers = step.optJSONArray("fingers");
                    if (recordedFingers != null) for (int i = 0; i < recordedFingers.length(); i++) {
                        JSONObject finger = recordedFingers.optJSONObject(i);
                        JSONArray fingerPoints = finger == null ? null : finger.optJSONArray("points");
                        JSONObject point = fingerPoints == null ? null : fingerPoints.optJSONObject(0);
                        if (point != null) dot(canvas, left, top, scale, point.optInt("x"), point.optInt("y"), palette[i % palette.length]);
                    }
                }
            } else if ("multi_swipe".equals(type)) {
                JSONArray paths = step.optJSONArray("fingers");
                if (paths != null) for (int i = 0; i < paths.length(); i++) {
                    JSONObject path = paths.optJSONObject(i);
                    if (path == null) continue;
                    JSONArray recordedPoints = path.optJSONArray("points");
                    if (recordedPoints != null && recordedPoints.length() > 0)
                        linePoints(canvas, left, top, scale, recordedPoints, palette[i % palette.length]);
                    else line(canvas, left, top, scale, path.optInt("x"), path.optInt("y"), path.optInt("x2"), path.optInt("y2"), palette[i % palette.length]);
                }
            } else if ("swipe".equals(type) || "scroll".equals(type)) {
                line(canvas, left, top, scale, step.optInt("x"), step.optInt("y"), step.optInt("x2"), step.optInt("y2"), palette[0]);
            } else if (ActionPreviewPolicy.isAreaGesture(type)) {
                drawAreaGesture(canvas, left, top, scale, step.optInt("x"), step.optInt("y"),
                        step.optInt("x2"), step.optInt("y2"));
            } else if (ActionPreviewPolicy.isRecognitionAction(type)) {
                paint.setColor(0xff655bd2);
                paint.setTextSize(dp(10));
                String targetLabel;
                String category = ActionPreviewPolicy.category(type);
                if ("ACCESSIBILITY_NODE".equals(category)) targetLabel = "Accessibility node action";
                else if ("ACCESSIBILITY_MATCH".equals(category)) targetLabel = "Text / accessibility match";
                else targetLabel = "Image / color / OCR recognition";
                canvas.drawText(targetLabel, left + dp(8), top + dp(18), paint);
            } else if (ActionPreviewPolicy.isGestureAction(type)) {
                dot(canvas, left, top, scale, step.optInt("x"), step.optInt("y"), palette[0]);
                if ("double_tap".equals(type)) dot(canvas, left, top, scale, step.optInt("x") + 12, step.optInt("y") + 12, palette[1]);
            } else {
                drawActionCategory(canvas, left, top, dw, dh, type);
            }
        }
        private void drawActionCategory(android.graphics.Canvas canvas, float left, float top,
                                        float displayWidth, float displayHeight, String type) {
            String category = ActionPreviewPolicy.categoryLabel(type);
            String actionLabel = step.optString("preview_label", type.replace('_', ' '));
            if (actionLabel.length() > 30) actionLabel = actionLabel.substring(0, 27) + "...";
            float centerX = left + displayWidth / 2f;
            float centerY = top + displayHeight / 2f;
            paint.setColor(0xff655bd2);
            paint.setStyle(android.graphics.Paint.Style.STROKE);
            paint.setStrokeWidth(dp(2));
            canvas.drawRoundRect(centerX - dp(38), centerY - dp(38), centerX + dp(38), centerY + dp(38),
                    dp(18), dp(18), paint);
            paint.setStyle(android.graphics.Paint.Style.FILL);
            paint.setTextSize(dp(10));
            float categoryWidth = paint.measureText(category);
            canvas.drawText(category, Math.max(left + dp(6), centerX - categoryWidth / 2f),
                    centerY + dp(54), paint);
            paint.setTextSize(dp(11));
            float actionWidth = paint.measureText(actionLabel);
            canvas.drawText(actionLabel, Math.max(left + dp(6), centerX - actionWidth / 2f),
                    centerY + dp(72), paint);
            paint.setTextSize(dp(9));
            canvas.drawText("No touch coordinates", left + dp(8), top + dp(16), paint);
        }
        private void drawRecognitionOverlay(android.graphics.Canvas canvas, float left, float top,
                                            float scale, float displayWidth, float displayHeight, String type) {
            JSONObject region = step.optJSONObject("recognition_region");
            boolean full = step.optBoolean("preview_full_screen_recognition", false)
                    || (region == null && ActionPreviewPolicy.requiresScreenRegion(type));
            float x1 = 0, y1 = 0, x2 = screenWidth, y2 = screenHeight;
            if (region != null) {
                x1 = region.optInt("left", 0); y1 = region.optInt("top", 0);
                x2 = region.optInt("right", 0); y2 = region.optInt("bottom", 0);
                if (!(x2 > x1 && y2 > y1)) full = ActionPreviewPolicy.requiresScreenRegion(type);
            }
            if (!full && region == null) return;
            if (full) { x1 = 0; y1 = 0; x2 = screenWidth; y2 = screenHeight; }
            float l = left + Math.max(0, Math.min(screenWidth, x1)) * scale;
            float t = top + Math.max(0, Math.min(screenHeight, y1)) * scale;
            float r = left + Math.max(0, Math.min(screenWidth, x2)) * scale;
            float b = top + Math.max(0, Math.min(screenHeight, y2)) * scale;
            if (r <= l || b <= t) return;
            paint.setColor(0x25655bd2);
            paint.setStyle(android.graphics.Paint.Style.FILL);
            canvas.drawRoundRect(l, t, r, b, dp(5), dp(5), paint);
            paint.setColor(0xff655bd2);
            paint.setStyle(android.graphics.Paint.Style.STROKE);
            paint.setStrokeWidth(dp(2));
            canvas.drawRoundRect(l, t, r, b, dp(5), dp(5), paint);
            paint.setStyle(android.graphics.Paint.Style.FILL);
            paint.setTextSize(dp(10));
            String searchLabel;
            if (ActionPreviewPolicy.isNodeAction(type)) searchLabel = full ? "Node target · full screen" : "Node target · selected area";
            else if ("ACCESSIBILITY_MATCH".equals(ActionPreviewPolicy.category(type)))
                searchLabel = full ? "Accessibility match · full screen" : "Accessibility match · selected area";
            else searchLabel = full ? "Visual recognition · full screen" : "Visual recognition · selected area";
            canvas.drawText(searchLabel, l + dp(5), Math.min(b - dp(4), t + dp(15)), paint);
        }
        private void drawAreaGesture(android.graphics.Canvas canvas, float left, float top, float scale,
                                     int x1, int y1, int x2, int y2) {
            float l = left + Math.min(x1, x2) * scale;
            float t = top + Math.min(y1, y2) * scale;
            float r = left + Math.max(x1, x2) * scale;
            float b = top + Math.max(y1, y2) * scale;
            paint.setColor(0x25339b83);
            paint.setStyle(android.graphics.Paint.Style.FILL);
            canvas.drawRect(l, t, r, b, paint);
            paint.setColor(0xff299b83);
            paint.setStyle(android.graphics.Paint.Style.STROKE);
            paint.setStrokeWidth(dp(2));
            canvas.drawRect(l, t, r, b, paint);
            paint.setStyle(android.graphics.Paint.Style.FILL);
            dot(canvas, left, top, scale, (x1 + x2) / 2, (y1 + y2) / 2, palette[1]);
        }
        private void dot(android.graphics.Canvas c, float l, float t, float s, int x, int y, int color) { float px=l+x*s, py=t+y*s; paint.setColor(color); c.drawCircle(px, py, dp(7), paint); paint.setColor(0xffffffff); c.drawCircle(px, py, dp(2), paint); }
        private void line(android.graphics.Canvas c, float l, float t, float s, int x1, int y1, int x2, int y2, int color) { float ax=l+x1*s, ay=t+y1*s, bx=l+x2*s, by=t+y2*s; paint.setColor(color); paint.setStyle(android.graphics.Paint.Style.STROKE); paint.setStrokeWidth(dp(3)); c.drawLine(ax, ay, bx, by, paint); paint.setStyle(android.graphics.Paint.Style.FILL); c.drawCircle(ax, ay, dp(6), paint); c.drawCircle(bx, by, dp(7), paint); }
        private void linePoints(android.graphics.Canvas c, float l, float t, float s, JSONArray points, int color) {
            android.graphics.Path path = new android.graphics.Path();
            float firstX = 0f, firstY = 0f, lastX = 0f, lastY = 0f;
            boolean started = false;
            for (int i = 0; i < points.length(); i++) {
                JSONObject point = points.optJSONObject(i); if (point == null) continue;
                float x = l + point.optInt("x", 0) * s, y = t + point.optInt("y", 0) * s;
                if (!started) { firstX = x; firstY = y; path.moveTo(x, y); started = true; }
                else path.lineTo(x, y);
                lastX = x; lastY = y;
            }
            if (!started) return;
            paint.setColor(color); paint.setStyle(android.graphics.Paint.Style.STROKE); paint.setStrokeWidth(dp(3)); c.drawPath(path, paint);
            paint.setStyle(android.graphics.Paint.Style.FILL); c.drawCircle(firstX, firstY, dp(6), paint); c.drawCircle(lastX, lastY, dp(7), paint);
        }
    }

    private String friendlyAction(String type) {
        for (int i = 0; i < ACTION_TYPES.length; i++) if (ACTION_TYPES[i].equals(type)) return ACTION_LABELS[i];
        return type;
    }
    private void editStepJson(int index) {
        editStepJson(index, draftSteps, null, "Edit action " + (index + 1));
    }

    /** Reusable full-featured editor for both top-level and nested follow-up actions. */
    private void editStepJson(int index, JSONArray collection, FollowupSave followupSave, String dialogTitle) {
        JSONObject original = collection == null ? null : collection.optJSONObject(index); if (original == null) return;
        LinearLayout form = new LinearLayout(this); form.setOrientation(LinearLayout.VERTICAL); form.setPadding(dp(8), dp(6), dp(8), dp(6));
        Spinner typeSelect = new Spinner(this); typeSelect.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, ACTION_LABELS));
        for (int i = 0; i < ACTION_TYPES.length; i++) if (ACTION_TYPES[i].equals(original.optString("type"))) { typeSelect.setSelection(i); break; }
        form.addView(typeSelect, new LinearLayout.LayoutParams(-1, dp(46)));
        if (original.has("reference_warning") || original.has("reference_source")) {
            String warning = original.optString("reference_warning", "Original reference action data is preserved below.");
            TextView referenceNotice = new TextView(this); referenceNotice.setText(warning); referenceNotice.setTextColor(Color.rgb(165, 100, 32)); referenceNotice.setTextSize(12); referenceNotice.setPadding(dp(8), dp(8), dp(8), dp(8)); form.addView(referenceNotice);
            if (original.has("reference_source")) {
                Button sourceButton = smallButton("View original reference action data", false); form.addView(sourceButton);
                sourceButton.setOnClickListener(v -> {
                    try {
                        TextView dump = new TextView(this); dump.setText(original.getJSONObject("reference_source").toString(2)); dump.setTextIsSelectable(true); dump.setTextSize(11); dump.setTextColor(INK); dump.setPadding(dp(12), dp(12), dp(12), dp(12));
                        ScrollView scroller = new ScrollView(this); scroller.addView(dump);
                        new AlertDialog.Builder(this).setTitle("Original action record").setView(scroller).setPositiveButton("Close", null).show();
                    } catch (Exception ignored) { toast("Original action data is unavailable"); }
                });
            }
        }

        LinearLayout basic = collapsibleSection(form, "Target, position and timing", true);
        LinearLayout recognition = collapsibleSection(form, "Recognition and element matching", false);
        LinearLayout variables = collapsibleSection(form, "Variables and counters", false);
        LinearLayout logic = collapsibleSection(form, "Conditions, retries and branches", false);
        LinearLayout followups = collapsibleSection(form, "Follow-up sequences", false);
        LinearLayout advanced = collapsibleSection(form, "Advanced integration and recording", false);

        EditText targetValue = field(basic, "Target / text / URL / package / task ID", original.optString("target", ""));
        EditText groupValue = field(basic, "Action group", original.optString("group_name", ""));
        EditText xValue = field(basic, "X / left", String.valueOf(original.optInt("x", 540)));
        EditText yValue = field(basic, "Y / top", String.valueOf(original.optInt("y", 960)));
        EditText x2Value = field(basic, "End X / width", String.valueOf(original.optInt("x2", 700)));
        EditText y2Value = field(basic, "End Y / height", String.valueOf(original.optInt("y2", 1200)));
        EditText beforeValue = field(basic, "Delay before action (ms)", String.valueOf(original.optInt("before_delay_ms", 0)));
        EditText delayValue = field(basic, "Delay after action (ms)", String.valueOf(original.optInt("delay_ms", TaskStore.defaultActionDelayMs(this))));
        EditText durationValue = field(basic, "Duration / timeout (ms)", String.valueOf(original.optInt("duration_ms", TaskStore.defaultSwipeDurationMs(this))));
        EditText actionRepeatCountValue = field(basic, "Action repeat count (1–100)", String.valueOf(original.optInt("repeat_count", 1)));
        EditText promptTimeoutValue = field(basic, "Manual input / choice auto-continue seconds (0 disables, max 600)", String.valueOf(original.optInt("prompt_timeout_seconds", 30)));
        EditText minValue = field(basic, "Minimum interval (ms)", String.valueOf(original.optInt("min_ms", TaskStore.defaultRandomWaitMinMs(this))));
        EditText maxValue = field(basic, "Maximum interval (ms)", String.valueOf(original.optInt("max_ms", TaskStore.defaultRandomWaitMaxMs(this))));
        EditText countValue = field(basic, "Repeat / loop count", String.valueOf(original.optInt("count", TaskStore.defaultRepeatClickCount(this))));
        EditText points = field(basic, "Multi-touch points x,y;x,y", pointsToCsv(original.optJSONArray("points")));
        EditText fingers = field(basic, "Multi-finger paths x,y>x,y|...", fingersToCsv(original.optJSONArray("fingers")));

        EditText viewIdValue = field(recognition, "Button resource ID", original.optString("view_id", ""));
        EditText descValue = field(recognition, "Content description", original.optString("description", ""));
        EditText packageMatchValue = field(recognition, "Target app package (optional)", original.optString("target_package", ""));
        EditText classMatchValue = field(recognition, "Target widget class (optional)", original.optString("target_class", ""));
        EditText matchIndexValue = field(recognition, "Match index", String.valueOf(original.optInt("match_index", 0)));
        Button pickButton = smallButton("Pick button/control from screen", false); recognition.addView(pickButton);
        pickButton.setOnClickListener(v -> beginAccessibilityPick(false, targetValue, viewIdValue, descValue, packageMatchValue, classMatchValue, xValue, yValue));
        Button pickInput = smallButton("Pick input field from screen", false); recognition.addView(pickInput);
        pickInput.setOnClickListener(v -> beginAccessibilityPick(true, targetValue, viewIdValue, descValue, packageMatchValue, classMatchValue, xValue, yValue));
        Spinner matchMode = new Spinner(this); String[] matchModes = {"contains", "equals", "starts_with", "ends_with"}; matchMode.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, matchModes)); setSpinnerValue(matchMode, matchModes, original.optString("match_mode", "contains")); recognition.addView(matchMode);
        EditText imageValue = field(recognition, "Image template URI", original.optString("image_uri", ""));
        EditText colorValue = field(recognition, "Color value", original.optString("color", "#FFFFFF"));
        EditText toleranceValue = field(recognition, "Color tolerance", String.valueOf(original.optInt("tolerance", 30)));
        EditText thresholdValue = field(recognition, "Image threshold", String.valueOf(original.optDouble("threshold", 0.88)));
        JSONObject savedRegion = original.optJSONObject("recognition_region");
        EditText regionLeftValue = field(recognition, "Recognition area left", String.valueOf(savedRegion == null ? 0 : savedRegion.optInt("left", 0)));
        EditText regionTopValue = field(recognition, "Recognition area top", String.valueOf(savedRegion == null ? 0 : savedRegion.optInt("top", 0)));
        EditText regionRightValue = field(recognition, "Recognition area right", String.valueOf(savedRegion == null ? 0 : savedRegion.optInt("right", 0)));
        EditText regionBottomValue = field(recognition, "Recognition area bottom", String.valueOf(savedRegion == null ? 0 : savedRegion.optInt("bottom", 0)));
        Button pickRecognitionAreaEdit = smallButton("Select recognition area on screen", false); recognition.addView(pickRecognitionAreaEdit);
        pickRecognitionAreaEdit.setOnClickListener(v -> beginScreenAreaPick("Select visual recognition area", null, null, null, null,
                regionLeftValue, regionTopValue, regionRightValue, regionBottomValue));
        addText(recognition, "Leave all four bounds at zero to search the full screen. Otherwise the selected rectangle is used for OCR, color and image matching.", 11, MUTED, false, 0, 2, 0, 6);
        EditText widthValue = field(recognition, "Recognition region width", String.valueOf(original.optInt("width", 120)));
        EditText heightValue = field(recognition, "Recognition region height", String.valueOf(original.optInt("height", 120)));
        EditText repeatRecognition = field(recognition, "Recognition repeat count", String.valueOf(original.optInt("recognition_repeat_count", 3)));
        Spinner precision = new Spinner(this); String[] precisionModes = {"balanced", "fast", "accurate"}; precision.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, precisionModes)); setSpinnerValue(precision, precisionModes, original.optString("recognition_precision", "balanced")); recognition.addView(precision);
        Spinner repeatMode = new Spinner(this); String[] repeatModes = {"once", "until_success", "repeat_all_any", "repeat_all_every"}; repeatMode.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, repeatModes)); setSpinnerValue(repeatMode, repeatModes, original.optString("recognition_repeat_mode", "once")); recognition.addView(repeatMode);

        EditText variableNameValue = field(variables, "Variable name / output", original.optString("var_name", "result"));
        EditText variableTextValue = field(variables, "Value / expression / text", original.optString("value", ""));
        Button editBatchVariables = smallButton("Edit multiple variable assignments", false); variables.addView(editBatchVariables);
        editBatchVariables.setOnClickListener(v -> showVariableBatchEditor(variableTextValue, typeSelect, variableNameValue));
        Button editChoiceOptions = smallButton("Edit choice / random-list options", false); variables.addView(editChoiceOptions);
        editChoiceOptions.setOnClickListener(v -> showChoiceOptionsEditor(variableTextValue, typeSelect));
        CheckBox useVariableOptionsValue = new CheckBox(this);
        useVariableOptionsValue.setText("Read choice options from a named variable's options");
        useVariableOptionsValue.setTextColor(INK);
        useVariableOptionsValue.setChecked(original.optBoolean("use_variable_options", false));
        variables.addView(useVariableOptionsValue);
        EditText choiceSourceVariableValue = field(variables, "Choice options source variable", original.optString("choice_source_variable", ""));
        EditText counterKeyValue = field(variables, "Counter key", original.optString("counter_key", "main"));
        EditText counterAmount = field(variables, "Counter amount", original.optString("counter_amount_expression", "1"));
        Spinner counterOperation = new Spinner(this); String[] counterOps = {"count", "read", "increment", "decrement", "add", "subtract", "set", "reset", "start", "pause", "resume", "stop"}; counterOperation.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, counterOps)); setSpinnerValue(counterOperation, counterOps, original.optString("counter_operation", "read")); variables.addView(counterOperation);
        Spinner counterScope = new Spinner(this); String[] scopes = {"task", "global"}; counterScope.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, scopes)); setSpinnerValue(counterScope, scopes, original.optString("counter_scope", "task")); variables.addView(counterScope);
        Spinner counterUnit = new Spinner(this); String[] units = {"milliseconds", "seconds", "minutes", "hours"}; counterUnit.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, units)); setSpinnerValue(counterUnit, units, original.optString("counter_unit", "seconds")); variables.addView(counterUnit);
        Spinner valueType = new Spinner(this); String[] valueTypes = {"string", "number", "boolean"}; valueType.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, valueTypes)); setSpinnerValue(valueType, valueTypes, original.optString("value_type", "string")); variables.addView(valueType);

        Spinner failureMode = new Spinner(this); String[] failureModes = {"continue", "stop", "jump", "retry"}; failureMode.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, failureModes)); setSpinnerValue(failureMode, failureModes, original.optString("on_fail", "continue")); logic.addView(failureMode);
        EditText retryCountValue = field(logic, "Retry count", String.valueOf(original.optInt("retry_count", 1)));
        EditText retryDelayValue = field(logic, "Retry delay (ms)", String.valueOf(original.optInt("retry_delay_ms", 700)));
        EditText jumpValue = field(logic, "Jump target step (0-based)", String.valueOf(original.optInt("to_step", 0)));
        EditText successJumpValue = field(logic, "Success jump target (optional)", original.has("success_to_step") ? String.valueOf(original.optInt("success_to_step")) : "");
        EditText failJumpValue = field(logic, "Failure jump target (optional)", original.has("fail_to_step") ? String.valueOf(original.optInt("fail_to_step")) : "");
        EditText successSkipValue = field(logic, "Steps to skip on success", String.valueOf(original.optInt("success_skip", 0)));
        EditText failSkipValue = field(logic, "Steps to skip on failure", String.valueOf(original.optInt("fail_skip", 1)));
        CheckBox screenshotFailure = new CheckBox(this); screenshotFailure.setText("Save screenshot if this action fails"); screenshotFailure.setTextColor(INK); screenshotFailure.setChecked(original.optBoolean("save_failure_screenshot", TaskStore.failureScreenshotDefault(this))); logic.addView(screenshotFailure);

        EditText onSuccess = addFollowupComposer(followups, "Run after this action succeeds", jsonArrayString(original.optJSONArray("on_success_actions")));
        EditText onFailure = addFollowupComposer(followups, "Run after this action fails", jsonArrayString(original.optJSONArray("on_failure_actions")));
        EditText beforeRetry = addFollowupComposer(followups, "Run before a retry", jsonArrayString(original.optJSONArray("retry_actions")));
        EditText inlineSteps = addFollowupComposer(followups, "Microtask inline sequence", jsonArrayString(original.optJSONArray("microtask_steps")));
        EditText branchGroups = addConditionalBranchesComposer(logic, "Conditional branches · first matching rule wins", jsonArrayString(original.optJSONArray("branches")));
        EditText branchElse = addFollowupComposer(logic, "When no branch matches", jsonArrayString(original.optJSONArray("else_actions")));

        EditText packageValue = field(advanced, "Target app package / broadcast package", original.optString("package", ""));
        EditText methodValue = field(advanced, "HTTP method", original.optString("http_method", "GET"));
        EditText headersValue = multiLineField(advanced, "HTTPS request headers · JSON object", original.optString("http_headers", "{}"), 2);
        EditText statusVariable = field(advanced, "HTTP status output variable", original.optString("status_var", "http_status"));
        EditText notificationTitleValue = field(advanced, "Notification title", original.optString("notification_title", original.optString("title", "Mila automation")));
        EditText timeoutValue = field(advanced, "Timeout (ms)", String.valueOf(original.optInt("timeout_ms", 10000)));
        CheckBox networkConsent = new CheckBox(this); networkConsent.setText("Allow this action to make the configured HTTPS request / online recognition"); networkConsent.setTextColor(INK); networkConsent.setChecked(original.optBoolean("allow_network", false)); advanced.addView(networkConsent);
        CheckBox broadcastConsent = new CheckBox(this); broadcastConsent.setText("Allow this action to send a broadcast to another app"); broadcastConsent.setTextColor(INK); broadcastConsent.setChecked(original.optBoolean("allow_broadcast", false)); advanced.addView(broadcastConsent);
        CheckBox intentUriConsent = new CheckBox(this); intentUriConsent.setText("Allow this reviewed Intent URI to open an external activity"); intentUriConsent.setTextColor(INK); intentUriConsent.setChecked(original.optBoolean("allow_intent_uri", false)); advanced.addView(intentUriConsent);
        CheckBox previewOnly = new CheckBox(this); previewOnly.setText("Preview only · do not execute this action"); previewOnly.setTextColor(INK); previewOnly.setChecked(original.optBoolean("preview_only", false)); advanced.addView(previewOnly);
        CheckBox enabled = new CheckBox(this); enabled.setText("Action enabled"); enabled.setTextColor(INK); enabled.setChecked(original.optBoolean("enabled", true)); advanced.addView(enabled);

        ScrollView scroller = new ScrollView(this); scroller.setFillViewport(false); scroller.addView(form);
        new AlertDialog.Builder(this).setTitle(dialogTitle).setView(scroller).setNegativeButton("Cancel", null)
            .setPositiveButton("Save action", (d, w) -> {
                try {
                    String type = ACTION_TYPES[typeSelect.getSelectedItemPosition()];
                    if ("send_broadcast".equals(type) && !broadcastConsent.isChecked()) { toast("Enable broadcast consent before saving this action"); return; }
                    if (("online_recognition".equals(type) || "request_get".equals(type)) && !networkConsent.isChecked()) { toast("Enable network consent before saving this action"); return; }
                    JSONObject changed = new JSONObject(original.toString());
                    changed.put("type", type).put("target", targetValue.getText().toString().trim());
                    changed.put("group_name", groupValue.getText().toString().trim());
                    changed.put("x", clamp(number(xValue, 540), 0, 20000)).put("y", clamp(number(yValue, 960), 0, 20000));
                    changed.put("x2", clamp(number(x2Value, 700), 0, 20000)).put("y2", clamp(number(y2Value, 1200), 0, 20000));
                    changed.put("before_delay_ms", clamp(number(beforeValue, 0), 0, 60000)).put("delay_ms", clamp(number(delayValue, 250), 0, 60000));
                    changed.put("duration_ms", clamp(number(durationValue, 500), 0, 600000)).put("min_ms", clamp(number(minValue, 300), 0, 600000));
                    changed.put("repeat_count", clamp(number(actionRepeatCountValue, 1), 1, 100));
                    changed.put("prompt_timeout_seconds", PromptCountdownPolicy.normalizeSeconds(number(promptTimeoutValue, 30)));
                    changed.put("max_ms", Math.max(number(minValue, 300), clamp(number(maxValue, 1200), 0, 600000))).put("count", clamp(number(countValue, 3), 1, 999));
                    changed.put("view_id", viewIdValue.getText().toString().trim()).put("description", descValue.getText().toString().trim());
                    changed.put("target_package", packageMatchValue.getText().toString().trim()).put("target_class", classMatchValue.getText().toString().trim());
                    changed.put("match_index", clamp(number(matchIndexValue, 0), 0, 500)).put("match_mode", String.valueOf(matchMode.getSelectedItem()));
                    changed.put("image_uri", imageValue.getText().toString().trim()).put("color", colorValue.getText().toString().trim());
                    changed.put("tolerance", clamp(number(toleranceValue, 30), 0, 255)).put("threshold", Math.max(0.0, Math.min(1.0, parseDouble(thresholdValue.getText().toString(), 0.88))));
                    changed.put("width", clamp(number(widthValue, 120), 0, 5000)).put("height", clamp(number(heightValue, 120), 0, 5000));
                    int rLeft = clamp(number(regionLeftValue, 0), 0, 20000);
                    int rTop = clamp(number(regionTopValue, 0), 0, 20000);
                    int rRight = clamp(number(regionRightValue, 0), 0, 20000);
                    int rBottom = clamp(number(regionBottomValue, 0), 0, 20000);
                    if (rRight > rLeft && rBottom > rTop) changed.put("recognition_region", new JSONObject().put("left", rLeft).put("top", rTop).put("right", rRight).put("bottom", rBottom));
                    else changed.remove("recognition_region");
                    changed.put("recognition_repeat_count", clamp(number(repeatRecognition, 3), 1, 50));
                    changed.put("recognition_precision", String.valueOf(precision.getSelectedItem())).put("recognition_repeat_mode", String.valueOf(repeatMode.getSelectedItem()));
                    if (useVariableOptionsValue.isChecked()
                            && choiceSourceVariableValue.getText().toString().trim().isEmpty()) {
                        toast("Enter the variable that contains the choice options");
                        return;
                    }
                    changed.put("var_name", variableNameValue.getText().toString().trim()).put("value", variableTextValue.getText().toString());
                    changed.put("use_variable_options", useVariableOptionsValue.isChecked());
                    changed.put("choice_source_variable", choiceSourceVariableValue.getText().toString().trim());
                    changed.put("counter_key", counterKeyValue.getText().toString().trim()).put("counter_amount_expression", counterAmount.getText().toString().trim());
                    changed.put("counter_operation", String.valueOf(counterOperation.getSelectedItem())).put("counter_scope", String.valueOf(counterScope.getSelectedItem())).put("counter_unit", String.valueOf(counterUnit.getSelectedItem()));
                    changed.put("value_type", String.valueOf(valueType.getSelectedItem())).put("on_fail", String.valueOf(failureMode.getSelectedItem()));
                    changed.put("retry_count", clamp(number(retryCountValue, 1), 0, 20)).put("retry_delay_ms", clamp(number(retryDelayValue, 700), 100, 30000));
                    changed.put("to_step", clamp(number(jumpValue, 0), 0, 10000));
                    if (!successJumpValue.getText().toString().trim().isEmpty()) changed.put("success_to_step", clamp(number(successJumpValue, 0), 0, 10000)); else changed.remove("success_to_step");
                    if (!failJumpValue.getText().toString().trim().isEmpty()) changed.put("fail_to_step", clamp(number(failJumpValue, 0), 0, 10000)); else changed.remove("fail_to_step");
                    changed.put("success_skip", clamp(number(successSkipValue, 0), 0, 1000)).put("fail_skip", clamp(number(failSkipValue, 1), 0, 1000));
                    changed.put("save_failure_screenshot", screenshotFailure.isChecked());
                    putArrayOrRemove(changed, "on_success_actions", new JSONArray(onSuccess.getText().toString()));
                    putArrayOrRemove(changed, "on_failure_actions", new JSONArray(onFailure.getText().toString()));
                    putArrayOrRemove(changed, "retry_actions", new JSONArray(beforeRetry.getText().toString()));
                    putArrayOrRemove(changed, "microtask_steps", new JSONArray(inlineSteps.getText().toString()));
                    putArrayOrRemove(changed, "branches", new JSONArray(branchGroups.getText().toString()));
                    putArrayOrRemove(changed, "else_actions", new JSONArray(branchElse.getText().toString()));
                    changed.put("package", packageValue.getText().toString().trim()).put("http_method", methodValue.getText().toString().trim().toUpperCase(java.util.Locale.ROOT));
                    changed.put("http_headers", headersValue.getText().toString()).put("status_var", statusVariable.getText().toString().trim());
                    changed.put("notification_title", notificationTitleValue.getText().toString()).put("timeout_ms", clamp(number(timeoutValue, 10000), 250, 600000));
                    changed.put("allow_network", networkConsent.isChecked()).put("allow_broadcast", broadcastConsent.isChecked()).put("allow_intent_uri", intentUriConsent.isChecked());
                    changed.put("preview_only", previewOnly.isChecked()).put("enabled", enabled.isChecked());
                    String pointsRaw = points.getText().toString().trim(); if (!pointsRaw.isEmpty()) changed.put("points", parseTapPoints(pointsRaw));
                    String fingersRaw = fingers.getText().toString().trim();
                    String originalFingersCsv = fingersToCsv(original.optJSONArray("fingers"));
                    if (!fingersRaw.equals(originalFingersCsv)) {
                        if (fingersRaw.isEmpty()) changed.remove("fingers");
                        else changed.put("fingers", parseFingerPaths(fingersRaw));
                    }
                    if ("run_subtask".equals(type)) changed.put("task_id", targetValue.getText().toString().trim());
                    if ("jump".equals(type)) changed.put("to_step", clamp(number(jumpValue, 0), 0, 10000));
                    if (followupSave != null) {
                        followupSave.save(changed);
                    } else {
                        JSONArray next = new JSONArray();
                        for (int i = 0; i < collection.length(); i++) next.put(i == index ? changed : collection.optJSONObject(i));
                        draftSteps = next; updateStepSummary();
                    }
                    toast(followupSave == null ? "Action updated" : "Follow-up action updated");
                } catch (Exception e) { toast("Action could not be saved · check its values and sequence JSON"); }
            }).show();
    }

    private String jsonArrayString(JSONArray array) { return array == null ? "[]" : array.toString(); }

    private void putArrayOrRemove(JSONObject object, String key, JSONArray value) throws Exception {
        if (value == null || value.length() == 0) object.remove(key); else object.put(key, value);
    }

    private void setSpinnerValue(Spinner spinner, String[] values, String selected) {
        for (int i = 0; i < values.length; i++) if (values[i].equals(selected)) { spinner.setSelection(i); return; }
    }

    private String pointsToCsv(JSONArray points) {
        if (points == null || points.length() == 0) return "";
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < points.length(); i++) { JSONObject p = points.optJSONObject(i); if (p == null) continue; if (out.length() > 0) out.append(';'); out.append(p.optInt("x")).append(',').append(p.optInt("y")); }
        return out.toString();
    }

    private String fingersToCsv(JSONArray paths) {
        if (paths == null || paths.length() == 0) return "";
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < paths.length(); i++) {
            JSONObject p = paths.optJSONObject(i); if (p == null) continue;
            if (out.length() > 0) out.append('|');
            JSONArray points = p.optJSONArray("points");
            if (points != null && points.length() > 0) {
                JSONObject first = points.optJSONObject(0), last = points.optJSONObject(points.length() - 1);
                if (first == null || last == null) continue;
                out.append(first.optInt("x")).append(',').append(first.optInt("y"))
                        .append('>').append(last.optInt("x")).append(',').append(last.optInt("y"));
            } else {
                out.append(p.optInt("x")).append(',').append(p.optInt("y"))
                        .append('>').append(p.optInt("x2")).append(',').append(p.optInt("y2"));
            }
        }
        return out.toString();
    }

    private void moveStep(int index, int delta) {
        int targetIndex = index + delta; if (targetIndex < 0 || targetIndex >= draftSteps.length()) return;
        JSONArray next = new JSONArray(); for (int i = 0; i < draftSteps.length(); i++) { if (i == index) continue; if (i == targetIndex) next.put(draftSteps.optJSONObject(index)); next.put(draftSteps.optJSONObject(i)); }
        draftSteps = next; updateStepSummary();
    }
    private void deleteStep(int index) { JSONArray next = new JSONArray(); for (int i = 0; i < draftSteps.length(); i++) if (i != index) next.put(draftSteps.optJSONObject(i)); draftSteps = next; updateStepSummary(); }
    private void duplicateStep(int index) { JSONObject original = draftSteps.optJSONObject(index); if (original == null) return; try { JSONArray next = new JSONArray(); for (int i = 0; i < draftSteps.length(); i++) { JSONObject item = draftSteps.optJSONObject(i); next.put(item); if (i == index) next.put(new JSONObject(item.toString()).put("id", "step-" + System.currentTimeMillis())); } draftSteps = next; updateStepSummary(); } catch (Exception ignored) { } }

    private void showAddTriggerDialog() {
        LinearLayout form = new LinearLayout(this); form.setPadding(dp(16), dp(6), dp(16), dp(6)); form.setOrientation(LinearLayout.VERTICAL);
        Spinner mode = new Spinner(this); String[] modes = {"Daily at a time", "Weekly at a time", "One-time date and time", "Repeat every N minutes", "When an app opens", "When a notification arrives"};
        mode.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, modes)); form.addView(mode);
        EditText first = field(form, "App package / notification title", ""); EditText second = field(form, "Notification text / interval minutes", ""); EditText third = field(form, "Notification source package (optional)", ""); EditText days = field(form, "Weekly days: 1=Sun ... 7=Sat, comma-separated", "2,3,4,5,6,7,1");
        EditText hour = field(form, "Hour (0–23)", "9"); EditText minute = field(form, "Minute (0–59)", "0");
        CheckBox queueAfterUnlock = new CheckBox(this); queueAfterUnlock.setText("If the phone is locked, queue this automation until I unlock it"); queueAfterUnlock.setTextColor(INK); queueAfterUnlock.setChecked(true); form.addView(queueAfterUnlock);
        new AlertDialog.Builder(this).setTitle("Add trigger").setView(form).setNegativeButton("Cancel", null).setPositiveButton("Add", (d, w) -> {
            try {
                int selected = mode.getSelectedItemPosition(); JSONObject trigger = new JSONObject();
                if (selected == 0) trigger.put("mode", "daily").put("hour", clamp(number(hour, 9), 0, 23)).put("minute", clamp(number(minute, 0), 0, 59));
                else if (selected == 1) trigger.put("mode", "weekly").put("hour", clamp(number(hour, 9), 0, 23)).put("minute", clamp(number(minute, 0), 0, 59)).put("days", parseDays(days.getText().toString()));
                else if (selected == 2) {
                    Calendar c = Calendar.getInstance(); c.add(Calendar.HOUR_OF_DAY, 1);
                    DatePickerDialog date = new DatePickerDialog(this, (picker, yy, mm, dd) -> {
                        TimePickerDialog time = new TimePickerDialog(this, (picker2, hh, mi) -> {
                            Calendar chosen = Calendar.getInstance(); chosen.set(yy, mm, dd, hh, mi, 0); chosen.set(Calendar.MILLISECOND, 0);
                            try { JSONObject one = new JSONObject().put("mode", "once").put("at", chosen.getTimeInMillis()).put("run_after_unlock", queueAfterUnlock.isChecked()); draftTriggers.put(one); updateTriggerSummary(triggerSummaryView); toast("One-time schedule added"); } catch (Exception ignored) { }
                        }, c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE), true); time.show();
                    }, c.get(Calendar.YEAR), c.get(Calendar.MONTH), c.get(Calendar.DAY_OF_MONTH)); date.show(); return;
                }
                else if (selected == 3) trigger.put("mode", "interval").put("interval_ms", clamp(number(second, 60), 1, 10080) * 60_000L).put("start_at", System.currentTimeMillis());
                else if (selected == 4) trigger.put("mode", "app").put("package", first.getText().toString().trim());
                else trigger.put("mode", "notification").put("title_contains", first.getText().toString().trim()).put("body_contains", second.getText().toString().trim()).put("package", third.getText().toString().trim());
                trigger.put("run_after_unlock", queueAfterUnlock.isChecked());
                draftTriggers.put(trigger); updateTriggerSummary(triggerSummaryView); toast("Trigger added");
            } catch (Exception ignored) { toast("Could not add trigger"); }
        }).show();
    }

    private void showManageTriggers() {
        if (draftTriggers.length() == 0) { toast("No triggers to manage"); return; }
        String[] labels = new String[draftTriggers.length()];
        for (int i = 0; i < draftTriggers.length(); i++) {
            JSONObject trigger = draftTriggers.optJSONObject(i);
            labels[i] = triggerDescription(trigger == null ? new JSONObject() : trigger)
                    + ((trigger != null && !trigger.optBoolean("enabled", true)) ? " · disabled" : " · enabled");
        }
        new AlertDialog.Builder(this).setTitle("Manage triggers").setItems(labels, (dialog, which) -> {
            JSONObject trigger = draftTriggers.optJSONObject(which); if (trigger == null) return;
            String[] actions = {trigger.optBoolean("enabled", true) ? "Disable" : "Enable", "Remove", "Move up", "Move down"};
            new AlertDialog.Builder(this).setTitle(labels[which]).setItems(actions, (d, action) -> {
                if (action == 0) {
                    try { trigger.put("enabled", !trigger.optBoolean("enabled", true)); }
                    catch (Exception ignored) { }
                } else if (action == 1) {
                    JSONArray next = new JSONArray(); for (int i = 0; i < draftTriggers.length(); i++) if (i != which) next.put(draftTriggers.optJSONObject(i)); draftTriggers = next;
                } else if (action == 2 || action == 3) {
                    int to = which + (action == 2 ? -1 : 1);
                    if (to >= 0 && to < draftTriggers.length()) {
                        JSONArray next = new JSONArray();
                        for (int i = 0; i < draftTriggers.length(); i++) {
                            if (i == to) next.put(draftTriggers.optJSONObject(which));
                            if (i != which) next.put(draftTriggers.optJSONObject(i));
                        }
                        draftTriggers = next;
                    }
                }
                updateTriggerSummary(triggerSummaryView);
                showManageTriggers();
            }).show();
        }).setNegativeButton("Done", null).show();
    }

    private JSONArray parseDays(String raw) {
        JSONArray days = new JSONArray();
        if (raw == null || raw.trim().isEmpty()) return days;
        for (String value : raw.split(",")) try { int d = Integer.parseInt(value.trim()); if (d >= 1 && d <= 7 && !containsDay(days, d)) days.put(d); } catch (Exception ignored) { }
        return days;
    }
    private boolean containsDay(JSONArray days, int value) { for (int i = 0; i < days.length(); i++) if (days.optInt(i) == value) return true; return false; }

    private void updateTriggerSummary(TextView view) {
        if (view == null) return; StringBuilder b = new StringBuilder();
        for (int i = 0; i < draftTriggers.length(); i++) { JSONObject t = draftTriggers.optJSONObject(i); if (t != null) { if (b.length() > 0) b.append("\n"); b.append("• ").append(t.optString("mode")); } }
        view.setText(b.length() == 0 ? "No triggers · manual run only" : b.toString());
    }

    private void chooseVariableForAction() {
        JSONArray vars = TaskStore.variables(this); if (vars.length() == 0) { toast("Create a variable first"); return; }
        String[] labels = new String[vars.length()];
        for (int i = 0; i < vars.length(); i++) { JSONObject v = vars.optJSONObject(i); labels[i] = v == null ? "" : v.optString("name") + " · " + v.optString("type", "string"); }
        new AlertDialog.Builder(this).setTitle("Select variable").setItems(labels, (d, which) -> {
            JSONObject v = vars.optJSONObject(which); if (v == null) return;
            variableName.setText(v.optString("name"));
            if (useVariableOptions != null && v.optJSONArray("options") != null && v.optJSONArray("options").length() > 0) useVariableOptions.setChecked(true);
        }).show();
    }

    private void chooseActionsToImport() {
        JSONArray all = TaskStore.tasks(this); java.util.ArrayList<JSONObject> candidates = new java.util.ArrayList<>();
        java.util.ArrayList<String> labels = new java.util.ArrayList<>();
        for (int i = 0; i < all.length(); i++) {
            JSONObject task = all.optJSONObject(i); if (task == null || task.optString("id").equals(editingId)) continue;
            JSONArray steps = task.optJSONArray("steps"); if (steps == null || steps.length() == 0) continue;
            candidates.add(task); labels.add(task.optString("name", "Automation") + " · " + steps.length() + " actions");
        }
        if (candidates.isEmpty()) { toast("Save another automation with actions first"); return; }
        boolean[] checked = new boolean[candidates.size()];
        new AlertDialog.Builder(this).setTitle("Import actions from multiple automations")
                .setMultiChoiceItems(labels.toArray(new String[0]), checked, (d, which, yes) -> checked[which] = yes)
                .setNegativeButton("Cancel", null).setPositiveButton("Import selected", (d, w) -> {
                    try {
                        JSONArray next = new JSONArray();
                        for (int i = 0; i < draftSteps.length(); i++) { JSONObject step = draftSteps.optJSONObject(i); if (step != null) next.put(step); }
                        int imported = 0;
                        for (int i = 0; i < candidates.size(); i++) if (checked[i]) {
                            JSONObject task = candidates.get(i); JSONArray steps = task.optJSONArray("steps");
                            for (int j = 0; j < steps.length(); j++) {
                                JSONObject source = steps.optJSONObject(j); if (source == null) continue;
                                if (next.length() >= 2000) throw new IllegalStateException("The combined sequence exceeds 2,000 actions");
                                JSONObject copy = new JSONObject(source.toString()); copy.put("id", "imported-step-" + System.nanoTime());
                                copy.put("imported_from", task.optString("id"));
                                if (!copy.has("group_name") || copy.optString("group_name").trim().isEmpty()) copy.put("group_name", "Imported · " + task.optString("name", "Automation"));
                                next.put(copy); imported++;
                            }
                        }
                        if (imported == 0) { toast("Select at least one automation"); return; }
                        draftSteps = next; updateStepSummary(); toast("Imported " + imported + " actions");
                    } catch (Exception e) { toast(e.getMessage() == null ? "Could not import actions" : e.getMessage()); }
                }).show();
    }

    private void showTextGroups() {
        base("reusable text groups"); LinearLayout c = content(page());
        addText(c, "Text groups", 20, INK, true, 0, 0, 0, 6);
        addText(c, "Store reusable lines of text locally. A task can paste one chosen line or the whole group into the focused input field.", 13, MUTED, false, 0, 0, 0, 10);
        Button create = button("Create text group", true); c.addView(create); create.setOnClickListener(v -> editTextGroup(null));
        JSONArray groups = TaskStore.textGroups(this);
        if (groups.length() == 0) addText(c, "No text groups saved yet", 13, MUTED, false, 0, 0, 0, 0);
        for (int i = 0; i < groups.length(); i++) {
            JSONObject item = groups.optJSONObject(i); if (item == null) continue;
            LinearLayout row = card(c); JSONArray entries = item.optJSONArray("items");
            addText(row, item.optString("name"), 15, INK, true, 0, 0, 0, 4);
            addText(row, (entries == null ? 0 : entries.length()) + " text entries", 12, MUTED, false, 0, 0, 0, 8);
            LinearLayout buttons = new LinearLayout(this); Button edit = smallButton("Edit", false), remove = smallButton("Delete", false);
            buttons.addView(edit, new LinearLayout.LayoutParams(0, dp(38), 1)); buttons.addView(remove, new LinearLayout.LayoutParams(0, dp(38), 1)); row.addView(buttons);
            edit.setOnClickListener(v -> editTextGroup(item));
            remove.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Delete text group?").setNegativeButton("Cancel", null).setPositiveButton("Delete", (d, w) -> { TaskStore.deleteTextGroup(this, item.optString("id")); showTextGroups(); }).show());
        }
        Button back = button("Back to home", false); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private void editTextGroup(JSONObject existing) {
        LinearLayout form = new LinearLayout(this); form.setPadding(dp(16), dp(8), dp(16), dp(4)); form.setOrientation(LinearLayout.VERTICAL);
        EditText name = field(form, "Text group name", existing == null ? "My text group" : existing.optString("name"));
        EditText contents = new EditText(this); contents.setTextSize(14); contents.setTextColor(INK); contents.setHintTextColor(MUTED); contents.setHint("Enter one reusable text item per line"); contents.setGravity(Gravity.TOP | Gravity.START); contents.setMinLines(5); contents.setMaxLines(12); contents.setText(makeTextGroupString(existing));
        contents.setPadding(dp(12), dp(10), dp(12), dp(10)); contents.setBackground(round(palette.field, 12)); form.addView(contents, new LinearLayout.LayoutParams(-1, dp(180)));
        new AlertDialog.Builder(this).setTitle(existing == null ? "New text group" : "Edit text group").setView(form)
                .setNegativeButton("Cancel", null).setPositiveButton("Save", (d, w) -> {
                    try { JSONArray values = new JSONArray(); for (String line : contents.getText().toString().split("\\n", -1)) if (!line.trim().isEmpty()) values.put(line);
                        TaskStore.saveTextGroup(this, name.getText().toString(), values); showTextGroups(); toast("Text group saved");
                    } catch (Exception e) { toast("Enter a name and at least one text line"); }
                }).show();
    }

    private String makeTextGroupString(JSONObject group) {
        if (group == null) return ""; JSONArray values = group.optJSONArray("items"); if (values == null) return "";
        StringBuilder b = new StringBuilder(); for (int i = 0; i < values.length(); i++) { if (i > 0) b.append('\n'); b.append(values.optString(i, "")); } return b.toString();
    }

    private void chooseTextGroupForAction() {
        JSONArray groups = TaskStore.textGroups(this); if (groups.length() == 0) { toast("Create a text group first"); return; }
        String[] names = new String[groups.length()]; for (int i = 0; i < groups.length(); i++) { JSONObject item = groups.optJSONObject(i); names[i] = item == null ? "" : item.optString("name"); }
        new AlertDialog.Builder(this).setTitle("Choose text group").setItems(names, (d, which) -> {
            if (target != null) target.setText(names[which]);
            selectAction("paste_text_group");
        }).show();
    }

    private void showAssetLibrary() {
        base("recognition resources"); LinearLayout c = content(page());
        addText(c, "Recognition resource library", 20, INK, true, 0, 0, 0, 6);
        addText(c, "Organize button selectors, color samples and image-template references into reusable groups.", 13, MUTED, false, 0, 0, 0, 10);
        LinearLayout controls = new LinearLayout(this); controls.setOrientation(LinearLayout.HORIZONTAL);
        Button newGroup = smallButton("New group", true); Button manageGroups = smallButton("Manage groups", false);
        controls.addView(newGroup, new LinearLayout.LayoutParams(0, -2, 1f));
        controls.addView(manageGroups, new LinearLayout.LayoutParams(0, -2, 1f)); c.addView(controls);
        newGroup.setOnClickListener(v -> {
            EditText name = new EditText(this); name.setSingleLine(true); name.setHint("Recognition group name");
            new AlertDialog.Builder(this).setTitle("Create resource group").setView(name).setNegativeButton("Cancel", null)
                    .setPositiveButton("Create", (d, w) -> { try { TaskStore.saveAssetGroup(this, name.getText().toString()); showAssetLibrary(); }
                        catch (Exception e) { toast(e.getMessage() == null ? "Could not create group" : e.getMessage()); } }).show();
        });
        manageGroups.setOnClickListener(v -> manageAssetGroups());
        JSONArray groups = TaskStore.assetGroups(this), assets = TaskStore.recognitionAssets(this);
        for (int g = 0; g < groups.length(); g++) {
            String groupName = groups.optString(g, "Default");
            LinearLayout section = card(c); addText(section, groupName, 15, INK, true, 0, 0, 0, 5);
            int inGroup = 0;
            for (int i = 0; i < assets.length(); i++) {
                JSONObject asset = assets.optJSONObject(i); if (asset == null) continue;
                if (!asset.optString("asset_group", "Default").equalsIgnoreCase(groupName)) continue;
                inGroup++;
                LinearLayout row = new LinearLayout(this); row.setOrientation(LinearLayout.VERTICAL);
                addText(row, asset.optString("name"), 14, INK, true, 0, 0, 0, 2);
                addText(row, asset.optString("kind") + " · " + asset.optString("value"), 11, MUTED, false, 0, 0, 0, 5);
                LinearLayout actions = new LinearLayout(this); actions.setOrientation(LinearLayout.HORIZONTAL);
                Button move = smallButton("Move group", false); Button remove = smallButton("Delete", false);
                actions.addView(move, new LinearLayout.LayoutParams(0, -2, 1f)); actions.addView(remove, new LinearLayout.LayoutParams(0, -2, 1f));
                row.addView(actions); section.addView(row);
                move.setOnClickListener(v -> chooseAssetGroup(asset));
                remove.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Delete resource?")
                        .setNegativeButton("Cancel", null).setPositiveButton("Delete", (d, w) -> { TaskStore.deleteRecognitionAsset(this, asset.optString("id")); showAssetLibrary(); }).show());
            }
            if (inGroup == 0) addText(section, "No resources in this group yet", 12, MUTED, false, 0, 0, 0, 0);
        }
        if (assets.length() == 0) addText(c, "No resources saved yet. Open the action editor and choose Save current recognition input as resource.", 13, MUTED, false, 0, 10, 0, 8);
        Button back = button("Back to home", false); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private void chooseAssetGroup(JSONObject asset) {
        if (asset == null) return;
        JSONArray groups = TaskStore.assetGroups(this); String[] names = new String[groups.length()];
        for (int i = 0; i < groups.length(); i++) names[i] = groups.optString(i);
        new AlertDialog.Builder(this).setTitle("Move to group").setItems(names, (d, which) -> {
            try { TaskStore.moveRecognitionAsset(this, asset.optString("id"), names[which]); showAssetLibrary(); }
            catch (Exception e) { toast("Could not move resource"); }
        }).show();
    }

    private void manageAssetGroups() {
        JSONArray groups = TaskStore.assetGroups(this); String[] names = new String[groups.length()];
        for (int i = 0; i < groups.length(); i++) names[i] = groups.optString(i);
        new AlertDialog.Builder(this).setTitle("Manage recognition groups").setItems(names, (dialog, which) -> {
            String selected = names[which];
            String[] operations = "Default".equalsIgnoreCase(selected) ? new String[]{"Default group cannot be renamed or deleted"} : new String[]{"Rename", "Delete (move resources to Default)"};
            new AlertDialog.Builder(this).setTitle(selected).setItems(operations, (d, action) -> {
                if ("Default".equalsIgnoreCase(selected)) return;
                if (action == 0) {
                    EditText name = new EditText(this); name.setSingleLine(true); name.setText(selected);
                    new AlertDialog.Builder(this).setTitle("Rename group").setView(name).setNegativeButton("Cancel", null)
                            .setPositiveButton("Save", (x, y) -> { try { if (TaskStore.renameAssetGroup(this, selected, name.getText().toString())) showAssetLibrary(); else toast("Group name is unavailable"); }
                                catch (Exception e) { toast("Could not rename group"); } }).show();
                } else new AlertDialog.Builder(this).setTitle("Delete group?").setMessage("Resources in this group will be moved to Default.")
                        .setNegativeButton("Cancel", null).setPositiveButton("Delete", (x, y) -> { TaskStore.deleteAssetGroup(this, selected); showAssetLibrary(); }).show();
            }).show();
        }).show();
    }

    private void saveCurrentRecognitionResource() {
        if (actionType == null) return;
        String type = ACTION_TYPES[actionType.getSelectedItemPosition()];
        String kind, value;
        if (type.contains("image")) { kind = "image"; value = imageUri.getText().toString().trim(); }
        else if (type.contains("color")) { kind = "color"; value = color.getText().toString().trim(); }
        else { kind = "button"; value = target.getText().toString().trim(); if (value.isEmpty()) value = viewId.getText().toString().trim(); }
        if (value.isEmpty()) { toast("Enter a button, color or image reference first"); return; }
        final String savedKind = kind;
        final String savedValue = value;
        LinearLayout form = new LinearLayout(this); form.setOrientation(LinearLayout.VERTICAL); form.setPadding(dp(16), dp(8), dp(16), 0);
        EditText name = new EditText(this); name.setSingleLine(true); name.setHint("Resource name"); form.addView(name);
        JSONArray groups = TaskStore.assetGroups(this); String[] groupNames = new String[groups.length()];
        for (int i = 0; i < groups.length(); i++) groupNames[i] = groups.optString(i);
        Spinner group = new Spinner(this); group.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, groupNames)); form.addView(group);
        new AlertDialog.Builder(this).setTitle("Save recognition resource").setView(form).setNegativeButton("Cancel", null).setPositiveButton("Save", (d, w) -> {
            try { TaskStore.saveRecognitionAsset(this, name.getText().toString(), savedKind, savedValue, groupNames[group.getSelectedItemPosition()]); toast("Recognition resource saved"); showAssetLibrary(); }
            catch (Exception e) { toast("Could not save the resource"); }
        }).show();
    }

    private void chooseRecognitionResource() {
        JSONArray assets = TaskStore.recognitionAssets(this); if (assets.length() == 0) { toast("Save a recognition resource first"); return; }
        String[] labels = new String[assets.length()];
        for (int i = 0; i < assets.length(); i++) { JSONObject a = assets.optJSONObject(i); labels[i] = a == null ? "" : a.optString("name") + " · " + a.optString("kind") + " · " + a.optString("asset_group", "Default"); }
        new AlertDialog.Builder(this).setTitle("Choose recognition resource").setItems(labels, (d, which) -> {
            JSONObject a = assets.optJSONObject(which); if (a == null) return;
            String kind = a.optString("kind"), value = a.optString("value");
            if ("image".equals(kind)) { imageUri.setText(value); selectAction("if_image"); }
            else if ("color".equals(kind)) { color.setText(value); selectAction("if_color"); }
            else { target.setText(value); selectAction("tap_button"); }
        }).show();
    }

    private void selectAction(String wanted) {
        if (actionType == null) return;
        for (int i = 0; i < ACTION_TYPES.length; i++) if (ACTION_TYPES[i].equals(wanted)) { actionType.setSelection(i); return; }
    }

    private void showVariables() {
        base("variables"); LinearLayout c = content(page());
        addText(c, "Task variables", 20, INK, true, 0, 0, 0, 6);
        addText(c, "Use ${name} inside text fields. Values are stored locally and can be reset or reused by multiple automations.", 13, MUTED, false, 0, 0, 0, 12);
        Button add = button("Create variable", true); c.addView(add); add.setOnClickListener(v -> showVariableEditor(null));
        Button resetPersistent = smallButton("Reset all persistent variables to defaults", false); c.addView(resetPersistent);
        resetPersistent.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Reset persistent variables?").setMessage("All persistent variable values will be returned to their saved defaults. This cannot be undone.").setNegativeButton("Cancel", null).setPositiveButton("Reset all", (d, w) -> { TaskStore.resetAllPersistentVariables(this); showVariables(); }).show());
        JSONArray vars = TaskStore.variables(this);
        for (int i = 0; i < vars.length(); i++) { JSONObject item = vars.optJSONObject(i); if (item == null) continue;
            LinearLayout box = card(c); addText(box, item.optString("name"), 15, INK, true, 0, 0, 0, 4);
            addText(box, item.optString("type", "string") + "  ·  " + item.optString("value"), 13, MUTED, false, 0, 0, 0, 4);
            addText(box, (item.optBoolean("persistent", true) ? "Persistent" : "Temporary") + (item.optBoolean("daily_reset", false) ? "  ·  resets daily" : "") + (item.optBoolean("reset_on_run", false) ? "  ·  resets before each run" : ""), 11, MUTED, false, 0, 0, 0, 8);
            Button edit = smallButton("Edit", false), reset = smallButton("Reset", false), remove = smallButton("Delete", false); LinearLayout row = new LinearLayout(this);
            row.addView(edit, new LinearLayout.LayoutParams(0, dp(38), 1)); row.addView(reset, new LinearLayout.LayoutParams(0, dp(38), 1)); row.addView(remove, new LinearLayout.LayoutParams(0, dp(38), 1)); box.addView(row);
            edit.setOnClickListener(v -> showVariableEditor(item)); reset.setOnClickListener(v -> { TaskStore.resetVariable(this, item.optString("name")); TaskStore.performAutoBackup(this); showVariables(); }); remove.setOnClickListener(v -> { TaskStore.deleteVariable(this, item.optString("name")); TaskStore.performAutoBackup(this); showVariables(); });
        }
        Button back = button("Back", false); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private void showVariableEditor(JSONObject existing) {
        LinearLayout form = new LinearLayout(this); form.setPadding(dp(16), dp(6), dp(16), dp(6)); form.setOrientation(LinearLayout.VERTICAL);
        EditText name = field(form, "Variable name", existing == null ? "my_value" : existing.optString("name"));
        EditText value = field(form, "Current value", existing == null ? "" : existing.optString("value"));
        EditText defaultValue = field(form, "Default value (used by reset actions)", existing == null ? "" : existing.optString("default_value", existing.optString("value", "")));
        EditText options = new EditText(this); options.setTextSize(13); options.setTextColor(INK); options.setHintTextColor(MUTED); options.setGravity(Gravity.TOP | Gravity.START);
        options.setHint("Quick-choice options · one per line (optional)"); options.setMinLines(3); options.setMaxLines(6); options.setPadding(dp(12), dp(8), dp(12), dp(8)); options.setBackground(round(palette.field, 12));
        if (existing != null) { JSONArray saved = existing.optJSONArray("options"); if (saved != null) { StringBuilder lines = new StringBuilder(); for (int i=0;i<saved.length();i++) { if(i>0) lines.append("\n"); lines.append(saved.optString(i)); } options.setText(lines.toString()); } }
        form.addView(options, new LinearLayout.LayoutParams(-1, dp(105)));
        Spinner type = new Spinner(this); String[] types = {"string", "number", "boolean"}; type.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, types));
        if (existing != null) { for (int i = 0; i < types.length; i++) if (types[i].equals(existing.optString("type"))) type.setSelection(i); }
        form.addView(type);
        CheckBox persistent = new CheckBox(this); persistent.setText("Persistent variable · keep when a task ends"); persistent.setTextColor(INK); persistent.setTextSize(13); persistent.setChecked(existing == null || existing.optBoolean("persistent", true)); form.addView(persistent);
        CheckBox dailyReset = new CheckBox(this); dailyReset.setText("Reset to the default value once per day"); dailyReset.setTextColor(INK); dailyReset.setTextSize(13); dailyReset.setChecked(existing != null && existing.optBoolean("daily_reset", false)); form.addView(dailyReset);
        CheckBox runReset = new CheckBox(this); runReset.setText("Reset to default before every automation run"); runReset.setTextColor(INK); runReset.setTextSize(13); runReset.setChecked(existing != null && existing.optBoolean("reset_on_run", false)); form.addView(runReset);
        new AlertDialog.Builder(this).setTitle(existing == null ? "Create variable" : "Edit variable").setView(form).setNegativeButton("Cancel", null).setPositiveButton("Save", (d, w) -> {
            String n = name.getText().toString().trim(); if (n.isEmpty()) { toast("Variable name is required"); return; }
            String v = value.getText().toString();
            if ("number".equals(types[type.getSelectedItemPosition()])) try { Double.parseDouble(v); } catch (Exception bad) { toast("Enter a valid number"); return; }
            if ("boolean".equals(types[type.getSelectedItemPosition()]) && !("true".equalsIgnoreCase(v) || "false".equalsIgnoreCase(v))) { toast("Use true or false for a boolean"); return; }
            String defaultText = defaultValue.getText().toString();
            if ("number".equals(types[type.getSelectedItemPosition()])) try { Double.parseDouble(defaultText); } catch (Exception bad) { toast("Enter a valid numeric default"); return; }
            if ("boolean".equals(types[type.getSelectedItemPosition()]) && !("true".equalsIgnoreCase(defaultText) || "false".equalsIgnoreCase(defaultText))) { toast("Use true or false for the default boolean"); return; }
            TaskStore.setVariable(this, n, v, types[type.getSelectedItemPosition()], persistent.isChecked(), defaultText, dailyReset.isChecked());
            JSONObject stored = TaskStore.variableObject(this, n);
            try {
                JSONArray optionValues = new JSONArray(); for (String line : options.getText().toString().split("\n")) if (!line.trim().isEmpty()) optionValues.put(line);
                if (stored != null) { stored.put("options", optionValues); stored.put("reset_on_run", runReset.isChecked()); TaskStore.saveVariableObject(this, stored); }
            } catch (Exception ignored) { }
            TaskStore.performAutoBackup(this); showVariables();
        }).show();
    }

    private void showDailyTasks() {
        TaskStore.applyDailyVariableResets(this);
        base("daily automation checklist"); LinearLayout c = content(page());
        addText(c, "Today's required automations", 20, INK, true, 0, 0, 0, 6);
        String today = new java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.ROOT).format(new java.util.Date());
        JSONArray all = TaskStore.tasks(this); java.util.ArrayList<JSONObject> required = new java.util.ArrayList<>();
        int done = 0;
        for (int i = 0; i < all.length(); i++) { JSONObject task = all.optJSONObject(i); if (task == null || !task.optBoolean("daily_required", false)) continue; required.add(task); if (today.equals(task.optString("last_run_date"))) done++; }
        addText(c, done + " of " + required.size() + " daily automations completed", 13, MUTED, false, 0, 0, 0, 12);
        if (required.isEmpty()) addText(c, "No daily automations yet. Edit an automation and enable the daily requirement.", 13, MUTED, false, 0, 0, 0, 10);
        for (JSONObject task : required) {
            boolean finished = today.equals(task.optString("last_run_date"));
            LinearLayout box = card(c); addText(box, task.optString("name"), 15, INK, true, 0, 0, 0, 4);
            addText(box, finished ? "Completed today" : "Not completed today", 12, finished ? Color.rgb(38, 138, 102) : MUTED, false, 0, 0, 0, 8);
            Button run = smallButton(finished ? "Run again" : "Run now", !finished); box.addView(run); run.setEnabled(task.optBoolean("enabled", true)); run.setOnClickListener(v -> requestTaskRun(task));
        }
        Button back = button("Back", true); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private void showSchedulesAndFolders() {
        base("automation triggers"); LinearLayout c = content(page());
        Button createFolder = button("Create folder", false); c.addView(createFolder); createFolder.setOnClickListener(v -> {
            LinearLayout form = new LinearLayout(this); form.setPadding(dp(16), dp(6), dp(16), dp(6)); form.setOrientation(LinearLayout.VERTICAL); EditText e = field(form, "Folder name", ""); new AlertDialog.Builder(this).setTitle("New folder").setView(form).setNegativeButton("Cancel", null).setPositiveButton("Create", (d, w) -> { TaskStore.saveFolder(this, e.getText().toString()); toast("Folder saved"); showSchedulesAndFolders(); }).show();
        });
        addText(c, "Saved folders", 16, INK, true, 0, 14, 0, 6); JSONArray folders = TaskStore.folders(this);
        if (folders.length() == 0) addText(c, "No folders", 13, MUTED, false, 0, 0, 0, 10);
        else for (int i = 0; i < folders.length(); i++) {
            String folderName = folders.optString(i); int taskCount = 0; JSONArray all = TaskStore.tasks(this);
            for (int j = 0; j < all.length(); j++) { JSONObject t = all.optJSONObject(j); if (t != null && folderName.equals(t.optString("folder"))) taskCount++; }
            LinearLayout folderBox = card(c); addText(folderBox, folderName, 15, INK, true, 0, 0, 0, 3);
            addText(folderBox, taskCount + " automations", 12, MUTED, false, 0, 0, 0, 6);
            LinearLayout folderActions = new LinearLayout(this);
            Button runFolder = smallButton("Run folder", true), manageFolder = smallButton("Manage", false);
            folderActions.addView(runFolder, new LinearLayout.LayoutParams(0, dp(38), 1)); folderActions.addView(manageFolder, new LinearLayout.LayoutParams(0, dp(38), 1)); folderBox.addView(folderActions);
            runFolder.setOnClickListener(v -> runFolder(folderName));
            manageFolder.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle(folderName).setItems(new String[]{"Delete folder · keep automations", "Delete folder and its automations"}, (dialog, which) -> confirmDeleteFolder(folderName, which == 1)).show());
        }
        addText(c, "Scheduled and automatic tasks", 16, INK, true, 0, 16, 0, 7);
        JSONArray tasks = TaskStore.tasks(this); boolean any = false;
        for (int i = 0; i < tasks.length(); i++) { JSONObject task = tasks.optJSONObject(i); if (task == null) continue; JSONArray triggers = task.optJSONArray("triggers"); if (triggers == null || triggers.length() == 0) continue; any = true;
            LinearLayout box = card(c); addText(box, task.optString("name"), 15, INK, true, 0, 0, 0, 4);
            for (int j = 0; j < triggers.length(); j++) { JSONObject t = triggers.optJSONObject(j); if (t != null) addText(box, "• " + triggerDescription(t), 12, MUTED, false, 0, 0, 0, 3); }
            Button edit = smallButton("Edit triggers", false); box.addView(edit); edit.setOnClickListener(v -> showBuilder(task));
        }
        if (!any) addText(c, "No triggers configured", 13, MUTED, false, 0, 0, 0, 10);
        Button notification = button("Open notification access settings", false); c.addView(notification); notification.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
        Button back = button("Back", true); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private void runFolder(String folderName) {
        try {
            JSONArray tasks = TaskStore.tasks(this), combined = new JSONArray();
            java.util.ArrayList<JSONObject> folderTasks = new java.util.ArrayList<>();
            for (int i = 0; i < tasks.length(); i++) {
                JSONObject task = tasks.optJSONObject(i);
                if (task != null && task.optBoolean("enabled", true) && folderName.equals(task.optString("folder"))) folderTasks.add(task);
            }
            String sortMode = TaskStore.taskSortMode(this);
            if ("name".equals(sortMode)) java.util.Collections.sort(folderTasks, (a, b) -> a.optString("name").compareToIgnoreCase(b.optString("name")));
            else if ("priority".equals(sortMode)) java.util.Collections.sort(folderTasks, (a, b) -> { int p = Integer.compare(b.optInt("priority", 0), a.optInt("priority", 0)); return p != 0 ? p : Long.compare(a.optLong("order", 0), b.optLong("order", 0)); });
            else if ("favorites".equals(sortMode)) java.util.Collections.sort(folderTasks, (a, b) -> { int f = Boolean.compare(b.optBoolean("favorite", false), a.optBoolean("favorite", false)); return f != 0 ? f : Long.compare(a.optLong("order", 0), b.optLong("order", 0)); });
            else java.util.Collections.sort(folderTasks, (a, b) -> Long.compare(a.optLong("order", 0), b.optLong("order", 0)));
            JSONArray dailyMemberIds = new JSONArray();
            for (JSONObject task : folderTasks) {
                JSONArray steps = task.optJSONArray("steps"); if (steps == null || steps.length() == 0) continue;
                if (task.optBoolean("daily_required", false)) dailyMemberIds.put(task.optString("id"));
                int repeats = clamp(task.optInt("repeat", 1), 1, 20);
                if (combined.length() + 2 + steps.length() * repeats > 2000) { toast("Folder is too large to run as one sequence"); return; }
                combined.put(new JSONObject().put("type", "subtask_start").put("subtask_name", task.optString("name", "Folder task")));
                for (int r = 0; r < repeats; r++) for (int j = 0; j < steps.length(); j++) {
                    JSONObject step = steps.optJSONObject(j); if (step != null) combined.put(new JSONObject(step.toString()));
                }
                combined.put(new JSONObject().put("type", "subtask_end"));
            }
            if (combined.length() == 0) { toast("This folder has no enabled automations"); return; }
            JSONObject folderTask = new JSONObject().put("id", "folder-run-" + System.currentTimeMillis())
                    .put("name", "Folder · " + folderName).put("repeat", 1).put("enabled", true)
                    .put("retain_variables", true).put("steps", combined).put("daily_member_ids", dailyMemberIds);
            requestTaskRun(folderTask);
        } catch (Exception e) { toast("Could not prepare the folder sequence"); }
    }

    private void confirmDeleteFolder(String folderName, boolean deleteTasks) {
        StringBuilder message = new StringBuilder(deleteTasks ? "This permanently deletes every automation in this folder." : "Automations will remain on this device and become unfiled.");
        if (deleteTasks) {
            JSONArray all = TaskStore.tasks(this); java.util.LinkedHashSet<String> dependentNames = new java.util.LinkedHashSet<>();
            for (int i = 0; i < all.length(); i++) {
                JSONObject candidate = all.optJSONObject(i);
                if (candidate == null || !folderName.equals(candidate.optString("folder"))) continue;
                JSONArray refs = TaskStore.tasksReferencing(this, candidate.optString("id"));
                for (int j = 0; j < refs.length(); j++) { JSONObject ref = refs.optJSONObject(j); if (ref != null && !folderName.equals(ref.optString("folder"))) dependentNames.add(ref.optString("name", "Untitled")); }
            }
            if (!dependentNames.isEmpty()) { message.append("\n\nAutomations outside this folder that may stop working:"); for (String name : dependentNames) message.append("\n• ").append(name); }
        }
        new AlertDialog.Builder(this).setTitle("Delete folder?").setMessage(message.toString()).setNegativeButton("Cancel", null).setPositiveButton("Delete", (d, w) -> {
            JSONArray tasks = TaskStore.tasks(this);
            for (int i = 0; i < tasks.length(); i++) {
                JSONObject task = tasks.optJSONObject(i); if (task == null || !folderName.equals(task.optString("folder"))) continue;
                if (deleteTasks) { TaskScheduler.cancelTask(this, task.optString("id")); TaskStore.deleteTask(this, task.optString("id")); }
                else try { task.put("folder", ""); TaskStore.saveTask(this, task); TaskScheduler.refresh(this, task); } catch (Exception ignored) { }
            }
            TaskStore.deleteFolder(this, folderName); showSchedulesAndFolders();
        }).show();
    }

    private String triggerDescription(JSONObject t) {
        String m = t.optString("mode");
        String queue = t.optBoolean("run_after_unlock", true) ? " · queue when locked" : " · skip when locked";
        if ("daily".equals(m) || "weekly".equals(m)) return m + " · " + String.format(java.util.Locale.getDefault(), "%02d:%02d", t.optInt("hour"), t.optInt("minute")) + queue;
        if ("interval".equals(m)) return "every " + (t.optLong("interval_ms") / 60000L) + " minutes" + queue;
        if ("app".equals(m)) return "when app opens · " + t.optString("package") + queue;
        if ("notification".equals(m)) return "notification · " + t.optString("title_contains") + " " + t.optString("body_contains") + queue;
        if ("once".equals(m)) return "one time · " + android.text.format.DateFormat.format("dd MMM HH:mm", t.optLong("at")) + queue;
        return m;
    }

    private void showBackupTools() {
        base("backup and restore"); LinearLayout c = content(page());
        LinearLayout box = card(c); addText(box, "Local backup", 17, INK, true, 0, 0, 0, 6);
        addText(box, "Export tasks, folders, variables, triggers and run history into a portable JSON file. Import replaces local data after confirmation.", 13, MUTED, false, 0, 0, 0, 12);
        Button export = button("Export backup", true); box.addView(export); export.setOnClickListener(v -> { exporting = true; Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT).setType("application/json").addCategory(Intent.CATEGORY_OPENABLE).putExtra(Intent.EXTRA_TITLE, "mila-backup-" + System.currentTimeMillis() + ".json"); startActivityForResult(i, REQ_EXPORT); });
        Button importBtn = button("Import Mila JSON backup", false); box.addView(importBtn); importBtn.setOnClickListener(v -> { exporting = false; Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("application/json").addCategory(Intent.CATEGORY_OPENABLE); startActivityForResult(i, REQ_IMPORT); });
        Button importReference = button("Import AutoClicker .cmmbk backup", false); box.addView(importReference); importReference.setOnClickListener(v -> { Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("*/*").addCategory(Intent.CATEGORY_OPENABLE); startActivityForResult(i, REQ_CMMBK_IMPORT); });
        addText(box, "Reference imports are appended, kept disabled, and retain original records. Unsupported reference actions remain visible for manual review; existing Mila tasks are not overwritten.", 12, MUTED, false, 0, 6, 0, 0);
        LinearLayout auto = card(c); addText(auto, "Automatic local snapshots", 16, INK, true, 0, 0, 0, 6);
        addText(auto, "Keeps the latest backup plus up to seven daily snapshots inside Mila's private app storage. Nothing is uploaded.", 12, MUTED, false, 0, 0, 0, 6);
        addText(auto, TaskStore.autoBackupPath(this), 11, MUTED, false, 0, 0, 0, 8);
        Button restore = button("Restore latest automatic backup", false); auto.addView(restore);
        restore.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Restore the latest snapshot?").setMessage("This replaces current tasks, variables, folders and history. Export a backup first if you need to keep the current data.").setNegativeButton("Cancel", null).setPositiveButton("Restore", (d, w) -> {
            try { JSONArray before = TaskStore.tasks(this); for (int i = 0; i < before.length(); i++) { JSONObject t = before.optJSONObject(i); if (t != null) TaskScheduler.cancelTask(this, t.optString("id")); }
                TaskStore.importAll(this, TaskStore.readAutoBackup(this)); TaskScheduler.refreshAll(this); applyThemePalette(); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); toast("Automatic backup restored"); showHome();
            } catch (Exception e) { toast("No valid automatic backup was found"); }
        }).show());
        Button back = button("Back", false); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private void showHistory() {
        base("run history"); ScrollView scroll = page(); LinearLayout c = content(scroll);
        addText(c, "Execution history", 20, INK, true, 0, 0, 0, 8);
        JSONArray history = TaskStore.history(this);
        int successes = 0, failures = 0, stoppedCount = 0;
        for (int i = 0; i < history.length(); i++) {
            JSONObject item = history.optJSONObject(i); if (item == null) continue;
            String st = item.optString("status");
            if ("success".equals(st)) successes++;
            else if ("failed".equals(st) || "warning".equals(st)) failures++;
            else if ("stopped".equals(st) || "interrupted".equals(st)) stoppedCount++;
        }
        LinearLayout stats = card(c); addText(stats, "Run summary", 15, INK, true, 0, 0, 0, 5);
        addText(stats, "Completed: " + successes + "   ·   Warnings / failures: " + failures + "   ·   Stopped: " + stoppedCount, 12, MUTED, false, 0, 0, 0, 0);
        EditText query = field(c, "Search task, status or action description", "");
        Spinner outcomeFilter = new Spinner(this);
        String[] outcomeLabels = {"All outcomes", "Success", "Failed", "Stopped", "Interrupted", "Warning", "Skipped", "Preview", "Started"};
        String[] outcomeValues = {"", "success", "failed", "stopped", "interrupted", "warning", "skipped", "preview", "started"};
        outcomeFilter.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, outcomeLabels));
        c.addView(outcomeFilter, new LinearLayout.LayoutParams(-1, dp(44)));
        Button searchButton = smallButton("Search history", true); c.addView(searchButton);
        Button clear = smallButton("Clear history", false); c.addView(clear);
        clear.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Clear run history?")
                .setMessage("This clears history entries only. Your lifetime execution and time counters will remain.")
                .setNegativeButton("Cancel", null).setPositiveButton("Clear", (d, w) -> { TaskStore.clearHistory(this); showHistory(); }).show());
        LinearLayout results = new LinearLayout(this); results.setOrientation(LinearLayout.VERTICAL); c.addView(results);
        final int[] visibleLimit = {HistoryPagePolicy.PAGE_SIZE};
        final Runnable[] renderRef = new Runnable[1];
        Runnable render = () -> {
            results.removeAllViews();
            String q = query.getText().toString().trim().toLowerCase(java.util.Locale.ROOT);
            String selectedOutcome = outcomeValues[outcomeFilter.getSelectedItemPosition()];
            int matching = 0;
            int rendered = 0;
            JSONArray latest = TaskStore.history(this);
            for (int i = 0; i < latest.length(); i++) {
                JSONObject item = latest.optJSONObject(i);
                if (item == null || !historyMatches(item, q, selectedOutcome)) continue;
                matching++;
                if (rendered >= visibleLimit[0]) continue;
                rendered++;
                LinearLayout row = card(results); String status = item.optString("status", "info");
                String title = item.optString("task_name", item.optString("message", "Automation run"));
                addText(row, status.toUpperCase(java.util.Locale.ROOT) + "  ·  " + title, 14, INK, true, 0, 0, 0, 4);
                addText(row, item.optString("message", ""), 12, MUTED, false, 0, 0, 0, 4);
                addText(row, android.text.format.DateFormat.format("dd MMM yyyy · HH:mm:ss", item.optLong("time")).toString(), 12, MUTED, false, 0, 0, 0, 0);
                if (item.has("duration_ms")) addText(row, formatTrackedTime(item.optLong("duration_ms")) + "  ·  " + item.optInt("actions_executed", 0) + " steps", 12, MUTED, false, 0, 2, 0, 0);
                Button detail = smallButton("View run details", false); row.addView(detail); detail.setOnClickListener(v -> showHistoryDetail(item));
                String screenshotPath = item.optString("screenshot_path", "");
                if (!screenshotPath.isEmpty()) { Button viewShot = smallButton("View screenshot", false); row.addView(viewShot); viewShot.setOnClickListener(v -> showAutomationScreenshot(screenshotPath)); }
            }
            if (matching == 0) {
                addText(results, q.isEmpty() ? "Completed, stopped and failed runs will appear here." : "No history entries match this search.", 13, MUTED, false, 0, 0, 0, 8);
            } else {
                addText(results, "Showing " + rendered + " of " + matching + " matching run(s)", 11, MUTED, false, 0, 0, 0, 8);
                if (HistoryPagePolicy.hasMore(matching, rendered)) {
                    int remaining = matching - rendered;
                    Button more = smallButton("Load more (" + remaining + " remaining)", false);
                    results.addView(more);
                    final int totalMatches = matching;
                    more.setOnClickListener(v -> {
                        visibleLimit[0] = HistoryPagePolicy.nextLimit(visibleLimit[0], totalMatches);
                        if (renderRef[0] != null) renderRef[0].run();
                    });
                }
            }
        };
        renderRef[0] = render;
        searchButton.setOnClickListener(v -> { visibleLimit[0] = HistoryPagePolicy.PAGE_SIZE; render.run(); });
        outcomeFilter.setOnItemSelectedListener(new android.widget.AdapterView.OnItemSelectedListener() {
            @Override public void onItemSelected(android.widget.AdapterView<?> parent, View view, int position, long id) {
                visibleLimit[0] = HistoryPagePolicy.PAGE_SIZE;
                render.run();
            }
            @Override public void onNothingSelected(android.widget.AdapterView<?> parent) { }
        });
        query.setOnEditorActionListener((v, actionId, event) -> {
            visibleLimit[0] = HistoryPagePolicy.PAGE_SIZE;
            render.run();
            return false;
        });
        Button top = smallButton("Back to top", false); c.addView(top); top.setOnClickListener(v -> scroll.smoothScrollTo(0, 0));
        render.run();
        Button back = button("Back to home", true); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private boolean historyMatches(JSONObject item, String query, String statusFilter) {
        if (statusFilter != null && !statusFilter.isEmpty() && !statusFilter.equals(item.optString("status", ""))) return false;
        if (query == null || query.isEmpty()) return true;
        String combined = (item.optString("task_name") + " " + item.optString("message") + " " + item.optString("status") + " " + item.optString("task_id")).toLowerCase(java.util.Locale.ROOT);
        if (combined.contains(query)) return true;
        JSONArray details = item.optJSONArray("action_details");
        if (details != null) for (int i = 0; i < details.length(); i++) {
            JSONObject detail = details.optJSONObject(i); if (detail == null) continue;
            String text = (detail.optString("label") + " " + detail.optString("type") + " " + detail.optString("step")).toLowerCase(java.util.Locale.ROOT);
            if (text.contains(query)) return true;
        }
        return false;
    }

    private void showHistoryDetail(JSONObject item) {
        if (item == null) return;
        base("run details"); ScrollView scroll = page(); LinearLayout c = content(scroll);
        addText(c, item.optString("task_name", "Automation run"), 20, INK, true, 0, 0, 0, 5);
        addText(c, item.optString("status", "info").toUpperCase(java.util.Locale.ROOT) + " · "
                + android.text.format.DateFormat.format("dd MMM yyyy · HH:mm:ss", item.optLong("time")), 12, MUTED, false, 0, 0, 0, 5);
        addText(c, item.optString("message", ""), 13, INK, false, 0, 0, 0, 8);
        addText(c, "Elapsed: " + formatTrackedTime(item.optLong("duration_ms", 0L))
                + " · Actions executed: " + item.optInt("actions_executed", 0), 12, MUTED, false, 0, 0, 0, 10);
        addText(c, "Action descriptions", 16, INK, true, 0, 4, 0, 6);
        JSONArray details = item.optJSONArray("action_details");
        if (details == null || details.length() == 0) addText(c, "This older history entry does not contain a per-action trace.", 13, MUTED, false, 0, 0, 0, 8);
        else {
            for (int i = 0; i < details.length(); i++) {
                JSONObject detail = details.optJSONObject(i); if (detail == null) continue;
                LinearLayout row = card(c);
                addText(row, "#" + detail.optInt("step", i + 1) + "  " + detail.optString("label", detail.optString("type", "Action")), 13, INK, true, 0, 0, 0, 2);
                String actionResult = detail.optString("result", "recorded").toUpperCase(java.util.Locale.ROOT);
                String actionDuration = detail.has("duration_ms") ? " · " + formatTrackedTime(detail.optLong("duration_ms", 0L)) : "";
                addText(row, android.text.format.DateFormat.format("HH:mm:ss", detail.optLong("time", 0L)).toString()
                        + " · " + actionResult + actionDuration, 11, MUTED, false, 0, 0, 0, 2);
                if (!detail.optString("message", "").isEmpty()) addText(row, detail.optString("message"), 11, MUTED, false, 0, 0, 0, 0);
            }
        }
        Button top = smallButton("Back to top", false); c.addView(top); top.setOnClickListener(v -> scroll.smoothScrollTo(0, 0));
        Button back = button("Back to history", true); c.addView(back); back.setOnClickListener(v -> showHistory());
    }

    private void showAutomationScreenshot(String path) {
        android.graphics.Bitmap bitmap = android.graphics.BitmapFactory.decodeFile(path);
        if (bitmap == null) { toast("Screenshot is no longer available"); return; }
        android.widget.ImageView image = new android.widget.ImageView(this); image.setImageBitmap(bitmap); image.setAdjustViewBounds(true); image.setMaxHeight(dp(520));
        AlertDialog dialog = new AlertDialog.Builder(this).setTitle("Automation screenshot").setView(image).setPositiveButton("Close", null).create();
        dialog.setOnDismissListener(d -> { if (!bitmap.isRecycled()) bitmap.recycle(); }); dialog.show();
    }

    private void beginScreenAreaPick(String title, EditText left, EditText top, EditText right, EditText bottom,
                                     EditText regionLeft, EditText regionTop, EditText regionRight, EditText regionBottom) {
        if (!requireService()) return;
        pendingAreaLeft=left; pendingAreaTop=top; pendingAreaRight=right; pendingAreaBottom=bottom;
        pendingRecognitionLeft=regionLeft; pendingRecognitionTop=regionTop; pendingRecognitionRight=regionRight; pendingRecognitionBottom=regionBottom;
        sendBroadcast(new Intent(AutomationAccessibilityService.ACTION_PICK_AREA).setPackage(getPackageName()).putExtra("area_title",title));
    }

    private void beginAccessibilityPick(boolean inputOnly, EditText targetField, EditText viewIdField,
                                        EditText descriptionField, EditText xField, EditText yField) {
        beginAccessibilityPick(inputOnly, targetField, viewIdField, descriptionField, null, null, xField, yField);
    }

    private void beginAccessibilityPick(boolean inputOnly, EditText targetField, EditText viewIdField,
                                        EditText descriptionField, EditText packageField, EditText classField,
                                        EditText xField, EditText yField) {
        if (!requireService()) return;
        pendingPickTarget = targetField;
        pendingPickViewId = viewIdField;
        pendingPickDescription = descriptionField;
        pendingPickPackage = packageField;
        pendingPickClass = classField;
        pendingPickX = xField;
        pendingPickY = yField;
        Intent pick = new Intent(AutomationAccessibilityService.ACTION_PICK_NODE)
                .setPackage(getPackageName())
                .putExtra(AutomationAccessibilityService.EXTRA_PICK_INPUT_ONLY, inputOnly);
        sendBroadcast(pick);
        toast(inputOnly ? "Switch to the target app and focus the desired input field" : "Switch to the target app and tap the desired button/control");
    }

    private boolean isAccessibilityEnabled() {
        String enabled = Settings.Secure.getString(getContentResolver(), Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
        return enabled != null && enabled.toLowerCase(java.util.Locale.ROOT).contains(getPackageName().toLowerCase(java.util.Locale.ROOT));
    }

    private boolean isNotificationListenerEnabled() {
        String enabled = Settings.Secure.getString(getContentResolver(), "enabled_notification_listeners");
        return enabled != null && enabled.toLowerCase(java.util.Locale.ROOT).contains(getPackageName().toLowerCase(java.util.Locale.ROOT));
    }

    private void showRemoteRecognitionSettings() {
        LinearLayout form = new LinearLayout(this); form.setPadding(dp(18), dp(8), dp(18), dp(4)); form.setOrientation(LinearLayout.VERTICAL);
        EditText endpoint = new EditText(this); endpoint.setSingleLine(true); endpoint.setHint("https://your-service.example/recognize");
        endpoint.setText(SecurePrefs.get(this, "online_recognition_endpoint", ""));
        EditText token = new EditText(this); token.setSingleLine(true); token.setHint("Optional bearer token · stored encrypted");
        token.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_PASSWORD);
        token.setText(SecurePrefs.get(this, "online_recognition_token", ""));
        form.addView(endpoint); form.addView(token);
        new AlertDialog.Builder(this).setTitle("Online recognition")
                .setMessage("Configure a service you control or trust. The screenshot is sent off-device only when an Online recognition action is run and its explicit consent box is enabled. Expected JSON: {found:boolean, text:string, x:number, y:number, confidence:number}.")
                .setView(form).setNegativeButton("Cancel", null).setNeutralButton("Clear", (d, w) -> { SecurePrefs.remove(this, "online_recognition_endpoint"); SecurePrefs.remove(this, "online_recognition_token"); toast("Online recognition settings cleared"); })
                .setPositiveButton("Save", (d, w) -> {
                    String url = endpoint.getText().toString().trim();
                    if (!url.isEmpty() && !url.startsWith("https://")) { toast("Only HTTPS endpoints are accepted"); return; }
                    try { SecurePrefs.put(this, "online_recognition_endpoint", url); SecurePrefs.put(this, "online_recognition_token", token.getText().toString()); toast("Online recognition settings saved encrypted"); }
                    catch (Exception ex) { toast("Could not save encrypted endpoint settings"); }
                    endpoint.setText(""); token.setText("");
                }).show();
    }

    private int actionPosition(String wantedType) {
        for (int i = 0; i < ACTION_TYPES.length; i++) if (ACTION_TYPES[i].equals(wantedType)) return i;
        return 0;
    }

    /** Open the editor and use the existing live accessibility-node picker. */
    private void openFloatingButtonPicker() {
        showBuilder(null);
        if (actionType == null) return;
        actionType.setSelection(actionPosition("tap_button"));
        actionType.post(() -> beginAccessibilityPick(false, target, viewId, description, x1, y1));
    }

    /** Open the image-recognition editor and its normal Android image-document picker. */
    private void openFloatingImageRecognition() {
        showBuilder(null);
        if (actionType == null) return;
        actionType.setSelection(actionPosition("if_image"));
        actionType.post(() -> {
            pendingImageIndex = -2;
            Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE);
            startActivityForResult(pick, REQ_IMAGE);
        });
    }

    /** Open the OCR condition editor from the floating recognition tools. */
    private void openFloatingTextRecognition() {
        showBuilder(null);
        if (actionType == null) return;
        actionType.setSelection(actionPosition("if_ocr_text"));
    }

    /** Open the color condition editor and sample a color from the approved screen frame. */
    private void openFloatingColorRecognition() {
        showBuilder(null);
        if (actionType == null) return;
        actionType.setSelection(actionPosition("if_color"));
        actionType.post(this::beginScreenColorPick);
    }

    private void showSettings() {
        homeVisible = false;
        base("privacy and system access"); LinearLayout c = content(page());
        LinearLayout appearance = card(c); addText(appearance, "Appearance and panel style", 17, INK, true, 0, 0, 0, 6);
        addText(appearance, "Choose a complete color palette. The same accent and contrast colors are used by Mila's floating control panel.", 12, MUTED, false, 0, 0, 0, 8);
        Spinner palettePicker = new Spinner(this);
        String[] paletteLabels = MilaTheme.labels(); palettePicker.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, paletteLabels));
        palettePicker.setSelection(MilaTheme.indexOf(MilaTheme.selectedId(this)));
        appearance.addView(palettePicker, new LinearLayout.LayoutParams(-1, dp(46)));
        Button applyPalette = smallButton("Apply selected palette", true); appearance.addView(applyPalette);
        applyPalette.setOnClickListener(v -> { MilaTheme.save(this, MilaTheme.palettes()[palettePicker.getSelectedItemPosition()].id); applyThemePalette(); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); showSettings(); });
        EditText customBackground = field(appearance, "Custom background color · #RRGGBB", "#F7F7FC");
        EditText customAccent = field(appearance, "Custom accent color · #RRGGBB", "#6860D2");
        Button applyCustom = smallButton("Save custom color scheme", false); appearance.addView(applyCustom);
        applyCustom.setOnClickListener(v -> { if (MilaTheme.saveCustomColors(this, customBackground.getText().toString().trim(), customAccent.getText().toString().trim())) { applyThemePalette(); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); showSettings(); } else toast("Use valid hexadecimal colors such as #F7F7FC"); });
        addText(appearance, "Floating panel size", 12, MUTED, false, 0, 8, 0, 2);
        Spinner panelSizePicker = new Spinner(this); String[] panelSizes = {"Small", "Medium", "Large"}; panelSizePicker.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, panelSizes));
        String currentSize = MilaTheme.panelSize(this); panelSizePicker.setSelection("small".equals(currentSize) ? 0 : ("large".equals(currentSize) ? 2 : 1)); appearance.addView(panelSizePicker);
        addText(appearance, "Floating panel layout", 12, MUTED, false, 0, 8, 0, 2);
        Spinner panelOrientationPicker = new Spinner(this); String[] panelOrientations = {"Horizontal", "Vertical"}; panelOrientationPicker.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, panelOrientations));
        panelOrientationPicker.setSelection("vertical".equals(MilaTheme.panelOrientation(this)) ? 1 : 0); appearance.addView(panelOrientationPicker);
        Button applyPanel = smallButton("Apply floating panel layout", false); appearance.addView(applyPanel);
        applyPanel.setOnClickListener(v -> { MilaTheme.savePanelSize(this, new String[]{"small", "medium", "large"}[panelSizePicker.getSelectedItemPosition()]); MilaTheme.savePanelOrientation(this, panelOrientationPicker.getSelectedItemPosition() == 1 ? "vertical" : "horizontal"); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); toast("Floating panel layout updated"); showSettings(); });
        CheckBox lockFloatingPanel = settingCheck(appearance, "Lock floating controls in place", MilaTheme.panelDragLocked(this), MilaTheme::savePanelDragLocked);
        lockFloatingPanel.setOnCheckedChangeListener((buttonView, checked) -> { MilaTheme.savePanelDragLocked(this, checked); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); });
        Button resetPanelPosition = smallButton("Reset floating panel position", false); appearance.addView(resetPanelPosition);
        resetPanelPosition.setOnClickListener(v -> { MilaTheme.resetPanelPosition(this); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); toast("Floating panel position reset"); });
        LinearLayout defaults = card(c); addText(defaults, "Automation defaults", 17, INK, true, 0, 0, 0, 6);
        EditText defaultDelay = field(defaults, "Default delay after each action · milliseconds", String.valueOf(TaskStore.defaultActionDelayMs(this)));
        EditText defaultSwipe = field(defaults, "Default swipe / gesture duration · milliseconds", String.valueOf(TaskStore.defaultSwipeDurationMs(this)));
        EditText defaultOffset = field(defaults, "Default random tap offset · pixels", String.valueOf(TaskStore.defaultRandomOffsetPx(this)));
        EditText defaultWaitMin = field(defaults, "Default random-wait minimum · milliseconds", String.valueOf(TaskStore.defaultRandomWaitMinMs(this)));
        EditText defaultWaitMax = field(defaults, "Default random-wait maximum · milliseconds", String.valueOf(TaskStore.defaultRandomWaitMaxMs(this)));
        EditText defaultTaskRuntime = field(defaults, "Default task runtime safety limit · seconds (0 = unlimited)", String.valueOf(TaskStore.defaultTaskMaxRuntimeSeconds(this)));
        EditText defaultTaskActions = field(defaults, "Default task action-attempt limit (0 = unlimited)", String.valueOf(TaskStore.defaultTaskMaxActionExecutions(this)));
        EditText defaultRepeatCount = field(defaults, "Default repeat-click count", String.valueOf(TaskStore.defaultRepeatClickCount(this)));
        EditText defaultPauseMessage = field(defaults, "Pause message shown by pause actions and controls", TaskStore.pauseMessage(this));
        Button saveDefaults = button("Save automation defaults", true); defaults.addView(saveDefaults);
        saveDefaults.setOnClickListener(v -> { TaskStore.setDefaultActionDelayMs(this, clamp(number(defaultDelay, 250), 0, 60000)); TaskStore.setDefaultSwipeDurationMs(this, clamp(number(defaultSwipe, 400), 40, 60000)); TaskStore.setDefaultRandomOffsetPx(this, clamp(number(defaultOffset, 0), 0, 300)); TaskStore.setDefaultRandomWaitRange(this, clamp(number(defaultWaitMin, 300), 0, 600000), clamp(number(defaultWaitMax, 1200), 0, 600000)); TaskStore.setDefaultTaskMaxRuntimeSeconds(this, clamp(number(defaultTaskRuntime, 0), 0, 86400)); TaskStore.setDefaultTaskMaxActionExecutions(this, clamp(number(defaultTaskActions, 0), 0, 50000)); TaskStore.setDefaultRepeatClickCount(this, clamp(number(defaultRepeatCount, 3), 1, 999)); TaskStore.setPauseMessage(this, defaultPauseMessage.getText().toString()); toast("New-action and task-safety defaults saved"); });
        LinearLayout displaySettings = card(c); addText(displaySettings, "Editor and floating-panel display", 17, INK, true, 0, 0, 0, 6);
        settingCheck(displaySettings, "Apply post-action delays", TaskStore.actionDelayEnabled(this), TaskStore::setActionDelayEnabled);
        settingCheck(displaySettings, "Enable batch duration editing for selected actions", TaskStore.batchDurationEditingEnabled(this), TaskStore::setBatchDurationEditingEnabled);
        settingCheck(displaySettings, "Enable accessibility-event action recording", TaskStore.recordActionsEnabled(this), TaskStore::setRecordActionsEnabled);
        settingCheck(displaySettings, "Capture and replay raw touch paths while recording (including multi-touch)", TaskStore.rawTouchRecordingEnabled(this), TaskStore::setRawTouchRecordingEnabled);
        settingCheck(displaySettings, "Show labels beside floating-panel controls", TaskStore.showPanelText(this), TaskStore::setShowPanelText);
        settingCheck(displaySettings, "Show action durations in the sequence editor", TaskStore.showDuration(this), TaskStore::setShowDuration);
        settingCheck(displaySettings, "Show repeat counts in the sequence editor", TaskStore.showRepeat(this), TaskStore::setShowRepeat);
        settingCheck(displaySettings, "Show preview-only labels in the sequence editor", TaskStore.showPreview(this), TaskStore::setShowPreview);
        settingCheck(displaySettings, "Show live performance timer and executed-action count on floating panel", TaskStore.showPerformance(this), TaskStore::setShowPerformance);
        settingCheck(displaySettings, "Default new actions to save a failure screenshot when capture is active", TaskStore.failureScreenshotDefault(this), TaskStore::setFailureScreenshotDefault);
        settingCheck(displaySettings, "Show gesture trails", TaskStore.gestureTrailsEnabled(this), TaskStore::setGestureTrailsEnabled);
        addText(displaySettings, "Gesture trail opacity", 12, MUTED, false, 0, 8, 0, 2);
        android.widget.SeekBar trailOpacity = new android.widget.SeekBar(this); trailOpacity.setMax(90); trailOpacity.setProgress(TaskStore.gestureTrailOpacity(this) - 10); displaySettings.addView(trailOpacity);
        addText(displaySettings, "Gesture point size", 12, MUTED, false, 0, 8, 0, 2);
        android.widget.SeekBar pointSize = new android.widget.SeekBar(this); pointSize.setMax(19); pointSize.setProgress(TaskStore.pointSizeDp(this) - 1); displaySettings.addView(pointSize);
        Button saveDisplay = smallButton("Save gesture display settings", false); displaySettings.addView(saveDisplay);
        saveDisplay.setOnClickListener(v -> { TaskStore.setGestureTrailOpacity(this, trailOpacity.getProgress() + 10); TaskStore.setPointSizeDp(this, pointSize.getProgress() + 1); TaskStore.performAutoBackup(this); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); toast("Display settings saved"); });
        LinearLayout wallpaper = card(c); addText(wallpaper, "Automation keep-alive wallpaper", 17, INK, true, 0, 0, 0, 6);
        addText(wallpaper, "The reference app uses a live wallpaper to help keep its automation process available. This is optional and may replace your Home-screen wallpaper. Choose an image to open Android's own preview; your current wallpaper stays unchanged unless you confirm Set wallpaper there.", 12, MUTED, false, 0, 0, 0, 8);
        File savedWallpaper = MilaKeepAliveWallpaperService.imageFile(this);
        addText(wallpaper, "Selected image: " + (savedWallpaper != null && savedWallpaper.isFile() ? savedWallpaper.getName() : "none"), 11, MUTED, false, 0, 0, 0, 6);
        Button chooseKeepAliveWallpaper = button("Choose image and preview wallpaper", false); wallpaper.addView(chooseKeepAliveWallpaper);
        chooseKeepAliveWallpaper.setOnClickListener(v -> {
            Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*").addCategory(Intent.CATEGORY_OPENABLE);
            startActivityForResult(pick, REQ_WALLPAPER_IMAGE);
        });
        Button openWallpaperSettings = smallButton("Open Android wallpaper settings", false); wallpaper.addView(openWallpaperSettings);
        openWallpaperSettings.setOnClickListener(v -> {
            try { startActivity(new Intent(WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER)); }
            catch (Exception unavailable) { toast("Android live-wallpaper chooser is unavailable on this device"); }
        });
        LinearLayout privacy = card(c); addText(privacy, "Private by default", 17, INK, true, 0, 0, 0, 8);
        addText(privacy, "Tasks, variables, templates and run history remain on this device. Mila does not request broad contacts, SMS, call-log, microphone or account access. The contact widget uses Android's system contact picker and stores only the contact you select. Internet access is used only by explicitly enabled online-recognition or HTTPS automation actions.", 13, MUTED, false, 0, 0, 0, 8);
        addText(privacy, "Screen recognition uses Android MediaProjection after your explicit approval. OCR, image and color matching are processed locally. Capturing stops when you end the session or Android revokes access.", 13, MUTED, false, 0, 0, 0, 0);
        LinearLayout access = card(c); addText(access, "Android permissions", 16, INK, true, 0, 0, 0, 8);
        addText(access, "Accessibility: " + (isAccessibilityEnabled() ? "Enabled" : "Not enabled") + "  ·  Notification listener: " + (isNotificationListenerEnabled() ? "Enabled" : "Not enabled") + "  ·  Screen capture: " + (ScreenCaptureService.isRunning() ? "Active" : "Not active"), 12, MUTED, false, 0, 0, 0, 8);
        Button a = button("Accessibility service", false); access.addView(a); a.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)));
        Button n = button("Notification access", false); access.addView(n); n.setOnClickListener(v -> startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)));
        if (Build.VERSION.SDK_INT >= 33) {
            Button postNotifications = button("Allow Mila to show notifications", false); access.addView(postNotifications);
            postNotifications.setOnClickListener(v -> { if (checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) requestPermissions(new String[]{android.Manifest.permission.POST_NOTIFICATIONS}, 7105); else toast("Notification permission is already granted"); });
        }
        Button battery = button("Battery optimization settings", false); access.addView(battery); battery.setOnClickListener(v -> { try { startActivity(new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)); } catch (Exception e) { startActivity(new Intent(Settings.ACTION_SETTINGS)); } });
        if (Build.MANUFACTURER != null && (Build.MANUFACTURER.toLowerCase(java.util.Locale.ROOT).contains("xiaomi")
                || Build.MANUFACTURER.toLowerCase(java.util.Locale.ROOT).contains("redmi"))) {
            Button autoStart = button("Xiaomi / Redmi auto-start settings", false); access.addView(autoStart);
            autoStart.setOnClickListener(v -> {
                try {
                    Intent miui = new Intent("miui.intent.action.OP_AUTO_START");
                    if (miui.resolveActivity(getPackageManager()) != null) startActivity(miui);
                    else startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName())));
                } catch (Exception e) { startActivity(new Intent(Settings.ACTION_SETTINGS)); }
            });
        }
        Button screen = button("Start screen recognition permission", false); access.addView(screen); screen.setOnClickListener(v -> requestScreenCapture(null));
        Button remoteRecognition = button("Configure online recognition endpoint", false); access.addView(remoteRecognition); remoteRecognition.setOnClickListener(v -> showRemoteRecognitionSettings());
        Button stopScreen = button("Stop screen recognition session", false); access.addView(stopScreen); stopScreen.setOnClickListener(v -> { stopService(new Intent(this, ScreenCaptureService.class)); toast("Screen capture stopped"); showSettings(); });
        LinearLayout dataSettings = card(c); addText(dataSettings, "Run data and maintenance", 17, INK, true, 0, 0, 0, 6);
        Button clearRunHistory = button("Clear run history", false); dataSettings.addView(clearRunHistory);
        clearRunHistory.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Clear run history?").setMessage("This removes task/action history only. Lifetime app execution and runtime totals remain.").setNegativeButton("Cancel", null).setPositiveButton("Clear history", (d, w) -> { TaskStore.clearHistory(this); toast("Run history cleared"); }).show());
        Button resetActionCounters = button("Reset all action counters", false); dataSettings.addView(resetActionCounters);
        resetActionCounters.setOnClickListener(v -> new AlertDialog.Builder(this).setTitle("Reset action counters?").setMessage("This resets named Execution, Task and Time counter state. It does not delete run history or lifetime totals.").setNegativeButton("Cancel", null).setPositiveButton("Reset counters", (d, w) -> { TaskStore.resetAllCounters(this); toast("Action counters reset"); }).show());
        CheckBox autoBackup = new CheckBox(this); autoBackup.setText("Keep automatic local backups"); autoBackup.setTextColor(INK); autoBackup.setTextSize(13); autoBackup.setChecked(TaskStore.autoBackupEnabled(this));
        c.addView(autoBackup); autoBackup.setOnCheckedChangeListener((buttonView, checked) -> { TaskStore.setAutoBackupEnabled(this, checked); toast(checked ? "Automatic backups enabled" : "Automatic backups disabled"); });
        CheckBox dailyPersistentReset = new CheckBox(this); dailyPersistentReset.setText("Reset all persistent variables to defaults before the first automation run each day");
        dailyPersistentReset.setTextColor(INK); dailyPersistentReset.setTextSize(13); dailyPersistentReset.setChecked(TaskStore.dailyPersistentResetEnabled(this));
        c.addView(dailyPersistentReset); dailyPersistentReset.setOnCheckedChangeListener((buttonView, checked) -> { TaskStore.setDailyPersistentResetEnabled(this, checked); toast(checked ? "Daily persistent-variable reset enabled" : "Daily persistent-variable reset disabled"); });
        CheckBox gestureTrails = new CheckBox(this); gestureTrails.setText("Show temporary gesture trails while automations run");
        gestureTrails.setTextColor(INK); gestureTrails.setTextSize(13); gestureTrails.setChecked(TaskStore.gestureTrailsEnabled(this));
        c.addView(gestureTrails); gestureTrails.setOnCheckedChangeListener((buttonView, checked) -> { TaskStore.setGestureTrailsEnabled(this, checked); toast(checked ? "Gesture trails enabled" : "Gesture trails disabled"); });
        addText(c, "Automatic backups stay in private app storage · " + TaskStore.autoBackupPath(this), 11, MUTED, false, 0, 0, 0, 8);
        LinearLayout recognition = card(c); addText(recognition, "Visual recognition quality", 16, INK, true, 0, 0, 0, 6);
        Spinner precision = new Spinner(this); String[] precisionModes = {"balanced", "fast", "accurate"}; precision.setAdapter(new ArrayAdapter<>(this, android.R.layout.simple_spinner_dropdown_item, precisionModes));
        for (int i = 0; i < precisionModes.length; i++) if (precisionModes[i].equals(TaskStore.recognitionPrecision(this))) precision.setSelection(i);
        recognition.addView(precision); precision.setOnItemSelectedListener(new android.widget.AdapterView.OnItemSelectedListener() {
            private boolean first = true;
            @Override public void onItemSelected(android.widget.AdapterView<?> parent, View view, int position, long id) { if (first) { first = false; return; } TaskStore.setRecognitionPrecision(MainActivity.this, precisionModes[position]); }
            @Override public void onNothingSelected(android.widget.AdapterView<?> parent) { }
        });
        addText(recognition, "Fast scans fewer pixels; accurate uses a denser search grid and may take longer. Each action may override this setting.", 12, MUTED, false, 0, 6, 0, 0);
        Button backup = button("Backup / import / export", false); c.addView(backup); backup.setOnClickListener(v -> showBackupTools());
        Button back = button("Back to home", true); c.addView(back); back.setOnClickListener(v -> showHome());
    }

    private CheckBox settingCheck(LinearLayout parent, String label, boolean checked, java.util.function.BiConsumer<android.content.Context, Boolean> save) {
        CheckBox box = new CheckBox(this); box.setText(label); box.setTextColor(INK); box.setTextSize(13); box.setChecked(checked); parent.addView(box);
        box.setOnCheckedChangeListener((button, value) -> save.accept(this, value));
        return box;
    }

    private void requestTaskRun(JSONObject task) {
        if (task == null || !task.optBoolean("enabled", true)) { toast("This automation is disabled"); return; }
        if (!requireService()) return;
        if (requiresScreenCapture(task) && !ScreenCaptureService.isRunning()) { requestScreenCapture(task); return; }
        TaskStore.setLastManuallyRunTask(this, task.optString("id", ""));
        sendService(AutomationAccessibilityService.ACTION_RUN_TASK, task); toast("Starting " + task.optString("name", "automation"));
    }

    private boolean requiresScreenCapture(JSONObject task) {
        return requiresScreenCapture(task, new java.util.HashSet<>(), 0);
    }

    private boolean requiresScreenCapture(JSONObject task, java.util.Set<String> visited, int depth) {
        if (task == null || depth > 12) return false;
        String id = task.optString("id", ""); if (!id.isEmpty() && !visited.add(id)) return false;
        JSONArray steps = task.optJSONArray("steps"); if (steps == null) return false;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject s = steps.optJSONObject(i); if (s == null) continue;
            String type = s.optString("type");
            if (type.contains("image") || type.contains("color") || type.contains("ocr") || "scan_text".equals(type)) return true;
            if ("run_subtask".equals(type) && requiresScreenCapture(TaskStore.task(this, s.optString("task_id", "")), visited, depth + 1)) return true;
        }
        return false;
    }

    private void requestScreenCapture(JSONObject task) {
        pendingRunTask = task;
        try { MediaProjectionManager manager = (MediaProjectionManager) getSystemService(MEDIA_PROJECTION_SERVICE); startActivityForResult(manager.createScreenCaptureIntent(), REQ_CAPTURE); }
        catch (Exception e) { toast("Screen capture permission is not available on this device"); }
    }

    private void beginScreenColorPick() {
        Bitmap current = ScreenRecognition.frameCopy();
        if (current != null) {
            showScreenColorPicker(current);
            return;
        }
        pendingColorPicker = true;
        try {
            MediaProjectionManager manager = (MediaProjectionManager) getSystemService(MEDIA_PROJECTION_SERVICE);
            startActivityForResult(manager.createScreenCaptureIntent(), REQ_CAPTURE);
        } catch (Exception failure) {
            pendingColorPicker = false;
            toast("Screen color sampling needs Android screen-capture approval");
        }
    }

    private void waitForScreenColorFrame(int attempt) {
        if (!pendingColorPicker || isFinishing()) return;
        Bitmap frame = ScreenRecognition.frameCopy();
        if (frame != null) {
            pendingColorPicker = false;
            showScreenColorPicker(frame);
            return;
        }
        if (attempt >= 24) {
            pendingColorPicker = false;
            toast("No screen frame arrived. Start screen recognition and try again");
            return;
        }
        new Handler().postDelayed(() -> waitForScreenColorFrame(attempt + 1), 250L);
    }

    private void showScreenColorPicker(Bitmap frame) {
        ColorSampleDialog.show(this, frame, hex -> {
            if (color != null) color.setText(hex);
            toast("Selected screen color " + hex);
        });
    }

    private void pinTaskShortcut(JSONObject task) {
        if (Build.VERSION.SDK_INT < 26) { toast("Android 8.0 or later is required for pinned shortcuts"); return; }
        try {
            ShortcutManager manager = getSystemService(ShortcutManager.class);
            Intent launch = new Intent(this, MainActivity.class).setAction(ACTION_SHORTCUT).putExtra(AutomationAccessibilityService.EXTRA_TASK, task.toString());
            ShortcutInfo info = new ShortcutInfo.Builder(this, "mila-" + task.optString("id")).setShortLabel(task.optString("name", "Mila task").substring(0, Math.min(10, task.optString("name", "Mila task").length())))
                    .setLongLabel("Run " + task.optString("name")).setIcon(android.graphics.drawable.Icon.createWithResource(this, android.R.drawable.ic_media_play)).setIntent(launch).build();
            if (manager.isRequestPinShortcutSupported()) { manager.requestPinShortcut(info, null); toast("Shortcut request sent to launcher"); }
            else toast("This launcher does not support pinned shortcuts");
        } catch (Exception e) { toast("Could not create shortcut"); }
    }

    @Override protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == REQ_CAPTURE) {
            if (resultCode == RESULT_OK && data != null) {
                Intent capture = new Intent(this, ScreenCaptureService.class).setAction(ScreenCaptureService.ACTION_START)
                        .putExtra(ScreenCaptureService.EXTRA_RESULT_CODE, resultCode).putExtra(ScreenCaptureService.EXTRA_RESULT_DATA, data);
                if (Build.VERSION.SDK_INT >= 26) startForegroundService(capture); else startService(capture);
                if (pendingRunTask != null) { JSONObject toRun = pendingRunTask; pendingRunTask = null; TaskStore.setLastManuallyRunTask(this, toRun.optString("id", "")); new android.os.Handler().postDelayed(() -> sendService(AutomationAccessibilityService.ACTION_RUN_TASK, toRun), 1200); }
                else if (pendingColorPicker) new Handler().postDelayed(() -> waitForScreenColorFrame(0), 250L);
                else toast("Screen recognition is ready");
            } else { pendingRunTask = null; if (pendingColorPicker) { pendingColorPicker = false; toast("Screen color sampling was cancelled"); } else toast("Screen capture permission was not granted"); }
        } else if (requestCode == REQ_EXPORT && resultCode == RESULT_OK && data != null && data.getData() != null) {
            try (OutputStream out = getContentResolver().openOutputStream(data.getData())) { if (out != null) out.write(TaskStore.exportAll(this).toString(2).getBytes(StandardCharsets.UTF_8)); toast("Mila backup exported"); }
            catch (Exception e) { toast("Backup export failed"); }
        } else if (requestCode == REQ_IMPORT && resultCode == RESULT_OK && data != null && data.getData() != null) {
            Uri uri = data.getData(); new AlertDialog.Builder(this).setTitle("Replace local Mila data?").setMessage("The selected backup replaces tasks, folders, variables and history. Imported schedules/triggers, network requests, broadcasts and external launch are disabled until you review and re-enable them.")
                    .setNegativeButton("Cancel", null).setPositiveButton("Import", (d, w) -> importBackup(uri)).show();
        } else if (requestCode == REQ_CMMBK_IMPORT && resultCode == RESULT_OK && data != null && data.getData() != null) {
            previewCmmbkImport(data.getData());
        } else if (requestCode == REQ_IMAGE && resultCode == RESULT_OK && data != null && data.getData() != null) {
            Uri uri = data.getData(); try { getContentResolver().takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION); } catch (Exception ignored) { }
            if (imageUri != null) imageUri.setText(uri.toString());
        } else if (requestCode == REQ_WALLPAPER_IMAGE && resultCode == RESULT_OK && data != null && data.getData() != null) {
            prepareKeepAliveWallpaper(data.getData());
        }
    }

    private void prepareKeepAliveWallpaper(Uri uri) {
        if (uri == null) return;
        Intent preview = new Intent(WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER)
                .putExtra(WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT,
                        new ComponentName(this, MilaKeepAliveWallpaperService.class));
        if (preview.resolveActivity(getPackageManager()) == null) {
            toast("Android wallpaper preview is unavailable on this device");
            return;
        }
        File directory = new File(getFilesDir(), "keepalive-wallpaper");
        File image = new File(directory, "selected-image.bin");
        File pendingImage = new File(directory, "selected-image.pending");
        try {
            if (!directory.exists() && !directory.mkdirs()) throw new java.io.IOException("Could not create private wallpaper storage");
            long total = 0;
            try (InputStream input = getContentResolver().openInputStream(uri); FileOutputStream output = new FileOutputStream(pendingImage)) {
                if (input == null) throw new java.io.IOException("The selected image could not be opened");
                byte[] buffer = new byte[16384]; int read;
                while ((read = input.read(buffer)) != -1) {
                    total += read;
                    if (total > 25L * 1024L * 1024L) throw new java.io.IOException("Image exceeds the 25 MiB safety limit");
                    output.write(buffer, 0, read);
                }
                output.flush();
            }
            BitmapFactory.Options bounds = new BitmapFactory.Options(); bounds.inJustDecodeBounds = true;
            BitmapFactory.decodeFile(pendingImage.getAbsolutePath(), bounds);
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) throw new java.io.IOException("Selected file is not a supported image");
            android.system.Os.rename(pendingImage.getAbsolutePath(), image.getAbsolutePath());
            getSharedPreferences(MilaKeepAliveWallpaperService.PREFS, MODE_PRIVATE).edit()
                    .putString(MilaKeepAliveWallpaperService.IMAGE_PATH, image.getAbsolutePath()).apply();
            startActivity(preview);
        } catch (Exception failure) {
            if (pendingImage.exists()) pendingImage.delete();
            toast("Could not prepare the optional wallpaper: " + (failure.getMessage() == null ? "unsupported image" : failure.getMessage()));
        }
    }

    private void previewCmmbkImport(Uri uri) {
        if (uri == null) return;
        try (InputStream input = getContentResolver().openInputStream(uri)) {
            JSONObject report = CmmbkImporter.read(input);
            JSONObject sourceCounts = report.optJSONObject("source_counts");
            JSONObject conversions = report.optJSONObject("conversion_counts");
            JSONArray warnings = report.optJSONArray("warnings");
            StringBuilder summary = new StringBuilder();
            summary.append("Task bundles found: ").append(sourceCounts == null ? 0 : sourceCounts.optInt("bundles"));
            summary.append("\nTasks found: ").append(sourceCounts == null ? 0 : sourceCounts.optInt("tasks"));
            summary.append("\nSource action records: ").append(sourceCounts == null ? 0 : sourceCounts.optInt("actions"));
            summary.append("\nMapped action records: ").append(conversions == null ? 0 : conversions.optInt("converted_actions"));
            summary.append("\nPreserved but unsupported records: ").append(conversions == null ? 0 : conversions.optInt("preserved_unsupported_actions"));
            summary.append("\nUnresolved follow-up references: ").append(conversions == null ? 0 : conversions.optInt("unresolved_references"));
            summary.append("\nImage files preserved: ").append(conversions == null ? 0 : conversions.optInt("embedded_image_assets"));
            summary.append("\nImage files not embedded: ").append(conversions == null ? 0 : conversions.optInt("uncaptured_image_assets"));
            summary.append("\n\nImported tasks are appended, disabled, and require review. Original source action records are retained with the task. Unsupported recognition modes and unresolved jumps are not executed.");
            if (warnings != null && warnings.length() > 0) {
                summary.append("\n\nWarnings:");
                for (int i = 0; i < Math.min(8, warnings.length()); i++) summary.append("\n• ").append(warnings.optString(i));
                if (warnings.length() > 8) summary.append("\n…and ").append(warnings.length() - 8).append(" more");
            }
            new AlertDialog.Builder(this).setTitle("Review AutoClicker backup")
                    .setMessage(summary.toString()).setNegativeButton("Cancel", null)
                    .setPositiveButton("Append disabled tasks", (d, w) -> {
                        try {
                            int added = TaskStore.appendCmmbkImport(this, report);
                            toast(added + " reference task(s) imported · review before enabling");
                            showHome();
                        } catch (Exception error) { toast("Reference backup could not be added"); }
                    }).show();
        } catch (Exception failure) {
            toast("Could not read this CMmBK archive · verify the file is a complete backup");
        }
    }

    private void importBackup(Uri uri) {
        try (InputStream in = getContentResolver().openInputStream(uri); BufferedReader reader = new BufferedReader(new InputStreamReader(in, StandardCharsets.UTF_8))) {
            StringBuilder b = new StringBuilder(); String line; while ((line = reader.readLine()) != null) {
                if (b.length() + line.length() > 10 * 1024 * 1024) throw new java.io.IOException("Backup exceeds the 10 MiB import limit");
                b.append(line);
            }
            JSONObject parsed = new JSONObject(b.toString());
            if ("mila-task".equals(parsed.optString("format"))) importSharedTask(parsed.toString());
            else {
                JSONArray oldTasks = TaskStore.tasks(this);
                for (int i = 0; i < oldTasks.length(); i++) { JSONObject old = oldTasks.optJSONObject(i); if (old != null) TaskScheduler.cancelTask(this, old.optString("id")); }
                TaskStore.importAll(this, parsed); TaskScheduler.refreshAll(this); applyThemePalette(); sendService(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY, null); toast("Backup restored"); showHome();
            }
        } catch (Exception e) { toast("Backup could not be imported"); }
    }

    private EditText field(LinearLayout parent, String hint, String value) {
        EditText e = new EditText(this); e.setSingleLine(true); e.setTextSize(14); e.setTextColor(INK); e.setHintTextColor(MUTED); e.setHint(hint); e.setText(value); e.setPadding(dp(12), dp(8), dp(12), dp(8)); e.setBackground(round(palette.field, 12));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, dp(46)); p.bottomMargin = dp(6); parent.addView(e, p); return e;
    }
    private EditText multiLineField(LinearLayout parent, String hint, String value, int lines) {
        EditText e = new EditText(this); e.setSingleLine(false); e.setGravity(Gravity.TOP | Gravity.START); e.setTextSize(12); e.setTextColor(INK); e.setHintTextColor(MUTED);
        e.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_FLAG_MULTI_LINE | android.text.InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        e.setHint(hint); e.setText(value); e.setMinLines(lines); e.setMaxLines(Math.max(lines, 8)); e.setPadding(dp(12), dp(8), dp(12), dp(8)); e.setBackground(round(palette.field, 12));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, dp(88)); p.bottomMargin = dp(7); parent.addView(e, p); return e;
    }
    private LinearLayout card(LinearLayout parent) {
        LinearLayout box = new LinearLayout(this); box.setOrientation(LinearLayout.VERTICAL); box.setPadding(dp(16), dp(15), dp(16), dp(15)); box.setBackground(round(CARD, 18)); box.setElevation(dp(1));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2); p.bottomMargin = dp(11); parent.addView(box, p); return box;
    }
    private TextView text(String value, int size, int color, boolean bold) {
        TextView t = new TextView(this); t.setText(value); t.setTextSize(size); t.setTextColor(color); if (bold) t.setTypeface(Typeface.DEFAULT, Typeface.BOLD); return t;
    }
    private void addText(LinearLayout parent, String value, int size, int color, boolean bold, int left, int top, int right, int bottom) {
        TextView t = text(value, size, color, bold); t.setPadding(dp(left), dp(top), dp(right), dp(bottom)); parent.addView(t);
    }
    private Button button(String value, boolean primary) {
        Button b = new Button(this); b.setText(value); b.setAllCaps(false); b.setTextSize(14); b.setTypeface(Typeface.DEFAULT, Typeface.BOLD); b.setTextColor(primary ? Color.WHITE : PURPLE); b.setBackground(round(primary ? PURPLE : palette.secondary, 13)); b.setMinHeight(dp(46)); return b;
    }
    private Button smallButton(String value, boolean primary) { Button b = button(value, primary); b.setTextSize(12); b.setMinHeight(dp(38)); return b; }
    private Button navButton(String value) { Button b = button(value, false); b.setTextSize(12); return b; }
    private GradientDrawable round(int color, int radius) { GradientDrawable d = new GradientDrawable(); d.setColor(color); d.setCornerRadius(dp(radius)); return d; }
    private GradientDrawable circle(int color) { return round(color, 40); }
    private int dp(float n) { return (int) (n * getResources().getDisplayMetrics().density + 0.5f); }
    private int number(EditText e, int fallback) { try { return Integer.parseInt(e.getText().toString().trim()); } catch (Exception ignored) { return fallback; } }
    private int clamp(int v, int min, int max) { return Math.max(min, Math.min(max, v)); }
    private void toast(String message) { Toast.makeText(this, message, Toast.LENGTH_SHORT).show(); }
    private boolean isNotificationAccessEnabled() {
        String enabled = Settings.Secure.getString(getContentResolver(), "enabled_notification_listeners");
        return enabled != null && enabled.contains(getPackageName());
    }
    private boolean requireService() {
        if (isAccessibilityEnabled()) return true;
        new AlertDialog.Builder(this).setTitle("Enable Mila automation").setMessage("Android requires the Mila Accessibility service before it can replay actions in other apps.")
                .setNegativeButton("Not now", null).setPositiveButton("Open settings", (d, w) -> startActivity(new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))).show(); return false;
    }
    private void sendService(String action, JSONObject task) {
        Intent intent = new Intent(action).setPackage(getPackageName()); if (task != null) intent.putExtra(AutomationAccessibilityService.EXTRA_TASK, task.toString()); sendBroadcast(intent);
    }
}
