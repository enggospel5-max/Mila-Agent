package com.mila.agent;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Bitmap;
import android.media.projection.MediaProjectionManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.text.TextUtils;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.InputStream;
import java.io.ByteArrayOutputStream;
import java.util.Arrays;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;

/** Flutter UI host and platform boundary for Mila's native automation services. */
public final class MilaFlutterActivity extends FlutterActivity {
    private static final String CHANNEL = "mila.agent/native";
    private static final int REQUEST_SCREEN_CAPTURE = 7160;
    private static final int REQUEST_CMMBK_IMPORT = 7161;
    private static final int REQUEST_IMAGE_PICK = 7162;
    private static final int REQUEST_WALLPAPER_PICK = 7163;
    private static final int REQUEST_TEXT_LIST_PICK = 7164;
    private static final int REQUEST_TEXT_LIST_EXPORT = 7165;
    private String pendingTaskId;
    private MethodChannel.Result pendingCmmbkPicker;
    private MethodChannel.Result pendingImagePicker;
    private MethodChannel.Result pendingWallpaperPicker;
    private MethodChannel.Result pendingTextListPicker;
    private MethodChannel.Result pendingTextListExporter;
    private String pendingTextListExportContent;
    private MethodChannel.Result pendingColorFrameResult;
    private MethodChannel.Result pendingScreenCapturePermission;
    private final android.os.Handler mainHandler = new android.os.Handler(android.os.Looper.getMainLooper());
    private final Map<String, JSONObject> pendingCmmbkReports = new HashMap<>();
    private final java.util.concurrent.ExecutorService importExecutor =
            java.util.concurrent.Executors.newSingleThreadExecutor();
    private final java.util.concurrent.ExecutorService aiExecutor =
            java.util.concurrent.Executors.newSingleThreadExecutor();
    private EventChannel.EventSink eventSink;
    private BroadcastReceiver selectionReceiver;
    private final List<Map<String, Object>> pendingLaunchEvents = new ArrayList<>();

    @Override
    protected void onCreate(android.os.Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        handleLaunchIntent(getIntent());
    }

    @Override
    protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        handleLaunchIntent(intent);
    }

    @Override
    protected void onResume() {
        super.onResume();
        handleLaunchIntent(getIntent());
    }

    private void handleLaunchIntent(Intent intent) {
        if (intent == null) return;
        String action = intent.getAction();
        if (MainActivity.ACTION_SHORTCUT.equals(action)) {
            String raw = intent.getStringExtra(AutomationAccessibilityService.EXTRA_TASK);
            if (raw == null) {
                String encoded = intent.getStringExtra("task_json_base64");
                if (encoded != null) try {
                    raw = new String(android.util.Base64.decode(encoded, android.util.Base64.DEFAULT),
                            java.nio.charset.StandardCharsets.UTF_8);
                } catch (Exception ignored) { raw = null; }
            }
            if (raw != null) {
                Intent run = new Intent(AutomationAccessibilityService.ACTION_RUN_TASK).setPackage(getPackageName());
                run.putExtra(AutomationAccessibilityService.EXTRA_TASK, raw);
                sendBroadcast(run);
            }
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_PROMPT_INPUT.equals(action)) {
            Map<String, Object> event = new HashMap<>();
            event.put("event", "promptInput");
            event.put("prompt", intent.getStringExtra(MainActivity.EXTRA_PROMPT_TEXT));
            event.put("variable", intent.getStringExtra(MainActivity.EXTRA_PROMPT_VARIABLE));
            event.put("defaultValue", intent.getStringExtra(MainActivity.EXTRA_PROMPT_DEFAULT));
            event.put("timeoutSeconds", intent.getIntExtra(MainActivity.EXTRA_PROMPT_TIMEOUT_SECONDS, 30));
            postLaunchEvent(event);
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_PROMPT_CHOICE.equals(action)) {
            Map<String, Object> event = new HashMap<>();
            event.put("event", "promptChoice");
            event.put("prompt", intent.getStringExtra(MainActivity.EXTRA_PROMPT_TEXT));
            event.put("variable", intent.getStringExtra(MainActivity.EXTRA_PROMPT_VARIABLE));
            event.put("choicesJson", intent.getStringExtra(MainActivity.EXTRA_CHOICE_ITEMS));
            event.put("timeoutSeconds", intent.getIntExtra(MainActivity.EXTRA_PROMPT_TIMEOUT_SECONDS, 30));
            postLaunchEvent(event);
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_OPEN_PANEL.equals(action) || Intent.ACTION_MAIN.equals(action)) {
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_OPEN_SETTINGS.equals(action)) {
            postRouteEvent("settings", null);
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_OPEN_BUTTON_PICKER.equals(action)) {
            postRouteEvent("buttonPicker", "tap_button");
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_OPEN_IMAGE_RECOGNITION.equals(action)) {
            postRouteEvent("imageRecognition", "if_image");
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_OPEN_TEXT_RECOGNITION.equals(action)) {
            postRouteEvent("textRecognition", "if_ocr_text");
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_OPEN_COLOR_RECOGNITION.equals(action)) {
            postRouteEvent("colorRecognition", "if_color");
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_FLUTTER_ROUTE.equals(action)) {
            postRouteEvent(intent.getStringExtra("flutter_route"), intent.getStringExtra("task_id"));
            clearOneShotLaunchIntent();
            return;
        }
        if (MainActivity.ACTION_EXTERNAL_RUN_TASK.equals(action)) {
            String id = intent.getStringExtra("task_id");
            org.json.JSONObject task = TaskStore.task(this, id);
            if (task != null && task.optBoolean("enabled", true) && task.optBoolean("external_run_enabled", false)) {
                TaskStore.setLastManuallyRunTask(this, id);
                TaskScheduler.runOrQueue(this, task, true);
            }
            clearOneShotLaunchIntent();
            return;
        }
        if (Intent.ACTION_VIEW.equals(action) && intent.getData() != null) {
            Uri data = intent.getData();
            if ("cmm".equalsIgnoreCase(data.getScheme()) && "action".equalsIgnoreCase(data.getHost())
                    && "/task".equals(data.getPath())) {
                String sourceKey = data.getQueryParameter("key");
                org.json.JSONObject task = TaskStore.taskByReferenceKey(this, sourceKey);
                if (task != null && task.optBoolean("external_run_enabled", false)
                        && task.optBoolean("enabled", true)) {
                    TaskStore.setLastManuallyRunTask(this, task.optString("id", ""));
                    TaskScheduler.runOrQueue(this, task, true);
                }
                clearOneShotLaunchIntent();
                return;
            }
            String segment = data.getLastPathSegment();
            if (segment != null && segment.toLowerCase(java.util.Locale.ROOT).endsWith(".cmmbk")) {
                Map<String, Object> event = new HashMap<>();
                event.put("event", "incomingCmmbk");
                event.put("uri", data.toString());
                postLaunchEvent(event);
                clearOneShotLaunchIntent();
                return;
            }
        }
        if (Intent.ACTION_SEND.equals(action)) {
            String shared = intent.getStringExtra(Intent.EXTRA_TEXT);
            if (shared == null && intent.getCharSequenceExtra(Intent.EXTRA_TEXT) != null)
                shared = intent.getCharSequenceExtra(Intent.EXTRA_TEXT).toString();
            if (shared != null && (shared.trim().startsWith("{") || SecureTaskShare.isEncrypted(shared))) {
                Map<String, Object> event = new HashMap<>();
                event.put("event", "sharedTask");
                event.put("content", shared.trim());
                postLaunchEvent(event);
                clearOneShotLaunchIntent();
                return;
            }
        }
        clearOneShotLaunchIntent();
    }

    private void clearOneShotLaunchIntent() {
        setIntent(new Intent(this, MilaFlutterActivity.class));
    }

    private void postRouteEvent(String route, String detail) {
        Map<String, Object> event = new HashMap<>();
        event.put("event", "openRoute");
        event.put("route", route == null ? "home" : route);
        if (detail != null) event.put("detail", detail);
        postLaunchEvent(event);
    }

    private void postLaunchEvent(Map<String, Object> event) {
        if (eventSink != null) {
            runOnUiThread(() -> {
                if (eventSink != null) eventSink.success(event);
                else pendingLaunchEvents.add(event);
            });
        } else {
            pendingLaunchEvents.add(event);
        }
    }

    private void flushPendingLaunchEvents() {
        if (eventSink == null || pendingLaunchEvents.isEmpty()) return;
        List<Map<String, Object>> queued = new ArrayList<>(pendingLaunchEvents);
        pendingLaunchEvents.clear();
        for (Map<String, Object> event : queued) eventSink.success(event);
    }


    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
                .setMethodCallHandler(this::handleMethodCall);
        new EventChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), "mila.agent/events")
                .setStreamHandler(new EventChannel.StreamHandler() {
                    @Override public void onListen(Object arguments, EventChannel.EventSink sink) {
                        eventSink = sink;
                        registerSelectionReceiver();
                        flushPendingLaunchEvents();
                    }
                    @Override public void onCancel(Object arguments) {
                        eventSink = null;
                        unregisterSelectionReceiver();
                    }
                });
    }

    private void importCmmbkUri(Uri selected, MethodChannel.Result response) {
        if (selected == null) {
            response.error("INVALID_URI", "Reference archive URI is missing", null);
            return;
        }
        importExecutor.execute(() -> {
            JSONObject report = null;
            Exception failure = null;
            try (InputStream input = getContentResolver().openInputStream(selected)) {
                if (input == null) throw new java.io.IOException("Could not read reference archive");
                report = CmmbkImporter.read(input);
            } catch (Exception error) {
                failure = error;
            }
            JSONObject finalReport = report;
            Exception finalFailure = failure;
            runOnUiThread(() -> {
                if (finalFailure != null) {
                    response.error("CMMBK_IMPORT_FAILED",
                            finalFailure.getMessage() == null ? "Could not read reference archive" : finalFailure.getMessage(), null);
                    return;
                }
                try {
                    String token = "cmmbk-" + System.currentTimeMillis();
                    pendingCmmbkReports.put(token, finalReport);
                    JSONObject sourceCounts = finalReport.optJSONObject("source_counts");
                    JSONObject conversionCounts = finalReport.optJSONObject("conversion_counts");
                    JSONArray incomingTasks = finalReport.optJSONArray("tasks");
                    response.success(mapOf(
                            "token", token,
                            "taskCount", incomingTasks == null ? 0 : incomingTasks.length(),
                            "archiveSize", finalReport.optLong("archive_size", 0L),
                            "sourceCounts", jsonValue(sourceCounts),
                            "conversionCounts", jsonValue(conversionCounts),
                            "warnings", jsonValue(finalReport.optJSONArray("warnings"))
                    ));
                } catch (Exception error) {
                    response.error("CMMBK_IMPORT_FAILED", "Could not prepare archive preview", null);
                }
            });
        });
    }

    private void registerSelectionReceiver() {
        if (selectionReceiver != null) return;
        selectionReceiver = new BroadcastReceiver() {
            @Override public void onReceive(Context context, Intent intent) {
                if (eventSink == null || intent == null) return;
                Map<String, Object> payload = new HashMap<>();
                payload.put("event", intent.getAction());
                android.os.Bundle extras = intent.getExtras();
                if (extras != null) {
                    for (String key : extras.keySet()) payload.put(key, extras.get(key));
                }
                eventSink.success(payload);
            }
        };
        IntentFilter filter = new IntentFilter(AutomationAccessibilityService.ACTION_NODE_PICKED);
        filter.addAction(AutomationAccessibilityService.ACTION_AREA_PICKED);
        filter.addAction(AutomationAccessibilityService.ACTION_POINT_PICKED);
        filter.addAction(AutomationAccessibilityService.ACTION_IMAGE_PICKED);
        filter.addAction(AutomationAccessibilityService.ACTION_TEXT_PICKED);
        filter.addAction(AutomationAccessibilityService.ACTION_COLOR_PICKED);
        filter.addAction(AutomationAccessibilityService.ACTION_PICK_FAILED);
        filter.addAction(AutomationAccessibilityService.ACTION_SINGLE_STEP_RESULT);
        filter.addAction(AutomationAccessibilityService.ACTION_SINGLE_BRANCH_RESULT);
        filter.addAction(AutomationAccessibilityService.ACTION_FLOATING_CONTROL);
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(selectionReceiver, filter, Context.RECEIVER_NOT_EXPORTED);
        else registerReceiver(selectionReceiver, filter);
    }

    private void unregisterSelectionReceiver() {
        if (selectionReceiver == null) return;
        try { unregisterReceiver(selectionReceiver); } catch (Exception ignored) { }
        selectionReceiver = null;
    }

    @Override
    protected void onDestroy() {
        unregisterSelectionReceiver();
        if (pendingCmmbkPicker != null) {
            pendingCmmbkPicker.error("CANCELLED", "CMmBK import activity closed", null);
            pendingCmmbkPicker = null;
        }
        if (pendingImagePicker != null) {
            pendingImagePicker.error("CANCELLED", "Image picker closed", null);
            pendingImagePicker = null;
        }
        if (pendingWallpaperPicker != null) {
            pendingWallpaperPicker.error("CANCELLED", "Wallpaper picker closed", null);
            pendingWallpaperPicker = null;
        }
        if (pendingColorFrameResult != null) {
            pendingColorFrameResult.error("CANCELLED", "Screen color picker closed", null);
            pendingColorFrameResult = null;
        }
        if (pendingScreenCapturePermission != null) {
            pendingScreenCapturePermission.error("CANCELLED", "Screen access request closed", null);
            pendingScreenCapturePermission = null;
        }
        mainHandler.removeCallbacksAndMessages(null);
        pendingCmmbkReports.clear();
        importExecutor.shutdownNow();
        aiExecutor.shutdownNow();
        super.onDestroy();
    }

    private void handleMethodCall(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "submitPromptResult": {
                    String variable = stringArgument(call, "variable");
                    String value = stringArgument(call, "value");
                    Intent response = new Intent(AutomationAccessibilityService.ACTION_INPUT_RESULT)
                            .setPackage(getPackageName())
                            .putExtra(AutomationAccessibilityService.EXTRA_INPUT_VARIABLE, variable)
                            .putExtra(AutomationAccessibilityService.EXTRA_INPUT_VALUE, value);
                    sendBroadcast(response);
                    result.success(null);
                    return;
                }
                case "previewCmmbkUri": {
                    Uri selected = Uri.parse(stringArgument(call, "uri"));
                    importCmmbkUri(selected, result);
                    return;
                }
                case "getAiChatSettings":
                    result.success(jsonValue(AiChatClient.settings(this)));
                    return;
                case "saveAiChatSettings": {
                    JSONObject settings = AiChatClient.saveSettings(
                            this,
                            stringArgument(call, "endpoint"),
                            stringArgument(call, "model"),
                            stringArgument(call, "token"));
                    result.success(jsonValue(settings));
                    return;
                }
                case "clearAiChatSettings":
                    result.success(jsonValue(AiChatClient.clearSettings(this)));
                    return;
                case "sendAiChatMessage": {
                    String prompt = stringArgument(call, "prompt");
                    JSONObject task = objectArgument(call, "task");
                    JSONArray catalog = arrayArgument(call, "actionCatalog");
                    aiExecutor.execute(() -> {
                        try {
                            JSONObject response = AiChatClient.complete(this, prompt, task, catalog);
                            Object converted = jsonValue(response);
                            runOnUiThread(() -> result.success(converted));
                        } catch (Exception error) {
                            String message = error.getMessage() == null
                                    ? "AI request failed"
                                    : error.getMessage();
                            runOnUiThread(() -> result.error("AI_CHAT_ERROR", message, null));
                        }
                    });
                    return;
                }
                case "getDashboard":
                    result.success(dashboard());
                    return;
                case "saveTask": {
                    JSONObject task = objectArgument(call, "task");
                    if (task == null) throw new JSONException("Task payload is missing");
                    TaskStore.saveTask(this, task);
                    TaskScheduler.refresh(this, task);
                    result.success(mapOf("saved", true, "id", task.optString("id", "")));
                    return;
                }
                case "updateDartRunState": {
                    Intent state = new Intent(AutomationAccessibilityService.ACTION_UPDATE_DART_RUN_STATE)
                            .setPackage(getPackageName())
                            .putExtra("running", booleanArgument(call, "running", false))
                            .putExtra("paused", booleanArgument(call, "paused", false))
                            .putExtra("task_id", stringArgument(call, "taskId"))
                            .putExtra("task_name", stringArgument(call, "taskName"))
                            .putExtra("current_step", stringArgument(call, "currentStep"))
                            .putExtra("completed_actions", parseInt(argumentValue(call, "completedActions"), 0))
                            .putExtra("failed_actions", parseInt(argumentValue(call, "failedActions"), 0))
                            .putExtra("retry_count", parseInt(argumentValue(call, "retryCount"), 0))
                            .putExtra("elapsed_ms", Math.max(0L, parseLong(argumentValue(call, "elapsedMs"), 0L)));
                    sendBroadcast(state);
                    result.success(null);
                    return;
                }
                case "executeSingleStep": {
                    if (!isAccessibilityEnabled()) {
                        result.success(mapOf("started", false,
                                "message", "Enable Mila Accessibility before running this action"));
                        return;
                    }
                    if (!AutomationAccessibilityService.isServiceConnected()) {
                        result.success(mapOf("started", false,
                                "message", "Mila Accessibility is enabled but Android has not connected the service yet. Reopen Mila or the Accessibility settings."));
                        return;
                    }
                    JSONObject task = objectArgument(call, "task");
                    JSONObject step = objectArgument(call, "step");
                    String requestId = stringArgument(call, "requestId");
                    if (task == null || step == null || requestId.trim().isEmpty()) {
                        result.error("INVALID_ACTION", "Task, step and request ID are required", null);
                        return;
                    }
                    Intent command = new Intent(AutomationAccessibilityService.ACTION_EXECUTE_SINGLE_STEP)
                            .setPackage(getPackageName())
                            .putExtra("single_task_json", task.toString())
                            .putExtra("single_step_json", step.toString())
                            .putExtra("request_id", requestId);
                    sendBroadcast(command);
                    result.success(mapOf("started", true));
                    return;
                }
                case "cancelSingleStep":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_CANCEL_SINGLE_STEP);
                    result.success(null);
                    return;
                case "evaluateSingleBranch": {
                    if (!isAccessibilityEnabled()) {
                        result.success(mapOf("matched", false, "message", "Accessibility is not enabled"));
                        return;
                    }
                    if (!AutomationAccessibilityService.isServiceConnected()) {
                        result.success(mapOf("started", false, "matched", false,
                                "message", "Mila Accessibility service is not connected"));
                        return;
                    }
                    JSONObject branch = objectArgument(call, "branch");
                    String requestId = stringArgument(call, "requestId");
                    if (branch == null || requestId.trim().isEmpty()) {
                        result.error("INVALID_BRANCH", "Branch and request ID are required", null);
                        return;
                    }
                    Intent command = new Intent(AutomationAccessibilityService.ACTION_EVALUATE_SINGLE_BRANCH)
                            .setPackage(getPackageName())
                            .putExtra("branch_json", branch.toString())
                            .putExtra("request_id", requestId);
                    sendBroadcast(command);
                    result.success(mapOf("started", true));
                    return;
                }
                case "requestScreenCapture": {
                    if (ScreenCaptureService.isRunning()) {
                        result.success(mapOf("granted", true, "running", true));
                        return;
                    }
                    if (pendingScreenCapturePermission != null) {
                        result.error("REQUEST_IN_PROGRESS", "A screen-access request is already open", null);
                        return;
                    }
                    pendingScreenCapturePermission = result;
                    requestScreenCapture();
                    return;
                }
                case "runTask": {
                    String id = stringArgument(call, "taskId");
                    JSONObject task = TaskStore.task(this, id);
                    if (task == null || !task.optBoolean("enabled", true)) {
                        result.success(mapOf("started", false, "message",
                                task == null ? "Automation not found" : "This automation is disabled"));
                        return;
                    }
                    if (requiresScreenCapture(task, new java.util.HashSet<>(), 0) && !ScreenCaptureService.isRunning()) {
                        pendingTaskId = id;
                        requestScreenCapture();
                        result.success(mapOf("started", false, "requiresScreenCapture", true,
                                "message", "Approve screen capture to run this automation"));
                        return;
                    }
                    TaskStore.setLastManuallyRunTask(this, id);
                    boolean started = TaskScheduler.runOrQueue(this, task, true);
                    result.success(mapOf("started", started, "queued", !started,
                            "message", started ? "Automation started" : "Automation queued"));
                    return;
                }
                case "setTaskEnabled": {
                    String id = stringArgument(call, "taskId");
                    JSONObject task = TaskStore.task(this, id);
                    if (task == null) { result.error("NOT_FOUND", "Automation not found", null); return; }
                    task.put("enabled", booleanArgument(call, "enabled", true));
                    TaskStore.saveTask(this, task);
                    TaskScheduler.refresh(this, task);
                    result.success(null);
                    return;
                }
                case "deleteTask": {
                    String id = stringArgument(call, "taskId");
                    TaskScheduler.cancelTask(this, id);
                    TaskStore.deleteTask(this, id);
                    result.success(null);
                    return;
                }
                case "duplicateTask": {
                    JSONObject task = TaskStore.task(this, stringArgument(call, "taskId"));
                    if (task == null) { result.error("NOT_FOUND", "Automation not found", null); return; }
                    JSONObject copy = new JSONObject(task.toString());
                    copy.put("id", "task-" + System.currentTimeMillis());
                    copy.put("name", task.optString("name", "Automation") + " copy");
                    copy.put("created_at", System.currentTimeMillis());
                    copy.put("updated_at", System.currentTimeMillis());
                    TaskStore.saveTask(this, copy);
                    TaskScheduler.refresh(this, copy);
                    result.success(mapOf("id", copy.optString("id")));
                    return;
                }
                case "saveVariable": {
                    JSONObject variable = objectArgument(call, "variable");
                    if (variable == null) throw new JSONException("Variable payload is missing");
                    TaskStore.saveVariableObject(this, variable);
                    TaskStore.performAutoBackup(this);
                    result.success(null);
                    return;
                }
                case "deleteVariable":
                    TaskStore.deleteVariable(this, stringArgument(call, "name"));
                    TaskStore.performAutoBackup(this);
                    result.success(null);
                    return;
                case "resetVariable":
                    TaskStore.resetVariable(this, stringArgument(call, "name"));
                    TaskStore.performAutoBackup(this);
                    result.success(null);
                    return;
                case "saveTextGroup": {
                    String name = stringArgument(call, "name");
                    JSONArray items = arrayArgument(call, "items");
                    TaskStore.saveTextGroup(this, name, items);
                    result.success(null);
                    return;
                }
                case "deleteTextGroup":
                    TaskStore.deleteTextGroup(this, stringArgument(call, "id"));
                    result.success(null);
                    return;
                case "saveActionGroupTemplate":
                    TaskStore.saveActionGroupTemplate(this, stringArgument(call, "name"), arrayArgument(call, "steps"));
                    result.success(null);
                    return;
                case "deleteActionGroupTemplate":
                    TaskStore.deleteActionGroupTemplate(this, stringArgument(call, "id"));
                    result.success(null);
                    return;
                case "saveAssetGroup":
                    TaskStore.saveAssetGroup(this, stringArgument(call, "name"));
                    result.success(null);
                    return;
                case "renameAssetGroup":
                    result.success(TaskStore.renameAssetGroup(this,
                            stringArgument(call, "oldName"), stringArgument(call, "newName")));
                    return;
                case "deleteAssetGroup":
                    result.success(TaskStore.deleteAssetGroup(this, stringArgument(call, "name")));
                    return;
                case "saveRecognitionAsset": {
                    TaskStore.saveRecognitionAsset(this, stringArgument(call, "name"),
                            stringArgument(call, "kind"), stringArgument(call, "value"),
                            stringArgument(call, "group"));
                    result.success(null);
                    return;
                }
                case "deleteRecognitionAsset":
                    TaskStore.deleteRecognitionAsset(this, stringArgument(call, "id"));
                    result.success(null);
                    return;
                case "moveRecognitionAsset":
                    TaskStore.moveRecognitionAsset(this, stringArgument(call, "assetId"),
                            stringArgument(call, "group"));
                    result.success(null);
                    return;
                case "saveFolder":
                    TaskStore.saveFolder(this, stringArgument(call, "name"));
                    result.success(null);
                    return;
                case "deleteFolder":
                    TaskStore.deleteFolder(this, stringArgument(call, "name"));
                    result.success(null);
                    return;
                case "runFolder": {
                    String folder = stringArgument(call, "name");
                    JSONArray all = TaskStore.tasks(this);
                    int started = 0;
                    for (int i = 0; i < all.length(); i++) {
                        JSONObject task = all.optJSONObject(i);
                        if (task == null || !folder.equals(task.optString("folder"))
                                || !task.optBoolean("enabled", true)) continue;
                        if (TaskScheduler.runOrQueue(this, task, true)) started++;
                    }
                    result.success(mapOf("started", started));
                    return;
                }
                case "clearHistory":
                    TaskStore.clearHistory(this);
                    result.success(null);
                    return;
                case "resetCounters":
                    TaskStore.resetAllCounters(this);
                    result.success(null);
                    return;
                case "exportBackup":
                    result.success(TaskStore.exportAll(this).toString());
                    return;
                case "pickTextListFile":
                    if (pendingTextListPicker != null) {
                        result.error("BUSY", "A text-list picker is already open", null);
                        return;
                    }
                    pendingTextListPicker = result;
                    try {
                        Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                                .setType("*/*")
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION
                                        | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
                        startActivityForResult(picker, REQUEST_TEXT_LIST_PICK);
                    } catch (Exception error) {
                        pendingTextListPicker = null;
                        result.error("PICKER_UNAVAILABLE", "Could not open Android's file picker", null);
                    }
                    return;
                case "exportTextListFile": {
                    if (pendingTextListExporter != null) {
                        result.error("BUSY", "A text-list export is already open", null);
                        return;
                    }
                    String content = stringArgument(call, "content");
                    String fileName = stringArgument(call, "fileName");
                    if (content.isEmpty()) throw new IllegalArgumentException("No text-list content to export");
                    if (fileName.isEmpty()) fileName = "mila-text-list.txt";
                    pendingTextListExportContent = content;
                    pendingTextListExporter = result;
                    try {
                        Intent picker = new Intent(Intent.ACTION_CREATE_DOCUMENT)
                                .setType("text/plain")
                                .addCategory(Intent.CATEGORY_OPENABLE)
                                .putExtra(Intent.EXTRA_TITLE, fileName);
                        startActivityForResult(picker, REQUEST_TEXT_LIST_EXPORT);
                    } catch (Exception error) {
                        pendingTextListExporter = null;
                        pendingTextListExportContent = null;
                        result.error("EXPORT_PICKER_UNAVAILABLE", "Could not open Android's save dialog", null);
                    }
                    return;
                }
                case "pickCmmbkArchive":
                    if (pendingCmmbkPicker != null) {
                        result.error("BUSY", "A reference archive picker is already open", null);
                        return;
                    }
                    pendingCmmbkPicker = result;
                    try {
                        Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                                .setType("*/*").addCategory(Intent.CATEGORY_OPENABLE);
                        startActivityForResult(picker, REQUEST_CMMBK_IMPORT);
                    } catch (Exception error) {
                        pendingCmmbkPicker = null;
                        result.error("PICKER_UNAVAILABLE", "Could not open Android's file picker", null);
                    }
                    return;
                case "importCmmbkReport": {
                    String token = stringArgument(call, "token");
                    JSONObject report = pendingCmmbkReports.remove(token);
                    if (report == null) throw new JSONException("The reference archive preview expired; select it again");
                    int added = TaskStore.appendCmmbkImport(this, report);
                    TaskScheduler.refreshAll(this);
                    result.success(mapOf("added", added));
                    return;
                }
                case "shareText": {
                    String text = stringArgument(call, "text");
                    if (text.isEmpty()) throw new IllegalArgumentException("Nothing to share");
                    Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text);
                    startActivity(Intent.createChooser(send, "Share encrypted Mila task"));
                    result.success(null);
                    return;
                }
                case "createTaskShare": {
                    JSONObject task = TaskStore.task(this, stringArgument(call, "taskId"));
                    if (task == null) {
                        result.error("NOT_FOUND", "Automation not found", null);
                        return;
                    }
                    char[] password = stringArgument(call, "password").toCharArray();
                    try {
                        if (password.length < 8) throw new IllegalArgumentException("Use at least 8 characters");
                        JSONArray assets = TaskStore.recognitionAssetsForTask(this, task);
                        JSONObject share = new JSONObject()
                                .put("format", "mila-task")
                                .put("schema", 2)
                                .put("task", task)
                                .put("recognition_assets", assets)
                                .put("asset_groups", TaskStore.assetGroupsForAssets(this, assets));
                        result.success(mapOf("encrypted", SecureTaskShare.encrypt(share.toString(), password)));
                    } finally {
                        Arrays.fill(password, (char) 0);
                    }
                    return;
                }
                case "previewSharedTask": {
                    String raw = stringArgument(call, "content");
                    String passwordText = stringArgument(call, "password");
                    if (SecureTaskShare.isEncrypted(raw)) {
                        char[] password = passwordText.toCharArray();
                        try { raw = SecureTaskShare.decrypt(raw, password); }
                        finally { Arrays.fill(password, (char) 0); }
                    }
                    JSONObject share = new JSONObject(raw);
                    if (!"mila-task".equals(share.optString("format")))
                        throw new JSONException("This file is not a Mila task share");
                    JSONObject sourceTask = share.optJSONObject("task");
                    if (sourceTask == null || sourceTask.optJSONArray("steps") == null)
                        throw new JSONException("The shared task does not contain an action list");
                    JSONObject safeTask = TaskStore.sanitizeImportedTask(sourceTask);
                    safeTask.put("id", "imported-" + System.currentTimeMillis());
                    safeTask.put("name", safeTask.optString("name", "Imported automation") + " (imported)");
                    int disabled = countExternalActions(safeTask.optJSONArray("steps"), 0)
                            + countExternalActions(safeTask.optJSONArray("on_task_success_actions"), 0)
                            + countExternalActions(safeTask.optJSONArray("on_task_failure_actions"), 0);
                    result.success(mapOf(
                            "task", jsonValue(safeTask),
                            "recognitionAssets", jsonValue(share.optJSONArray("recognition_assets")),
                            "assetGroups", jsonValue(share.optJSONArray("asset_groups")),
                            "disabledExternalActions", disabled,
                            "isEncrypted", SecureTaskShare.isEncrypted(stringArgument(call, "content"))
                    ));
                    return;
                }
                case "importSharedTask": {
                    JSONObject task = objectArgument(call, "task");
                    JSONArray assets = arrayArgument(call, "recognitionAssets");
                    JSONArray groups = arrayArgument(call, "assetGroups");
                    if (task == null || task.optJSONArray("steps") == null)
                        throw new JSONException("Reviewed task is invalid");
                    JSONObject safeTask = TaskStore.sanitizeImportedTask(task);
                    safeTask.put("enabled", false);
                    safeTask.put("external_run_enabled", false);
                    int mergedAssets = TaskStore.mergeSharedRecognitionAssets(this, assets, groups);
                    TaskStore.saveTask(this, safeTask);
                    result.success(mapOf("imported", true, "recognitionAssetsAdded", mergedAssets));
                    return;
                }
                case "importBackup": {
                    JSONObject backup = objectArgument(call, "backup");
                    if (backup == null) throw new JSONException("Backup JSON is invalid");
                    TaskStore.importAll(this, backup);
                    TaskScheduler.refreshAll(this);
                    result.success(mapOf("imported", true));
                    return;
                }
                case "getActionCatalog":
                    result.success(actionCatalog());
                    return;
                case "setApplicationSetting":
                    setApplicationSetting(stringArgument(call, "key"), argumentValue(call, "value"));
                    result.success(dashboard());
                    return;
                case "setAppearanceSetting":
                    setAppearanceSetting(stringArgument(call, "key"), argumentValue(call, "value"));
                    result.success(dashboard());
                    return;
                case "saveOnlineRecognitionSettings": {
                    String endpoint = stringArgument(call, "endpoint").trim();
                    String token = stringArgument(call, "token");
                    if (!endpoint.isEmpty() && !endpoint.startsWith("https://"))
                        throw new IllegalArgumentException("Only HTTPS endpoints are accepted");
                    SecurePrefs.put(this, "online_recognition_endpoint", endpoint);
                    if (!token.isEmpty()) SecurePrefs.put(this, "online_recognition_token", token);
                    result.success(dashboard());
                    return;
                }
                case "clearOnlineRecognitionSettings":
                    SecurePrefs.remove(this, "online_recognition_endpoint");
                    SecurePrefs.remove(this, "online_recognition_token");
                    result.success(dashboard());
                    return;
                case "pickScreenColorFrame":
                    if (pendingColorFrameResult != null) {
                        result.error("BUSY", "A screen color sample is already in progress", null);
                        return;
                    }
                    pendingColorFrameResult = result;
                    if (ScreenCaptureService.isRunning()) {
                        deliverScreenColorFrame(0);
                    } else {
                        requestScreenCapture();
                    }
                    return;
                case "pickImageTemplate":
                    if (pendingImagePicker != null) {
                        result.error("BUSY", "An image picker is already open", null);
                        return;
                    }
                    pendingImagePicker = result;
                    try {
                        Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                                .setType("image/*").addCategory(Intent.CATEGORY_OPENABLE)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
                        startActivityForResult(picker, REQUEST_IMAGE_PICK);
                    } catch (Exception error) {
                        pendingImagePicker = null;
                        result.error("PICKER_UNAVAILABLE", "Could not open image picker", null);
                    }
                    return;
                case "pickKeepAliveWallpaper":
                    if (pendingWallpaperPicker != null) {
                        result.error("BUSY", "A wallpaper image picker is already open", null);
                        return;
                    }
                    pendingWallpaperPicker = result;
                    try {
                        Intent picker = new Intent(Intent.ACTION_OPEN_DOCUMENT)
                                .setType("image/*").addCategory(Intent.CATEGORY_OPENABLE)
                                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                        startActivityForResult(picker, REQUEST_WALLPAPER_PICK);
                    } catch (Exception error) {
                        pendingWallpaperPicker = null;
                        result.error("PICKER_UNAVAILABLE", "Could not open wallpaper image picker", null);
                    }
                    return;
                case "startRecording":
                    if (!isAccessibilityEnabled()) {
                        result.success(mapOf("requiresAccessibility", true));
                        return;
                    }
                    sendServiceCommand(AutomationAccessibilityService.ACTION_RECORD_START);
                    result.success(mapOf("success", true));
                    return;
                case "stopRecording":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_RECORD_STOP);
                    result.success(null);
                    return;
                case "toggleFloating":
                    if (!isAccessibilityEnabled()) {
                        result.success(mapOf("requiresAccessibility", true));
                        return;
                    }
                    sendServiceCommand(AutomationAccessibilityService.ACTION_TOGGLE_OVERLAY);
                    result.success(mapOf("success", true));
                    return;
                case "stopAutomation":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_STOP);
                    result.success(null);
                    return;
                case "pauseAutomation":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_RESUME);
                    result.success(null);
                    return;
                case "refreshFloating":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_REFRESH_OVERLAY);
                    result.success(null);
                    return;
                case "startScreenCapture":
                    pendingTaskId = null;
                    if (ScreenCaptureService.isRunning()) {
                        result.success(mapOf("running", true));
                    } else {
                        requestScreenCapture();
                        result.success(mapOf("requested", true));
                    }
                    return;
                case "stopScreenCapture":
                    stopService(new Intent(this, ScreenCaptureService.class).setAction(ScreenCaptureService.ACTION_STOP));
                    result.success(null);
                    return;
                case "openSystemSettings":
                    openSystemSettings(stringArgument(call, "screen"));
                    result.success(null);
                    return;
                case "pickAccessibilityNode":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_PICK_NODE);
                    result.success(null);
                    return;
                case "pickScreenArea": {
                    boolean accessibilityEnabled = isAccessibilityEnabled();
                    android.util.Log.i("MilaFlutterActivity", "MILA_PICK_AREA_REQUEST accessibility=" + accessibilityEnabled);
                    if (!accessibilityEnabled) {
                        result.success(mapOf("requiresAccessibility", true));
                        return;
                    }
                    Intent command = new Intent(AutomationAccessibilityService.ACTION_PICK_AREA)
                            .setPackage(getPackageName())
                            .putExtra("area_title", stringArgument(call, "title"))
                            .putExtra("area_purpose", stringArgument(call, "purpose"));
                    sendBroadcast(command);
                    android.util.Log.i("MilaFlutterActivity", "MILA_PICK_AREA_BROADCAST_SENT");
                    result.success(mapOf("requested", true));
                    return;
                }
                case "pickScreenPoint":
                    if (!isAccessibilityEnabled()) {
                        result.success(mapOf("requiresAccessibility", true));
                        return;
                    }
                    Intent command = new Intent(AutomationAccessibilityService.ACTION_PICK_POINT)
                            .setPackage(getPackageName())
                            .putExtra("point_purpose", stringArgument(call, "purpose"));
                    sendBroadcast(command);
                    result.success(mapOf("requested", true));
                    return;
                case "openTargetAppPicker":
                    if (!isAccessibilityEnabled()) {
                        result.success(mapOf("requiresAccessibility", true));
                        return;
                    }
                    sendServiceCommand(AutomationAccessibilityService.ACTION_OPEN_LAUNCH_APP_PICKER);
                    result.success(mapOf("requested", true));
                    return;
                default:
                    result.notImplemented();
            }
        } catch (Exception error) {
            result.error("MILA_NATIVE_ERROR",
                    error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage(),
                    null);
        }
    }

    private Map<String, Object> dashboard() throws JSONException {
        Map<String, Object> response = new HashMap<>();
        response.put("tasks", jsonValue(TaskStore.tasks(this)));
        response.put("history", jsonValue(TaskStore.history(this)));
        response.put("variables", jsonValue(TaskStore.variables(this)));
        response.put("folders", jsonValue(TaskStore.folders(this)));
        response.put("actionGroupTemplates", jsonValue(TaskStore.actionGroupTemplates(this)));
        response.put("recognitionAssets", jsonValue(TaskStore.recognitionAssets(this)));
        response.put("assetGroups", jsonValue(TaskStore.assetGroups(this)));
        response.put("textGroups", jsonValue(TaskStore.textGroups(this)));
        response.put("applicationSettings", jsonValue(TaskStore.applicationSettings(this)));
        response.put("appearanceSettings", jsonValue(MilaTheme.exportSettings(this)));
        JSONArray paletteOptions = new JSONArray();
        for (MilaTheme.Palette palette : MilaTheme.palettes()) {
            paletteOptions.put(new JSONObject().put("id", palette.id).put("label", palette.label).put("dark", palette.dark));
        }
        response.put("paletteOptions", jsonValue(paletteOptions));
        response.put("remoteRecognitionEndpoint", SecurePrefs.get(this, "online_recognition_endpoint", ""));
        response.put("remoteRecognitionTokenConfigured", !SecurePrefs.get(this, "online_recognition_token", "").isEmpty());
        response.put("totalExecutions", TaskStore.totalExecutions(this));
        response.put("totalRuntimeMs", TaskStore.totalRuntimeMs(this));
        response.put("pendingCount", TaskScheduler.pendingCount(this));
        response.put("accessibilityEnabled", isAccessibilityEnabled());
        response.put("notificationListenerEnabled", isNotificationListenerEnabled());
        response.put("screenCaptureRunning", ScreenCaptureService.isRunning());
        response.put("actionCatalog", actionCatalog());
        response.put("taskSortMode", TaskStore.taskSortMode(this));
        response.put("recognitionPrecision", TaskStore.recognitionPrecision(this));
        response.put("dailyPersistentResetEnabled", TaskStore.dailyPersistentResetEnabled(this));
        response.put("gestureTrailsEnabled", TaskStore.gestureTrailsEnabled(this));
        response.put("recordingSupported", true);
        response.put("floatingControlsSupported", true);
        return response;
    }

    private List<Map<String, Object>> actionCatalog() {
        List<Map<String, Object>> actions = new ArrayList<>();
        String[] types = MainActivity.flutterActionTypes();
        String[] labels = MainActivity.flutterActionLabels();
        if (types.length != labels.length) throw new IllegalStateException("Action catalog labels and types do not match");
        for (int i = 0; i < types.length; i++) {
            actions.add(mapOf("type", types[i], "label", labels[i]));
        }
        return actions;
    }

    private void setApplicationSetting(String key, Object value) {
        boolean bool = Boolean.TRUE.equals(value);
        int number = value instanceof Number ? ((Number) value).intValue() : parseInt(value, 0);
        String string = value == null ? "" : String.valueOf(value);
        switch (key) {
            case "default_action_delay_ms": TaskStore.setDefaultActionDelayMs(this, number); break;
            case "default_swipe_duration_ms": TaskStore.setDefaultSwipeDurationMs(this, number); break;
            case "default_random_offset_px": TaskStore.setDefaultRandomOffsetPx(this, number); break;
            case "point_size_dp": TaskStore.setPointSizeDp(this, number); break;
            case "gesture_trail_opacity": TaskStore.setGestureTrailOpacity(this, number); break;
            case "show_panel_text": TaskStore.setShowPanelText(this, bool); break;
            case "show_duration": TaskStore.setShowDuration(this, bool); break;
            case "show_repeat": TaskStore.setShowRepeat(this, bool); break;
            case "show_preview": TaskStore.setShowPreview(this, bool); break;
            case "show_performance": TaskStore.setShowPerformance(this, bool); break;
            case "failure_screenshot_default": TaskStore.setFailureScreenshotDefault(this, bool); break;
            case "default_task_max_runtime_seconds": TaskStore.setDefaultTaskMaxRuntimeSeconds(this, number); break;
            case "default_task_max_action_executions": TaskStore.setDefaultTaskMaxActionExecutions(this, number); break;
            case "default_repeat_click_count": TaskStore.setDefaultRepeatClickCount(this, number); break;
            case "record_actions_enabled": TaskStore.setRecordActionsEnabled(this, bool); break;
            case "raw_touch_recording_enabled": TaskStore.setRawTouchRecordingEnabled(this, bool); break;
            case "action_delay_enabled": TaskStore.setActionDelayEnabled(this, bool); break;
            case "batch_duration_edit_enabled": TaskStore.setBatchDurationEditingEnabled(this, bool); break;
            case "daily_persistent_reset_enabled": TaskStore.setDailyPersistentResetEnabled(this, bool); break;
            case "gesture_trails_enabled": TaskStore.setGestureTrailsEnabled(this, bool); break;
            case "recognition_precision": TaskStore.setRecognitionPrecision(this, string); break;
            case "pause_message": TaskStore.setPauseMessage(this, string); break;
            case "task_sort_mode": TaskStore.setTaskSortMode(this, string); break;
            case "default_random_wait_min_ms": TaskStore.setDefaultRandomWaitRange(this, number, TaskStore.defaultRandomWaitMaxMs(this)); break;
            case "default_random_wait_max_ms": TaskStore.setDefaultRandomWaitRange(this, TaskStore.defaultRandomWaitMinMs(this), number); break;
            default: throw new IllegalArgumentException("Unknown setting: " + key);
        }
    }

    private void setAppearanceSetting(String key, Object value) {
        JSONObject settings = MilaTheme.exportSettings(this);
        try {
            if (value instanceof Number) settings.put(key, ((Number) value).intValue());
            else settings.put(key, value);
            MilaTheme.importSettings(this, settings);
        } catch (JSONException error) {
            throw new IllegalArgumentException("Invalid appearance setting: " + key);
        }
    }

    private void openSystemSettings(String screen) {
        Intent intent;
        switch (screen) {
            case "accessibility": intent = new Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS); break;
            case "notifications": intent = new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS); break;
            case "battery": intent = new Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS); break;
            case "application": intent = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName())); break;
            case "wallpaper": intent = new Intent(android.app.WallpaperManager.ACTION_LIVE_WALLPAPER_CHOOSER); break;
            case "autostart":
                intent = new Intent("miui.intent.action.OP_AUTO_START");
                if (intent.resolveActivity(getPackageManager()) == null)
                    intent = new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + getPackageName()));
                break;
            default: intent = new Intent(Settings.ACTION_SETTINGS);
        }
        try { startActivity(intent); } catch (Exception ignored) { startActivity(new Intent(Settings.ACTION_SETTINGS)); }
    }

    private void requestScreenCapture() {
        try {
            MediaProjectionManager manager = (MediaProjectionManager) getSystemService(MEDIA_PROJECTION_SERVICE);
            if (manager == null) throw new IllegalStateException("Screen capture is unavailable");
            startActivityForResult(manager.createScreenCaptureIntent(), REQUEST_SCREEN_CAPTURE);
        } catch (Exception error) {
            pendingTaskId = null;
            MethodChannel.Result colorResult = pendingColorFrameResult;
            pendingColorFrameResult = null;
            if (colorResult != null) colorResult.error("SCREEN_CAPTURE_UNAVAILABLE",
                    "Android screen-capture approval could not be opened", null);
            MethodChannel.Result permissionResult = pendingScreenCapturePermission;
            pendingScreenCapturePermission = null;
            if (permissionResult != null) permissionResult.error("SCREEN_CAPTURE_UNAVAILABLE",
                    "Android screen-capture approval could not be opened", null);
        }
    }

    private void deliverScreenColorFrame(int attempt) {
        MethodChannel.Result response = pendingColorFrameResult;
        if (response == null) return;
        Bitmap frame = ScreenRecognition.frameCopy();
        if (frame != null) {
            try (ByteArrayOutputStream output = new ByteArrayOutputStream()) {
                if (!frame.compress(Bitmap.CompressFormat.PNG, 100, output))
                    throw new java.io.IOException("Could not encode the screen image");
                byte[] bytes = output.toByteArray();
                pendingColorFrameResult = null;
                response.success(bytes);
            } catch (Exception error) {
                pendingColorFrameResult = null;
                response.error("SCREEN_FRAME_ENCODE_FAILED",
                        error.getMessage() == null ? "Could not prepare the screen image" : error.getMessage(), null);
            } finally {
                if (!frame.isRecycled()) frame.recycle();
            }
            return;
        }
        if (attempt >= 32) {
            pendingColorFrameResult = null;
            response.error("SCREEN_FRAME_TIMEOUT",
                    "No screen frame arrived. Start screen recognition and try again", null);
            return;
        }
        mainHandler.postDelayed(() -> deliverScreenColorFrame(attempt + 1), 250L);
    }

    private void readTextListFile(Uri uri, MethodChannel.Result response) {
        importExecutor.execute(() -> {
            try {
                String name = queryDisplayName(uri);
                String content;
                try (InputStream input = getContentResolver().openInputStream(uri);
                     ByteArrayOutputStream output = new ByteArrayOutputStream()) {
                    if (input == null) throw new java.io.IOException("Could not open the selected file");
                    byte[] buffer = new byte[8192];
                    int total = 0;
                    int read;
                    while ((read = input.read(buffer)) != -1) {
                        total += read;
                        if (total > 5 * 1024 * 1024) {
                            throw new java.io.IOException("Text-list files are limited to 5 MiB");
                        }
                        output.write(buffer, 0, read);
                    }
                    content = output.toString(java.nio.charset.StandardCharsets.UTF_8.name());
                }
                String finalName = name;
                String finalContent = content;
                runOnUiThread(() -> response.success(mapOf(
                        "fileName", finalName,
                        "content", finalContent
                )));
            } catch (Exception error) {
                String message = error.getMessage() == null
                        ? "Could not read the selected text-list file"
                        : error.getMessage();
                runOnUiThread(() -> response.error("TEXT_LIST_READ_FAILED", message, null));
            }
        });
    }

    private String queryDisplayName(Uri uri) {
        try (android.database.Cursor cursor = getContentResolver().query(
                uri,
                new String[]{android.provider.OpenableColumns.DISPLAY_NAME},
                null, null, null
        )) {
            if (cursor != null && cursor.moveToFirst()) {
                int column = cursor.getColumnIndex(android.provider.OpenableColumns.DISPLAY_NAME);
                if (column >= 0) {
                    String name = cursor.getString(column);
                    if (name != null && !name.trim().isEmpty()) return name;
                }
            }
        } catch (Exception ignored) { }
        String segment = uri.getLastPathSegment();
        return segment == null ? "text-list.txt" : segment;
    }

    private void writeTextListFile(Uri uri, String content, MethodChannel.Result response) {
        importExecutor.execute(() -> {
            try (java.io.OutputStream output = getContentResolver().openOutputStream(uri, "wt")) {
                if (output == null) throw new java.io.IOException("Could not open the destination file");
                output.write(content.getBytes(java.nio.charset.StandardCharsets.UTF_8));
                output.flush();
                runOnUiThread(() -> response.success(null));
            } catch (Exception error) {
                String message = error.getMessage() == null
                        ? "Could not save the text-list file"
                        : error.getMessage();
                runOnUiThread(() -> response.error("TEXT_LIST_WRITE_FAILED", message, null));
            }
        });
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == REQUEST_TEXT_LIST_PICK) {
            MethodChannel.Result response = pendingTextListPicker;
            pendingTextListPicker = null;
            if (response == null) return;
            if (resultCode != RESULT_OK || data == null || data.getData() == null) {
                response.error("CANCELLED", "No text-list file was selected", null);
                return;
            }
            readTextListFile(data.getData(), response);
            return;
        }
        if (requestCode == REQUEST_TEXT_LIST_EXPORT) {
            MethodChannel.Result response = pendingTextListExporter;
            String content = pendingTextListExportContent;
            pendingTextListExporter = null;
            pendingTextListExportContent = null;
            if (response == null) return;
            if (resultCode != RESULT_OK || data == null || data.getData() == null) {
                response.error("CANCELLED", "Text-list export was cancelled", null);
                return;
            }
            writeTextListFile(data.getData(), content == null ? "" : content, response);
            return;
        }
        if (requestCode == REQUEST_CMMBK_IMPORT) {
            MethodChannel.Result response = pendingCmmbkPicker;
            pendingCmmbkPicker = null;
            if (response == null) return;
            if (resultCode != RESULT_OK || data == null || data.getData() == null) {
                response.error("CANCELLED", "No reference archive was selected", null);
                return;
            }
            importCmmbkUri(data.getData(), response);
            return;
        }
        if (requestCode == REQUEST_IMAGE_PICK) {
            MethodChannel.Result response = pendingImagePicker;
            pendingImagePicker = null;
            if (response == null) return;
            if (resultCode != RESULT_OK || data == null || data.getData() == null) {
                response.error("CANCELLED", "No image selected", null);
                return;
            }
            Uri imageUri = data.getData();
            try (InputStream input = getContentResolver().openInputStream(imageUri)) {
                if (input == null) throw new java.io.IOException("Could not open the selected image");
                java.io.File directory = new java.io.File(getFilesDir(), "image_templates");
                if (!directory.isDirectory() && !directory.mkdirs())
                    throw new java.io.IOException("Could not create private image storage");
                java.io.File outputFile = new java.io.File(directory, "import_" + System.currentTimeMillis() + ".img");
                try (java.io.FileOutputStream output = new java.io.FileOutputStream(outputFile, false)) {
                    byte[] buffer = new byte[16384];
                    int count;
                    long total = 0L;
                    while ((count = input.read(buffer)) != -1) {
                        total += count;
                        if (total > 12L * 1024L * 1024L)
                            throw new java.io.IOException("Image is larger than 12 MiB");
                        output.write(buffer, 0, count);
                    }
                    output.flush();
                }
                response.success(Uri.fromFile(outputFile).toString());
            } catch (Exception error) {
                response.error("IMAGE_IMPORT_FAILED",
                        error.getMessage() == null ? "Could not save the selected image" : error.getMessage(), null);
            }
            return;
        }
        if (requestCode == REQUEST_WALLPAPER_PICK) {
            MethodChannel.Result response = pendingWallpaperPicker;
            pendingWallpaperPicker = null;
            if (response == null) return;
            if (resultCode != RESULT_OK || data == null || data.getData() == null) {
                response.error("CANCELLED", "No wallpaper image selected", null);
                return;
            }
            try (InputStream input = getContentResolver().openInputStream(data.getData())) {
                if (input == null) throw new java.io.IOException("Could not open selected image");
                java.io.File directory = new java.io.File(getFilesDir(), "keepalive_wallpaper");
                if (!directory.isDirectory() && !directory.mkdirs())
                    throw new java.io.IOException("Could not create private wallpaper storage");
                java.io.File imageFile = new java.io.File(directory, "selected-wallpaper.img");
                try (java.io.FileOutputStream output = new java.io.FileOutputStream(imageFile, false)) {
                    byte[] buffer = new byte[16384];
                    int count;
                    long total = 0L;
                    while ((count = input.read(buffer)) != -1) {
                        total += count;
                        if (total > 20L * 1024L * 1024L) throw new java.io.IOException("Wallpaper image exceeds 20 MiB");
                        output.write(buffer, 0, count);
                    }
                    output.flush();
                }
                getSharedPreferences(MilaKeepAliveWallpaperService.PREFS, MODE_PRIVATE)
                        .edit().putString(MilaKeepAliveWallpaperService.IMAGE_PATH, imageFile.getAbsolutePath()).apply();
                Intent preview = new Intent(android.app.WallpaperManager.ACTION_CHANGE_LIVE_WALLPAPER)
                        .putExtra(android.app.WallpaperManager.EXTRA_LIVE_WALLPAPER_COMPONENT,
                                new android.content.ComponentName(this, MilaKeepAliveWallpaperService.class));
                startActivity(preview);
                response.success(mapOf("saved", true));
            } catch (Exception error) {
                response.error("WALLPAPER_FAILED",
                        error.getMessage() == null ? "Could not prepare wallpaper image" : error.getMessage(), null);
            }
            return;
        }
        if (requestCode != REQUEST_SCREEN_CAPTURE) return;
        if (resultCode != RESULT_OK || data == null) {
            pendingTaskId = null;
            MethodChannel.Result permissionResult = pendingScreenCapturePermission;
            pendingScreenCapturePermission = null;
            if (permissionResult != null) permissionResult.error("SCREEN_CAPTURE_DENIED",
                    "Screen-capture permission was not granted", null);
            MethodChannel.Result colorResult = pendingColorFrameResult;
            pendingColorFrameResult = null;
            if (colorResult != null) colorResult.error("SCREEN_CAPTURE_DENIED",
                    "Screen-capture permission was not granted", null);
            return;
        }
        Intent capture = new Intent(this, ScreenCaptureService.class)
                .setAction(ScreenCaptureService.ACTION_START)
                .putExtra(ScreenCaptureService.EXTRA_RESULT_CODE, resultCode)
                .putExtra(ScreenCaptureService.EXTRA_RESULT_DATA, data);
        try {
            if (Build.VERSION.SDK_INT >= 26) startForegroundService(capture);
            else startService(capture);
            MethodChannel.Result permissionResult = pendingScreenCapturePermission;
            pendingScreenCapturePermission = null;
            if (permissionResult != null) permissionResult.success(mapOf("granted", true, "running", true));
        } catch (Exception error) {
            MethodChannel.Result permissionResult = pendingScreenCapturePermission;
            pendingScreenCapturePermission = null;
            if (permissionResult != null) permissionResult.error("SCREEN_CAPTURE_START_FAILED",
                    "Android could not start screen recognition", null);
            return;
        }
        if (pendingColorFrameResult != null) deliverScreenColorFrame(0);
        if (!TextUtils.isEmpty(pendingTaskId)) {
            String id = pendingTaskId;
            pendingTaskId = null;
            new android.os.Handler(getMainLooper()).postDelayed(() -> {
                JSONObject task = TaskStore.task(this, id);
                if (task != null) {
                    TaskStore.setLastManuallyRunTask(this, id);
                    TaskScheduler.runOrQueue(this, task, true);
                }
            }, 1200L);
        }
    }

    private int countExternalActions(JSONArray steps, int depth) {
        if (steps == null || depth > 8) return 0;
        int total = 0;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null) continue;
            String type = step.optString("type", "");
            if ("request_get".equals(type) || "online_recognition".equals(type)
                    || "send_broadcast".equals(type)) total++;
            total += countExternalActions(step.optJSONArray("microtask_steps"), depth + 1);
            total += countExternalActions(step.optJSONArray("retry_actions"), depth + 1);
            total += countExternalActions(step.optJSONArray("on_success_actions"), depth + 1);
            total += countExternalActions(step.optJSONArray("on_failure_actions"), depth + 1);
            total += countExternalActions(step.optJSONArray("else_actions"), depth + 1);
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null && depth < 8) {
                for (int j = 0; j < branches.length(); j++) {
                    JSONObject branch = branches.optJSONObject(j);
                    if (branch != null) total += countExternalActions(branch.optJSONArray("actions"), depth + 1);
                }
            }
        }
        return total;
    }

    private boolean requiresScreenCapture(JSONObject task, java.util.Set<String> visited, int depth) {
        if (task == null || depth > 12) return false;
        String id = task.optString("id", "");
        if (!id.isEmpty() && !visited.add(id)) return false;
        JSONArray steps = task.optJSONArray("steps");
        return requiresScreenCaptureSteps(steps, visited, depth)
                || requiresScreenCaptureSteps(task.optJSONArray("on_task_success_actions"), visited, depth + 1)
                || requiresScreenCaptureSteps(task.optJSONArray("on_task_failure_actions"), visited, depth + 1);
    }

    private boolean requiresScreenCaptureSteps(JSONArray steps, java.util.Set<String> visited, int depth) {
        if (steps == null || depth > 12) return false;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null || !step.optBoolean("enabled", true) || step.optBoolean("preview_only", false)) continue;
            String type = step.optString("type", "");
            if (type.contains("image") || type.contains("color") || type.contains("ocr")
                    || "scan_text".equals(type)) return true;
            if ("run_subtask".equals(type)
                    && requiresScreenCapture(TaskStore.task(this, step.optString("task_id", "")), visited, depth + 1)) return true;

            for (String key : new String[]{
                    "microtask_steps", "retry_actions", "on_success_actions",
                    "on_failure_actions", "else_actions"
            }) {
                JSONArray nested = step.optJSONArray(key);
                if (nested != null && requiresScreenCaptureSteps(nested, visited, depth + 1)) return true;
            }

            JSONArray branches = step.optJSONArray("branches");
            if (branches != null) {
                for (int branchIndex = 0; branchIndex < branches.length(); branchIndex++) {
                    JSONObject branch = branches.optJSONObject(branchIndex);
                    if (branch != null && requiresScreenCaptureSteps(
                            branch.optJSONArray("actions"), visited, depth + 1)) return true;
                }
            }
        }
        return false;
    }

    private boolean isAccessibilityEnabled() {
        try {
            String enabled = Settings.Secure.getString(getContentResolver(), Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
            return enabled != null && enabled.toLowerCase(java.util.Locale.ROOT)
                    .contains(getPackageName().toLowerCase(java.util.Locale.ROOT));
        } catch (Exception ignored) { return false; }
    }

    private boolean isNotificationListenerEnabled() {
        try {
            String enabled = Settings.Secure.getString(getContentResolver(), "enabled_notification_listeners");
            return enabled != null && enabled.contains(getPackageName());
        } catch (Exception ignored) { return false; }
    }

    private void sendServiceCommand(String action) {
        sendBroadcast(new Intent(action).setPackage(getPackageName()));
    }

    private static Object argumentValue(MethodCall call, String key) {
        if (!(call.arguments instanceof Map)) return null;
        return ((Map<?, ?>) call.arguments).get(key);
    }

    @SuppressWarnings("unchecked")
    private static JSONObject objectArgument(MethodCall call, String key) throws JSONException {
        Object value = argumentValue(call, key);
        if (value instanceof Map) return new JSONObject((Map<String, Object>) value);
        if (value instanceof String) return new JSONObject((String) value);
        return null;
    }

    private static JSONArray arrayArgument(MethodCall call, String key) {
        Object value = argumentValue(call, key);
        if (value instanceof List) return new JSONArray((List<?>) value);
        return new JSONArray();
    }

    private static String stringArgument(MethodCall call, String key) {
        Object value = argumentValue(call, key);
        return value == null ? "" : String.valueOf(value);
    }

    private static boolean booleanArgument(MethodCall call, String key, boolean fallback) {
        Object value = argumentValue(call, key);
        return value instanceof Boolean ? (Boolean) value : fallback;
    }

    private static int parseInt(Object value, int fallback) {
        try { return Integer.parseInt(String.valueOf(value)); } catch (Exception ignored) { return fallback; }
    }

    private static long parseLong(Object value, long fallback) {
        try { return Long.parseLong(String.valueOf(value)); } catch (Exception ignored) { return fallback; }
    }

    private static Map<String, Object> mapOf(Object... values) {
        Map<String, Object> map = new HashMap<>();
        for (int i = 0; i + 1 < values.length; i += 2) map.put(String.valueOf(values[i]), values[i + 1]);
        return map;
    }

    private static Object jsonValue(Object value) throws JSONException {
        if (value == null || value == JSONObject.NULL) return null;
        if (value instanceof JSONObject) {
            JSONObject object = (JSONObject) value;
            Map<String, Object> converted = new HashMap<>();
            Iterator<String> keys = object.keys();
            while (keys.hasNext()) {
                String key = keys.next();
                converted.put(key, jsonValue(object.get(key)));
            }
            return converted;
        }
        if (value instanceof JSONArray) {
            JSONArray array = (JSONArray) value;
            List<Object> converted = new ArrayList<>(array.length());
            for (int i = 0; i < array.length(); i++) converted.add(jsonValue(array.get(i)));
            return converted;
        }
        return value;
    }
}
