package com.mila.agent;

import android.content.Intent;
import android.provider.Settings;
import android.text.TextUtils;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.Iterator;
import java.util.List;
import java.util.Map;

/** Native boundary between the Flutter shell and Mila's existing Android engine. */
public final class MilaFlutterActivity extends FlutterActivity {
    private static final String CHANNEL = "mila.agent/native";

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(
                flutterEngine.getDartExecutor().getBinaryMessenger(),
                CHANNEL
        ).setMethodCallHandler(this::handleMethodCall);
    }

    private void handleMethodCall(MethodCall call, MethodChannel.Result result) {
        try {
            switch (call.method) {
                case "getDashboard":
                    result.success(dashboard());
                    return;
                case "runTask": {
                    String id = argument(call, "taskId");
                    JSONObject task = TaskStore.task(this, id);
                    if (task == null) {
                        result.success(response("message", "Automation not found"));
                        return;
                    }
                    if (!task.optBoolean("enabled", true)) {
                        result.success(response("message", "This automation is disabled"));
                        return;
                    }
                    boolean started = TaskScheduler.runOrQueue(this, task, true);
                    Map<String, Object> payload = new HashMap<>();
                    payload.put("started", started);
                    payload.put("queued", !started);
                    payload.put("message", started
                            ? "Automation started"
                            : (isAccessibilityEnabled()
                                ? "Run queued until the device is unlocked"
                                : "Run queued · enable Mila accessibility access"));
                    result.success(payload);
                    return;
                }
                case "setTaskEnabled": {
                    String id = argument(call, "taskId");
                    JSONObject task = TaskStore.task(this, id);
                    if (task == null) {
                        result.error("NOT_FOUND", "Automation not found", null);
                        return;
                    }
                    boolean enabled = Boolean.TRUE.equals(argumentValue(call, "enabled"));
                    task.put("enabled", enabled);
                    TaskStore.saveTask(this, task);
                    TaskScheduler.refresh(this, task);
                    result.success(null);
                    return;
                }
                case "deleteTask": {
                    String id = argument(call, "taskId");
                    TaskScheduler.cancelTask(this, id);
                    TaskStore.deleteTask(this, id);
                    result.success(null);
                    return;
                }
                case "openNativeRoute": {
                    String route = argument(call, "route");
                    String taskId = argument(call, "taskId");
                    Intent intent = new Intent(this, MainActivity.class);
                    intent.setAction(MainActivity.ACTION_FLUTTER_ROUTE);
                    intent.putExtra("flutter_route", route);
                    if (!TextUtils.isEmpty(taskId)) intent.putExtra("task_id", taskId);
                    intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
                    startActivity(intent);
                    result.success(null);
                    return;
                }
                case "startRecording":
                    if (!isAccessibilityEnabled()) {
                        result.success(accessibilityRequired());
                        return;
                    }
                    sendServiceCommand(AutomationAccessibilityService.ACTION_RECORD_START);
                    result.success(successResponse("Recording started"));
                    return;
                case "toggleFloating":
                    if (!isAccessibilityEnabled()) {
                        result.success(accessibilityRequired());
                        return;
                    }
                    sendServiceCommand(AutomationAccessibilityService.ACTION_TOGGLE_OVERLAY);
                    result.success(successResponse("Floating controls requested"));
                    return;
                case "stopCurrentAutomation":
                    sendServiceCommand(AutomationAccessibilityService.ACTION_STOP);
                    result.success(null);
                    return;
                default:
                    result.notImplemented();
            }
        } catch (Exception error) {
            result.error(
                    "MILA_NATIVE_ERROR",
                    error.getMessage() == null ? error.getClass().getSimpleName() : error.getMessage(),
                    null
            );
        }
    }

    private Map<String, Object> dashboard() throws JSONException {
        Map<String, Object> response = new HashMap<>();
        response.put("tasks", jsonValue(TaskStore.tasks(this)));
        response.put("history", jsonValue(TaskStore.history(this)));
        response.put("totalExecutions", TaskStore.totalExecutions(this));
        response.put("totalRuntimeMs", TaskStore.totalRuntimeMs(this));
        response.put("pendingCount", TaskScheduler.pendingCount(this));
        response.put("accessibilityEnabled", isAccessibilityEnabled());
        response.put("recordingSupported", true);
        response.put("floatingControlsSupported", true);
        return response;
    }

    private boolean isAccessibilityEnabled() {
        try {
            String enabled = Settings.Secure.getString(
                    getContentResolver(),
                    Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
            );
            return enabled != null && enabled.toLowerCase(java.util.Locale.ROOT)
                    .contains(getPackageName().toLowerCase(java.util.Locale.ROOT));
        } catch (Exception ignored) {
            return false;
        }
    }

    private void sendServiceCommand(String action) {
        Intent command = new Intent(action).setPackage(getPackageName());
        sendBroadcast(command);
    }

    private Map<String, Object> accessibilityRequired() {
        Map<String, Object> response = new HashMap<>();
        response.put("requiresAccessibility", true);
        response.put("message", "Enable Mila accessibility access first");
        return response;
    }

    private Map<String, Object> successResponse(String message) {
        Map<String, Object> response = new HashMap<>();
        response.put("success", true);
        response.put("message", message);
        return response;
    }

    private Map<String, Object> response(String key, Object value) {
        Map<String, Object> response = new HashMap<>();
        response.put(key, value);
        return response;
    }

    private static String argument(MethodCall call, String key) {
        Object value = argumentValue(call, key);
        return value == null ? "" : String.valueOf(value);
    }

    @SuppressWarnings("unchecked")
    private static Object argumentValue(MethodCall call, String key) {
        if (!(call.arguments instanceof Map)) return null;
        return ((Map<String, Object>) call.arguments).get(key);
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
            for (int i = 0; i < array.length(); i++) {
                converted.add(jsonValue(array.get(i)));
            }
            return converted;
        }
        return value;
    }
}
