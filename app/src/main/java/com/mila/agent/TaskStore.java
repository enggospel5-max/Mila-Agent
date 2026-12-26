package com.mila.agent;

import android.content.Context;
import android.content.SharedPreferences;
import android.os.SystemClock;
import android.util.Base64;
import java.io.File;
import java.io.FileOutputStream;
import java.io.FileInputStream;
import java.io.ByteArrayOutputStream;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.Arrays;
import java.util.Comparator;
import java.util.Date;
import java.util.Locale;
import java.util.Map;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Local-first data store for automations, variables, folders and run history. */
final class TaskStore {
    private static final String PREFS = "mila_local_data";
    private static final String TASKS = "tasks_v2";
    private static final String HISTORY = "history_v2";
    private static final String VARIABLES = "variables_v1";
    private static final String FOLDERS = "folders_v1";
    private static final String ACTION_GROUP_TEMPLATES = "action_group_templates_v1";
    private static final String RECOGNITION_ASSETS = "recognition_assets_v1";
    private static final String ASSET_GROUPS = "recognition_asset_groups_v1";
    private static final String TEXT_GROUPS = "text_groups_v1";
    private static final String AUTO_BACKUP = "auto_backup_enabled";
    private static final String TASK_SORT = "task_sort_mode";
    private static final String RECOGNITION_PRECISION = "recognition_precision";
    private static final String DAILY_PERSISTENT_RESET = "daily_persistent_reset_enabled";
    private static final String DAILY_PERSISTENT_RESET_DATE = "daily_persistent_reset_date";
    private static final String GESTURE_TRAILS_ENABLED = "gesture_trails_enabled";
    private static final String STATS_EXECUTIONS = "stats_total_executions";
    private static final String STATS_RUNTIME_MS = "stats_total_runtime_ms";
    private static final String LAST_MANUAL_TASK_ID = "last_manually_run_task_id";
    private static final String COUNTER_STATE = "counter_state_v1";
    private static final String CONFIG_ACTION_DELAY = "config_action_default_delay_ms";
    private static final String CONFIG_SWIPE_DURATION = "config_swipe_default_duration_ms";
    private static final String CONFIG_RANDOM_OFFSET = "config_random_offset_px";
    private static final String CONFIG_POINT_SIZE = "config_point_size_dp";
    private static final String CONFIG_TRAIL_OPACITY = "config_gesture_trail_opacity";
    private static final String CONFIG_PANEL_TEXT = "config_show_panel_text";
    private static final String CONFIG_SHOW_DURATION = "config_show_duration";
    private static final String CONFIG_SHOW_REPEAT = "config_show_repeat";
    private static final String CONFIG_SHOW_PREVIEW = "config_show_preview";
    private static final String CONFIG_SHOW_PERFORMANCE = "config_show_performance";
    private static final String CONFIG_FAILURE_SCREENSHOT = "config_failure_screenshot_default";
    private static final String CONFIG_TASK_MAX_RUNTIME_SEC = "config_task_max_runtime_seconds";
    private static final String CONFIG_TASK_MAX_ACTIONS = "config_task_max_action_executions";
    private static final String CONFIG_REPEAT_CLICK_COUNT = "config_repeat_click_count";
    private static final String CONFIG_RECORD_ACTIONS_ENABLED = "config_record_actions_enabled";
    private static final String CONFIG_RAW_TOUCH_RECORDING_ENABLED = "config_raw_touch_recording_enabled";
    private static final String CONFIG_PAUSE_MESSAGE = "config_pause_message";
    private static final String CONFIG_ACTION_DELAY_ENABLED = "config_action_delay_enabled";
    private static final String CONFIG_BATCH_DURATION_EDIT_ENABLED = "config_batch_duration_edit_enabled";
    private static final String CONFIG_RANDOM_WAIT_MIN_MS = "config_random_wait_min_ms";
    private static final String CONFIG_RANDOM_WAIT_MAX_MS = "config_random_wait_max_ms";
    private TaskStore() {}

    static JSONArray tasks(Context c) { return array(c, TASKS); }
    static JSONArray history(Context c) { return array(c, HISTORY); }
    static JSONArray variables(Context c) { return array(c, VARIABLES); }
    static JSONArray folders(Context c) { return array(c, FOLDERS); }
    static JSONArray actionGroupTemplates(Context c) { return array(c, ACTION_GROUP_TEMPLATES); }
    static JSONArray recognitionAssets(Context c) { return array(c, RECOGNITION_ASSETS); }
    static JSONArray assetGroups(Context c) {
        JSONArray stored = array(c, ASSET_GROUPS);
        java.util.ArrayList<String> candidates = new java.util.ArrayList<>();
        for (int i = 0; i < stored.length(); i++) candidates.add(stored.optString(i, ""));
        JSONArray normalized = new JSONArray();
        for (String group : AssetGroupPolicy.normalize(candidates)) normalized.put(group);
        if (!stored.toString().equals(normalized.toString()))
            prefs(c).edit().putString(ASSET_GROUPS, normalized.toString()).apply();
        return normalized;
    }
    static JSONArray textGroups(Context c) { return array(c, TEXT_GROUPS); }

    // App-wide automation defaults and interface preferences. Values are bounded here,
    // so action editors and imported task records cannot persist invalid global settings.
    static int defaultActionDelayMs(Context c) { return clampConfig(prefs(c).getInt(CONFIG_ACTION_DELAY, 250), 0, 60000); }
    static void setDefaultActionDelayMs(Context c, int value) { prefs(c).edit().putInt(CONFIG_ACTION_DELAY, clampConfig(value, 0, 60000)).apply(); performAutoBackup(c); }
    static int defaultSwipeDurationMs(Context c) { return clampConfig(prefs(c).getInt(CONFIG_SWIPE_DURATION, 400), 40, 60000); }
    static void setDefaultSwipeDurationMs(Context c, int value) { prefs(c).edit().putInt(CONFIG_SWIPE_DURATION, clampConfig(value, 40, 60000)).apply(); performAutoBackup(c); }
    static int defaultRandomOffsetPx(Context c) { return clampConfig(prefs(c).getInt(CONFIG_RANDOM_OFFSET, 0), 0, 300); }
    static void setDefaultRandomOffsetPx(Context c, int value) { prefs(c).edit().putInt(CONFIG_RANDOM_OFFSET, clampConfig(value, 0, 300)).apply(); performAutoBackup(c); }
    static int pointSizeDp(Context c) { return clampConfig(prefs(c).getInt(CONFIG_POINT_SIZE, 4), 1, 20); }
    static void setPointSizeDp(Context c, int value) { prefs(c).edit().putInt(CONFIG_POINT_SIZE, clampConfig(value, 1, 20)).apply(); }
    static int gestureTrailOpacity(Context c) { return clampConfig(prefs(c).getInt(CONFIG_TRAIL_OPACITY, 90), 10, 100); }
    static void setGestureTrailOpacity(Context c, int value) { prefs(c).edit().putInt(CONFIG_TRAIL_OPACITY, clampConfig(value, 10, 100)).apply(); }
    static boolean showPanelText(Context c) { return prefs(c).getBoolean(CONFIG_PANEL_TEXT, false); }
    static void setShowPanelText(Context c, boolean v) { prefs(c).edit().putBoolean(CONFIG_PANEL_TEXT, v).apply(); performAutoBackup(c); }
    static boolean showDuration(Context c) { return prefs(c).getBoolean(CONFIG_SHOW_DURATION, true); }
    static void setShowDuration(Context c, boolean v) { prefs(c).edit().putBoolean(CONFIG_SHOW_DURATION, v).apply(); performAutoBackup(c); }
    static boolean showRepeat(Context c) { return prefs(c).getBoolean(CONFIG_SHOW_REPEAT, true); }
    static void setShowRepeat(Context c, boolean v) { prefs(c).edit().putBoolean(CONFIG_SHOW_REPEAT, v).apply(); performAutoBackup(c); }
    static boolean showPreview(Context c) { return prefs(c).getBoolean(CONFIG_SHOW_PREVIEW, true); }
    static void setShowPreview(Context c, boolean v) { prefs(c).edit().putBoolean(CONFIG_SHOW_PREVIEW, v).apply(); performAutoBackup(c); }
    static boolean showPerformance(Context c) { return prefs(c).getBoolean(CONFIG_SHOW_PERFORMANCE, true); }
    static void setShowPerformance(Context c, boolean v) { prefs(c).edit().putBoolean(CONFIG_SHOW_PERFORMANCE, v).apply(); performAutoBackup(c); }
    static boolean failureScreenshotDefault(Context c) { return prefs(c).getBoolean(CONFIG_FAILURE_SCREENSHOT, false); }
    static void setFailureScreenshotDefault(Context c, boolean v) { prefs(c).edit().putBoolean(CONFIG_FAILURE_SCREENSHOT, v).apply(); performAutoBackup(c); }
    static int defaultTaskMaxRuntimeSeconds(Context c) { return clampConfig(prefs(c).getInt(CONFIG_TASK_MAX_RUNTIME_SEC, 0), 0, 86400); }
    static void setDefaultTaskMaxRuntimeSeconds(Context c, int value) { prefs(c).edit().putInt(CONFIG_TASK_MAX_RUNTIME_SEC, clampConfig(value, 0, 86400)).apply(); performAutoBackup(c); }
    static int defaultTaskMaxActionExecutions(Context c) { return clampConfig(prefs(c).getInt(CONFIG_TASK_MAX_ACTIONS, 0), 0, 50000); }
    static void setDefaultTaskMaxActionExecutions(Context c, int value) { prefs(c).edit().putInt(CONFIG_TASK_MAX_ACTIONS, clampConfig(value, 0, 50000)).apply(); performAutoBackup(c); }
    static int defaultRepeatClickCount(Context c) { return clampConfig(prefs(c).getInt(CONFIG_REPEAT_CLICK_COUNT, 3), 1, 999); }
    static void setDefaultRepeatClickCount(Context c, int value) { prefs(c).edit().putInt(CONFIG_REPEAT_CLICK_COUNT, clampConfig(value, 1, 999)).apply(); performAutoBackup(c); }
    static boolean recordActionsEnabled(Context c) { return prefs(c).getBoolean(CONFIG_RECORD_ACTIONS_ENABLED, true); }
    static void setRecordActionsEnabled(Context c, boolean enabled) { prefs(c).edit().putBoolean(CONFIG_RECORD_ACTIONS_ENABLED, enabled).apply(); performAutoBackup(c); }
    static boolean rawTouchRecordingEnabled(Context c) { return prefs(c).getBoolean(CONFIG_RAW_TOUCH_RECORDING_ENABLED, true); }
    static void setRawTouchRecordingEnabled(Context c, boolean enabled) { prefs(c).edit().putBoolean(CONFIG_RAW_TOUCH_RECORDING_ENABLED, enabled).apply(); performAutoBackup(c); }
    static boolean actionDelayEnabled(Context c) { return prefs(c).getBoolean(CONFIG_ACTION_DELAY_ENABLED, true); }
    static void setActionDelayEnabled(Context c, boolean enabled) { prefs(c).edit().putBoolean(CONFIG_ACTION_DELAY_ENABLED, enabled).apply(); performAutoBackup(c); }
    static boolean batchDurationEditingEnabled(Context c) { return prefs(c).getBoolean(CONFIG_BATCH_DURATION_EDIT_ENABLED, true); }
    static void setBatchDurationEditingEnabled(Context c, boolean enabled) { prefs(c).edit().putBoolean(CONFIG_BATCH_DURATION_EDIT_ENABLED, enabled).apply(); performAutoBackup(c); }
    static int defaultRandomWaitMinMs(Context c) { return clampConfig(prefs(c).getInt(CONFIG_RANDOM_WAIT_MIN_MS, 300), 0, 600000); }
    static int defaultRandomWaitMaxMs(Context c) { return Math.max(defaultRandomWaitMinMs(c), clampConfig(prefs(c).getInt(CONFIG_RANDOM_WAIT_MAX_MS, 1200), 0, 600000)); }
    static void setDefaultRandomWaitRange(Context c, int minMs, int maxMs) {
        int safeMin = clampConfig(minMs, 0, 600000);
        int safeMax = Math.max(safeMin, clampConfig(maxMs, 0, 600000));
        prefs(c).edit().putInt(CONFIG_RANDOM_WAIT_MIN_MS, safeMin).putInt(CONFIG_RANDOM_WAIT_MAX_MS, safeMax).apply();
        performAutoBackup(c);
    }
    static String pauseMessage(Context c) { return prefs(c).getString(CONFIG_PAUSE_MESSAGE, "Automation paused · tap Resume in Mila controls"); }
    static void setPauseMessage(Context c, String message) {
        String safe = message == null ? "" : message.trim();
        if (safe.length() > 240) safe = safe.substring(0, 240);
        prefs(c).edit().putString(CONFIG_PAUSE_MESSAGE, safe).apply(); performAutoBackup(c);
    }
    private static int clampConfig(int v, int min, int max) { return Math.max(min, Math.min(max, v)); }

    /** Reset only variables explicitly configured for reset at the start of each run. */
    static int resetRunResetVariables(Context c) {
        JSONArray all = variables(c), next = new JSONArray(); int changed = 0;
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i); if (item == null) continue;
            if (item.optBoolean("reset_on_run", false)) {
                try { item.put("value", item.optString("default_value", "")); item.put("updated_at", System.currentTimeMillis()); changed++; }
                catch (JSONException ignored) { }
            }
            next.put(item);
        }
        if (changed > 0) prefs(c).edit().putString(VARIABLES, next.toString()).apply();
        return changed;
    }

    static void resetAllCounters(Context c) { prefs(c).edit().putString(COUNTER_STATE, "{}").apply(); }

    /** Lifetime statistics are stored separately from the bounded, user-clearable run history. */
    static long totalExecutions(Context c) { return Math.max(0L, prefs(c).getLong(STATS_EXECUTIONS, 0L)); }
    static long totalRuntimeMs(Context c) { return Math.max(0L, prefs(c).getLong(STATS_RUNTIME_MS, 0L)); }
    static void recordExecutionStarted(Context c) {
        long current = totalExecutions(c);
        prefs(c).edit().putLong(STATS_EXECUTIONS, current == Long.MAX_VALUE ? current : current + 1L).apply();
    }
    static void setLastManuallyRunTask(Context c, String id) {
        if (id == null || id.trim().isEmpty() || task(c, id) == null) return;
        prefs(c).edit().putString(LAST_MANUAL_TASK_ID, id).apply();
    }
    static JSONObject lastManuallyRunTask(Context c) {
        String id = prefs(c).getString(LAST_MANUAL_TASK_ID, "");
        JSONObject saved = task(c, id);
        if (saved != null) return saved;
        prefs(c).edit().remove(LAST_MANUAL_TASK_ID).apply();
        return null;
    }

    /** Persistent state engine shared by the Execution, Task and Time counter action tools. */
    static synchronized long performCounterAction(Context c, String type, String taskId, String counterName,
                                                  String scope, String operation, long amount) {
        if (!("execution_counter".equals(type) || "task_counter".equals(type) || "time_counter".equals(type))) return 0L;
        String safeName = counterName == null || counterName.trim().isEmpty() ? "main" : counterName.trim();
        if (safeName.length() > 80) safeName = safeName.substring(0, 80);
        boolean global = "global".equalsIgnoreCase(scope);
        String owner = global ? "global" : (taskId == null || taskId.trim().isEmpty() ? "unassigned" : taskId.trim());
        String stateKey = type + "|" + (global ? "global" : "task") + "|" + owner + "|" + safeName;
        JSONObject all;
        try { all = new JSONObject(prefs(c).getString(COUNTER_STATE, "{}")); }
        catch (Exception damaged) { all = new JSONObject(); }
        JSONObject state = all.optJSONObject(stateKey);
        boolean created = state == null;
        if (created) state = new JSONObject();
        long nowElapsed = SystemClock.elapsedRealtime();
        long value = Math.max(0L, state.optLong("value", 0L));
        long elapsed = Math.max(0L, state.optLong("elapsed_ms", 0L));
        boolean active = created ? !"time_counter".equals(type) : state.optBoolean("active", false);
        long started = Math.max(0L, state.optLong("started_elapsed_ms", 0L));
        if ("time_counter".equals(type) && active) {
            if (started <= 0L || nowElapsed < started) { active = false; started = 0L; }
            else { elapsed = safeAdd(elapsed, nowElapsed - started); started = nowElapsed; }
        }
        String op = operation == null ? "read" : operation.trim().toLowerCase(Locale.ROOT);
        long delta = Math.max(-864000000L, Math.min(864000000L, amount));
        long resultValue;
        if ("time_counter".equals(type)) {
            switch (op) {
                case "start": case "resume":
                    if (!active) { active = true; started = nowElapsed; }
                    break;
                case "pause": case "stop":
                    active = false; started = 0L; break;
                case "reset":
                    elapsed = 0L; active = false; started = 0L; break;
                case "set":
                    elapsed = Math.max(0L, delta); if (active) started = nowElapsed; break;
                case "increment": case "add":
                    elapsed = safeAdd(elapsed, Math.max(0L, delta)); if (active) started = nowElapsed; break;
                case "decrement": case "subtract":
                    elapsed = Math.max(0L, elapsed - Math.max(0L, delta)); if (active) started = nowElapsed; break;
                case "count": case "read": default:
                    break;
            }
            resultValue = elapsed;
        } else {
            switch (op) {
                case "start": case "resume": active = true; break;
                case "pause": case "stop": active = false; break;
                case "reset": value = 0L; break;
                case "set": value = Math.max(0L, delta); break;
                case "increment": case "add": value = Math.max(0L, safeSignedAdd(value, delta)); break;
                case "decrement": case "subtract": value = Math.max(0L, safeSignedAdd(value, -delta)); break;
                case "count": if (active) value = safeSignedAdd(value, 1L); break;
                case "read": default: break;
            }
            resultValue = value;
        }
        try {
            state.put("value", value).put("elapsed_ms", elapsed).put("active", active)
                    .put("started_elapsed_ms", active && "time_counter".equals(type) ? started : 0L)
                    .put("updated_at", System.currentTimeMillis());
            all.put(stateKey, state);
            prefs(c).edit().putString(COUNTER_STATE, all.toString()).apply();
        } catch (JSONException ignored) { }
        return Math.max(0L, resultValue);
    }

    static void recordTaskCounterRun(Context c, String taskId) {
        performCounterAction(c, "task_counter", taskId, "runs", "task", "count", 1L);
        performCounterAction(c, "task_counter", taskId, "runs", "global", "count", 1L);
    }

    private static long safeSignedAdd(long a, long b) {
        if (b > 0L && a > Long.MAX_VALUE - b) return Long.MAX_VALUE;
        if (b < 0L && a < Long.MIN_VALUE - b) return Long.MIN_VALUE;
        return a + b;
    }

    static JSONObject recognitionAsset(Context c, String id) {
        JSONArray all = recognitionAssets(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && item.optString("id").equals(id)) return item;
        }
        return null;
    }

    static void saveRecognitionAsset(Context c, String name, String kind, String value) throws JSONException {
        saveRecognitionAsset(c, name, kind, value, "Default");
    }

    static void saveRecognitionAsset(Context c, String name, String kind, String value, String group) throws JSONException {
        if (name == null || name.trim().isEmpty()) throw new JSONException("Resource name is required");
        if (kind == null || !(kind.equals("image") || kind.equals("color") || kind.equals("button"))) throw new JSONException("Unsupported resource kind");
        if (value == null || value.trim().isEmpty()) throw new JSONException("Resource value is required");
        String groupName = normalizeAssetGroup(c, group);
        JSONArray old = recognitionAssets(c), next = new JSONArray();
        String id = "asset-" + name.trim().toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "-");
        JSONObject replacement = new JSONObject().put("id", id).put("name", name.trim()).put("kind", kind)
                .put("value", value.trim()).put("asset_group", groupName).put("updated_at", System.currentTimeMillis());
        boolean found = false;
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i); if (item == null) continue;
            if (item.optString("id").equals(id) || item.optString("name").equalsIgnoreCase(name.trim())) {
                if (!found) next.put(replacement); found = true;
            } else next.put(item);
        }
        if (!found) next.put(replacement);
        prefs(c).edit().putString(RECOGNITION_ASSETS, next.toString()).apply(); performAutoBackup(c);
    }

    static void saveAssetGroup(Context c, String name) throws JSONException {
        String normalized = name == null ? "" : name.trim();
        if (normalized.isEmpty()) throw new JSONException("Group name is required");
        JSONArray groups = assetGroups(c);
        if (containsIgnoreCase(groups, normalized)) throw new JSONException("A group with that name already exists");
        groups.put(normalized);
        prefs(c).edit().putString(ASSET_GROUPS, groups.toString()).apply(); performAutoBackup(c);
    }

    static boolean renameAssetGroup(Context c, String oldName, String newName) throws JSONException {
        String oldValue = oldName == null ? "" : oldName.trim();
        String newValue = newName == null ? "" : newName.trim();
        if (oldValue.isEmpty() || newValue.isEmpty() || "Default".equalsIgnoreCase(oldValue)) return false;
        JSONArray groups = assetGroups(c);
        if (!containsIgnoreCase(groups, oldValue) || containsOtherIgnoreCase(groups, newValue, oldValue)) return false;
        JSONArray nextGroups = new JSONArray();
        for (int i = 0; i < groups.length(); i++) {
            String item = groups.optString(i);
            nextGroups.put(item.equalsIgnoreCase(oldValue) ? newValue : item);
        }
        JSONArray assets = recognitionAssets(c);
        for (int i = 0; i < assets.length(); i++) {
            JSONObject asset = assets.optJSONObject(i);
            if (asset != null && asset.optString("asset_group", "Default").equalsIgnoreCase(oldValue)) asset.put("asset_group", newValue);
        }
        prefs(c).edit().putString(ASSET_GROUPS, nextGroups.toString()).putString(RECOGNITION_ASSETS, assets.toString()).apply();
        performAutoBackup(c); return true;
    }

    static boolean deleteAssetGroup(Context c, String name) {
        String value = name == null ? "" : name.trim();
        if (value.isEmpty() || "Default".equalsIgnoreCase(value)) return false;
        JSONArray groups = assetGroups(c), nextGroups = new JSONArray();
        boolean found = false;
        for (int i = 0; i < groups.length(); i++) {
            String item = groups.optString(i);
            if (item.equalsIgnoreCase(value)) found = true; else nextGroups.put(item);
        }
        if (!found) return false;
        JSONArray assets = recognitionAssets(c);
        for (int i = 0; i < assets.length(); i++) {
            JSONObject asset = assets.optJSONObject(i);
            if (asset != null && asset.optString("asset_group", "Default").equalsIgnoreCase(value)) {
                try { asset.put("asset_group", "Default"); } catch (JSONException ignored) { }
            }
        }
        prefs(c).edit().putString(ASSET_GROUPS, nextGroups.toString()).putString(RECOGNITION_ASSETS, assets.toString()).apply();
        performAutoBackup(c); return true;
    }

    static void moveRecognitionAsset(Context c, String assetId, String group) throws JSONException {
        String groupName = normalizeAssetGroup(c, group);
        JSONArray assets = recognitionAssets(c); boolean changed = false;
        for (int i = 0; i < assets.length(); i++) {
            JSONObject item = assets.optJSONObject(i);
            if (item != null && item.optString("id").equals(assetId)) { item.put("asset_group", groupName); changed = true; break; }
        }
        if (changed) { prefs(c).edit().putString(RECOGNITION_ASSETS, assets.toString()).apply(); performAutoBackup(c); }
    }

    static JSONArray recognitionAssetsForTask(Context c, JSONObject task) throws JSONException {
        java.util.HashSet<String> values = new java.util.HashSet<>();
        collectTaskRecognitionValues(task == null ? null : task.optJSONArray("steps"), values, 0);
        JSONArray all = recognitionAssets(c), selected = new JSONArray();
        for (int i = 0; i < all.length(); i++) {
            JSONObject asset = all.optJSONObject(i); if (asset == null) continue;
            if (values.contains(asset.optString("value", ""))) selected.put(new JSONObject(asset.toString()));
        }
        collectTaskRecognitionValues(task == null ? null : task.optJSONArray("on_task_success_actions"), values, 0);
        collectTaskRecognitionValues(task == null ? null : task.optJSONArray("on_task_failure_actions"), values, 0);
        if (task != null) {
            for (int i = 0; i < all.length(); i++) {
                JSONObject asset = all.optJSONObject(i); if (asset == null) continue;
                boolean already = false;
                for (int j = 0; j < selected.length(); j++) {
                    JSONObject picked = selected.optJSONObject(j);
                    if (picked != null && picked.optString("id").equals(asset.optString("id"))) { already = true; break; }
                }
                if (!already && values.contains(asset.optString("value", ""))) selected.put(new JSONObject(asset.toString()));
            }
        }
        return selected;
    }

    static JSONArray assetGroupsForAssets(Context c, JSONArray assets) {
        java.util.ArrayList<String> names = new java.util.ArrayList<>();
        if (assets != null) for (int i = 0; i < assets.length(); i++) {
            JSONObject asset = assets.optJSONObject(i); if (asset == null) continue;
            String group = asset.optString("asset_group", "Default").trim();
            names.add(group.isEmpty() ? "Default" : group);
        }
        JSONArray groups = new JSONArray();
        java.util.List<String> unique = names.isEmpty()
                ? java.util.Collections.singletonList("Default") : AssetGroupPolicy.distinct(names);
        for (String group : unique) groups.put(group);
        return groups;
    }

    static int mergeSharedRecognitionAssets(Context c, JSONArray sharedAssets, JSONArray sharedGroups) throws JSONException {
        JSONArray groups = assetGroups(c);
        JSONArray existing = recognitionAssets(c), next = new JSONArray();
        java.util.HashSet<String> keys = new java.util.HashSet<>();
        java.util.HashSet<String> ids = new java.util.HashSet<>();
        for (int i = 0; i < existing.length(); i++) {
            JSONObject item = existing.optJSONObject(i); if (item == null) continue;
            next.put(item);
            ids.add(item.optString("id"));
            keys.add(assetIdentity(item));
        }
        int added = 0;
        if (sharedAssets != null) for (int i = 0; i < sharedAssets.length() && i < 1000; i++) {
            JSONObject item = sharedAssets.optJSONObject(i); if (item == null) continue;
            String kind = item.optString("kind", ""), value = item.optString("value", "").trim();
            if (!("image".equals(kind) || "color".equals(kind) || "button".equals(kind)) || value.isEmpty()) continue;
            String identity = kind + "\u0000" + value;
            if (keys.contains(identity)) continue;
            JSONObject copy = new JSONObject(item.toString());
            String id = copy.optString("id", "");
            if (id.isEmpty() || ids.contains(id)) id = "shared-asset-" + Long.toString(System.currentTimeMillis(), 36) + "-" + i;
            String group = copy.optString("asset_group", "Default").trim();
            if (group.isEmpty()) group = "Default";
            if (sharedGroups != null && sharedGroups.length() > 0 && !containsIgnoreCase(sharedGroups, group)) group = "Default";
            if (!containsIgnoreCase(groups, group)) groups.put(group);
            group = canonicalAssetGroup(groups, group);
            copy.put("id", id).put("asset_group", group).put("updated_at", System.currentTimeMillis());
            next.put(copy); ids.add(id); keys.add(identity); added++;
        }
        prefs(c).edit().putString(ASSET_GROUPS, groups.toString()).putString(RECOGNITION_ASSETS, next.toString()).apply();
        if (added > 0) performAutoBackup(c);
        return added;
    }

    private static String assetIdentity(JSONObject asset) {
        return asset.optString("kind", "") + "\u0000" + asset.optString("value", "");
    }

    private static void collectTaskRecognitionValues(JSONArray steps, java.util.Set<String> values, int depth) {
        if (steps == null || depth > 8) return;
        String[] keys = {"target", "color", "image_uri", "description", "view_id"};
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i); if (step == null) continue;
            for (String key : keys) { String value = step.optString(key, "").trim(); if (!value.isEmpty()) values.add(value); }
            collectTaskRecognitionValues(step.optJSONArray("microtask_steps"), values, depth + 1);
            collectTaskRecognitionValues(step.optJSONArray("retry_actions"), values, depth + 1);
            collectTaskRecognitionValues(step.optJSONArray("on_success_actions"), values, depth + 1);
            collectTaskRecognitionValues(step.optJSONArray("on_failure_actions"), values, depth + 1);
            collectTaskRecognitionValues(step.optJSONArray("on_task_success_actions"), values, depth + 1);
            collectTaskRecognitionValues(step.optJSONArray("on_task_failure_actions"), values, depth + 1);
            collectTaskRecognitionValues(step.optJSONArray("else_actions"), values, depth + 1);
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null && depth < 8) {
                for (int branchIndex = 0; branchIndex < branches.length(); branchIndex++) {
                    JSONObject branch = branches.optJSONObject(branchIndex);
                    if (branch != null) collectTaskRecognitionValues(branch.optJSONArray("actions"), values, depth + 1);
                }
            }
        }
    }

    private static String normalizeAssetGroup(Context c, String group) throws JSONException {
        String wanted = group == null || group.trim().isEmpty() ? "Default" : group.trim();
        JSONArray groups = assetGroups(c);
        if (containsIgnoreCase(groups, wanted)) return canonicalAssetGroup(groups, wanted);
        throw new JSONException("Recognition group does not exist");
    }

    private static boolean containsIgnoreCase(JSONArray values, String text) {
        for (int i = 0; i < values.length(); i++)
            if (AssetGroupPolicy.sameName(values.optString(i, ""), text)) return true;
        return false;
    }

    private static String canonicalAssetGroup(JSONArray groups, String candidate) {
        java.util.ArrayList<String> names = new java.util.ArrayList<>();
        for (int i = 0; i < groups.length(); i++) names.add(groups.optString(i, ""));
        return AssetGroupPolicy.canonicalName(names, candidate);
    }

    private static boolean containsOtherIgnoreCase(JSONArray values, String text, String except) {
        for (int i = 0; i < values.length(); i++) { String value = values.optString(i); if (!value.equalsIgnoreCase(except) && value.equalsIgnoreCase(text)) return true; }
        return false;
    }

    static void deleteRecognitionAsset(Context c, String id) {
        JSONArray old = recognitionAssets(c), next = new JSONArray();
        for (int i = 0; i < old.length(); i++) { JSONObject item = old.optJSONObject(i); if (item != null && !item.optString("id").equals(id)) next.put(item); }
        prefs(c).edit().putString(RECOGNITION_ASSETS, next.toString()).apply(); performAutoBackup(c);
    }

    static JSONObject textGroup(Context c, String idOrName) {
        JSONArray all = textGroups(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && (item.optString("id").equals(idOrName) || item.optString("name").equalsIgnoreCase(idOrName))) return item;
        }
        return null;
    }

    static void saveTextGroup(Context c, String name, JSONArray values) throws JSONException {
        if (name == null || name.trim().isEmpty()) throw new JSONException("Text group name is required");
        if (values == null || values.length() == 0) throw new JSONException("Add at least one text item");
        JSONArray safe = new JSONArray();
        for (int i = 0; i < values.length(); i++) { String v = values.optString(i, ""); if (!v.trim().isEmpty()) safe.put(v); }
        if (safe.length() == 0) throw new JSONException("Text group is empty");
        if (safe.length() > 500) throw new JSONException("A text group can contain at most 500 items");
        JSONArray old = textGroups(c), next = new JSONArray();
        String id = "text-" + name.trim().toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "-");
        JSONObject replacement = new JSONObject().put("id", id).put("name", name.trim()).put("items", safe).put("updated_at", System.currentTimeMillis());
        boolean found = false;
        for (int i = 0; i < old.length(); i++) { JSONObject item = old.optJSONObject(i); if (item == null) continue;
            if (item.optString("id").equals(id) || item.optString("name").equalsIgnoreCase(name.trim())) { if (!found) next.put(replacement); found = true; }
            else next.put(item);
        }
        if (!found) next.put(replacement);
        prefs(c).edit().putString(TEXT_GROUPS, next.toString()).apply(); performAutoBackup(c);
    }

    static void deleteTextGroup(Context c, String id) {
        JSONArray old = textGroups(c), next = new JSONArray();
        for (int i = 0; i < old.length(); i++) { JSONObject item = old.optJSONObject(i); if (item != null && !item.optString("id").equals(id)) next.put(item); }
        prefs(c).edit().putString(TEXT_GROUPS, next.toString()).apply(); performAutoBackup(c);
    }

    static JSONObject actionGroupTemplate(Context c, String id) {
        JSONArray all = actionGroupTemplates(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && item.optString("id").equals(id)) return item;
        }
        return null;
    }

    static void saveActionGroupTemplate(Context c, String name, JSONArray steps) throws JSONException {
        if (name == null || name.trim().isEmpty()) throw new JSONException("Template name is required");
        if (steps == null || steps.length() == 0) throw new JSONException("The selected action group is empty");
        JSONArray old = actionGroupTemplates(c), next = new JSONArray();
        String normalized = name.trim();
        String id = "group-" + normalized.toLowerCase(Locale.ROOT).replaceAll("[^a-z0-9]+", "-");
        boolean replaced = false;
        JSONArray safeSteps = new JSONArray();
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null) continue;
            JSONObject copy = new JSONObject(step.toString());
            copy.remove("id");
            safeSteps.put(copy);
        }
        if (safeSteps.length() == 0) throw new JSONException("No valid actions to save");
        JSONObject template = new JSONObject().put("id", id).put("name", normalized)
                .put("steps", safeSteps).put("updated_at", System.currentTimeMillis());
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i);
            if (item == null) continue;
            if (item.optString("id").equals(id) || item.optString("name").equalsIgnoreCase(normalized)) {
                if (!replaced) next.put(template);
                replaced = true;
            } else next.put(item);
        }
        if (!replaced) next.put(template);
        prefs(c).edit().putString(ACTION_GROUP_TEMPLATES, next.toString()).apply();
        performAutoBackup(c);
    }

    static void deleteActionGroupTemplate(Context c, String id) {
        JSONArray old = actionGroupTemplates(c), next = new JSONArray();
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i);
            if (item != null && !item.optString("id").equals(id)) next.put(item);
        }
        prefs(c).edit().putString(ACTION_GROUP_TEMPLATES, next.toString()).apply();
        performAutoBackup(c);
    }

    private static JSONArray array(Context c, String key) {
        try { return new JSONArray(prefs(c).getString(key, "[]")); }
        catch (Exception ignored) { return new JSONArray(); }
    }

    static void saveTask(Context c, JSONObject task) {
        JSONArray all = tasks(c), next = new JSONArray();
        String id = task.optString("id", "");
        if (id.isEmpty()) id = String.valueOf(System.currentTimeMillis());
        try {
            task.put("id", id);
            if (!task.has("order")) task.put("order", System.currentTimeMillis());
        } catch (JSONException ignored) { }
        boolean replaced = false;
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item == null) continue;
            if (item.optString("id").equals(id)) { next.put(task); replaced = true; }
            else next.put(item);
        }
        if (!replaced) next.put(task);
        prefs(c).edit().putString(TASKS, next.toString()).apply(); performAutoBackup(c);
    }


    /** Prepare imported tasks for review: remote requests, broadcasts and automatic triggers stay disabled. */
    static JSONObject sanitizeImportedTask(JSONObject source) throws JSONException {
        if (source == null) throw new JSONException("Imported task is empty");
        JSONObject safe = new JSONObject(source.toString());
        safe.put("external_run_enabled", false);
        JSONArray triggers = safe.optJSONArray("triggers");
        if (triggers != null) for (int i = 0; i < triggers.length(); i++) {
            JSONObject trigger = triggers.optJSONObject(i);
            if (trigger != null) trigger.put("enabled", false);
        }
        sanitizeImportedSteps(safe.optJSONArray("steps"), 0);
        sanitizeImportedSteps(safe.optJSONArray("on_task_success_actions"), 0);
        sanitizeImportedSteps(safe.optJSONArray("on_task_failure_actions"), 0);
        return safe;
    }

    private static void sanitizeImportedSteps(JSONArray steps, int depth) throws JSONException {
        if (steps == null || depth > 8) return;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null) continue;
            String type = step.optString("type", "");
            if ("request_get".equals(type) || "online_recognition".equals(type)) step.put("allow_network", false);
            if ("send_broadcast".equals(type)) step.put("allow_broadcast", false);
            if ("intent_uri".equals(type)) step.put("allow_intent_uri", false);
            sanitizeImportedSteps(step.optJSONArray("microtask_steps"), depth + 1);
            sanitizeImportedSteps(step.optJSONArray("retry_actions"), depth + 1);
            sanitizeImportedSteps(step.optJSONArray("on_success_actions"), depth + 1);
            sanitizeImportedSteps(step.optJSONArray("on_failure_actions"), depth + 1);
            sanitizeImportedSteps(step.optJSONArray("on_task_success_actions"), depth + 1);
            sanitizeImportedSteps(step.optJSONArray("on_task_failure_actions"), depth + 1);
            sanitizeImportedSteps(step.optJSONArray("else_actions"), depth + 1);
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null && depth < 8) {
                for (int branchIndex = 0; branchIndex < branches.length(); branchIndex++) {
                    JSONObject branch = branches.optJSONObject(branchIndex);
                    if (branch != null) sanitizeImportedSteps(branch.optJSONArray("actions"), depth + 1);
                }
            }
        }
    }

    static JSONArray tasksReferencing(Context c, String referencedTaskId) {
        JSONArray result = new JSONArray();
        JSONArray all = tasks(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject task = all.optJSONObject(i);
            if (task == null || referencedTaskId.equals(task.optString("id"))) continue;
            if (referencesTask(task.optJSONArray("steps"), referencedTaskId, 0)
                    || referencesTask(task.optJSONArray("on_task_success_actions"), referencedTaskId, 0)
                    || referencesTask(task.optJSONArray("on_task_failure_actions"), referencedTaskId, 0)) result.put(task);
        }
        return result;
    }

    private static boolean referencesTask(JSONArray steps, String id, int depth) {
        if (steps == null || depth > 8) return false;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null) continue;
            if ("run_subtask".equals(step.optString("type")) && id.equals(step.optString("task_id"))) return true;
            if (referencesTask(step.optJSONArray("microtask_steps"), id, depth + 1)) return true;
            if (referencesTask(step.optJSONArray("retry_actions"), id, depth + 1)) return true;
            if (referencesTask(step.optJSONArray("on_success_actions"), id, depth + 1)) return true;
            if (referencesTask(step.optJSONArray("on_failure_actions"), id, depth + 1)) return true;
            if (referencesTask(step.optJSONArray("else_actions"), id, depth + 1)) return true;
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null && depth < 8) {
                for (int branchIndex = 0; branchIndex < branches.length(); branchIndex++) {
                    JSONObject branch = branches.optJSONObject(branchIndex);
                    if (branch != null && referencesTask(branch.optJSONArray("actions"), id, depth + 1)) return true;
                }
            }
        }
        return false;
    }

    static JSONObject task(Context c, String id) {
        JSONArray all = tasks(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && item.optString("id").equals(id)) return item;
        }
        return null;
    }

    static void deleteTask(Context c, String id) {
        JSONArray all = tasks(c), next = new JSONArray();
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && !item.optString("id").equals(id)) next.put(item);
        }
        prefs(c).edit().putString(TASKS, next.toString()).apply(); performAutoBackup(c);
    }

    static void addHistory(Context c, String message) { addHistory(c, message, "", "info"); }
    static void addHistory(Context c, String message, String taskId, String status) { addHistory(c, message, taskId, status, ""); }
    static void addHistory(Context c, String message, String taskId, String status, String screenshotPath) {
        JSONArray old = history(c), next = new JSONArray();
        try {
            JSONObject item = new JSONObject().put("time", System.currentTimeMillis())
                    .put("message", message).put("task_id", taskId == null ? "" : taskId)
                    .put("status", status == null ? "info" : status);
            if (screenshotPath != null && !screenshotPath.isEmpty()) item.put("screenshot_path", screenshotPath);
            next.put(item);
        } catch (JSONException ignored) { return; }
        for (int i = 0; i < old.length() && i < 499; i++) {
            JSONObject item = old.optJSONObject(i);
            if (item != null) next.put(item);
        }
        prefs(c).edit().putString(HISTORY, next.toString()).apply();
    }

    static void addRunHistory(Context c, String message, String taskId, String status, long startedAt, int actionsExecuted) {
        addRunHistory(c, message, taskId, status, startedAt, actionsExecuted, null);
    }

    static void addRunHistory(Context c, String message, String taskId, String status, long startedAt,
                              int actionsExecuted, JSONArray actionDetails) {
        addRunHistory(c, message, taskId, status, startedAt, actionsExecuted, actionDetails, -1L);
    }

    static void addRunHistory(Context c, String message, String taskId, String status, long startedAt,
                              int actionsExecuted, JSONArray actionDetails, long measuredDurationMs) {
        addRunHistory(c, message, taskId, status, startedAt, actionsExecuted, actionDetails, measuredDurationMs, "");
    }

    static void addRunHistory(Context c, String message, String taskId, String status, long startedAt,
                              int actionsExecuted, JSONArray actionDetails, long measuredDurationMs, String screenshotPath) {
        JSONArray old = history(c), next = new JSONArray();
        long endedAt = System.currentTimeMillis();
        long duration = measuredDurationMs >= 0L ? measuredDurationMs
                : (startedAt > 0 ? Math.max(0L, endedAt - startedAt) : 0L);
        try {
            JSONObject item = new JSONObject().put("time", endedAt)
                    .put("message", message == null ? "Automation finished" : message)
                    .put("task_id", taskId == null ? "" : taskId)
                    .put("status", status == null ? "info" : status)
                    .put("started_at", Math.max(0L, startedAt))
                    .put("duration_ms", duration)
                    .put("actions_executed", Math.max(0, actionsExecuted));
            JSONObject savedTask = task(c, taskId == null ? "" : taskId);
            if (savedTask != null) item.put("task_name", savedTask.optString("name", "Automation"));
            if (actionDetails != null && actionDetails.length() > 0) {
                item.put("action_details", new JSONArray(actionDetails.toString()));
            }
            if (screenshotPath != null && !screenshotPath.trim().isEmpty()) item.put("screenshot_path", screenshotPath);
            next.put(item);
        } catch (JSONException ignored) { return; }
        for (int i = 0; i < old.length() && i < 499; i++) {
            JSONObject item = old.optJSONObject(i);
            if (item != null) next.put(item);
        }
        prefs(c).edit()
                .putString(HISTORY, next.toString())
                .putLong(STATS_RUNTIME_MS, safeAdd(totalRuntimeMs(c), duration))
                .apply();
    }

    private static long safeAdd(long a, long b) {
        if (b > 0 && a > Long.MAX_VALUE - b) return Long.MAX_VALUE;
        return Math.max(0L, a + b);
    }

    static void clearHistory(Context c) { prefs(c).edit().putString(HISTORY, "[]").apply(); performAutoBackup(c); }

    static void setVariable(Context c, String name, String value, String type) {
        setVariable(c, name, value, type, true, value, false);
    }

    static void setVariable(Context c, String name, String value, String type, boolean persistent) {
        JSONObject existing = variableObject(c, name);
        String defaultValue = existing == null ? (value == null ? "" : value) : existing.optString("default_value", existing.optString("value", ""));
        boolean dailyReset = existing != null && existing.optBoolean("daily_reset", false);
        setVariable(c, name, value, type, persistent, defaultValue, dailyReset);
    }

    static void setVariable(Context c, String name, String value, String type, boolean persistent, String defaultValue, boolean dailyReset) {
        if (name == null || name.trim().isEmpty()) return;
        JSONArray old = variables(c), next = new JSONArray();
        JSONObject replacement = variableObject(c, name);
        try {
            replacement = replacement == null ? new JSONObject() : new JSONObject(replacement.toString());
            replacement.put("name", name.trim()).put("value", value == null ? "" : value)
                    .put("type", type == null ? "string" : type).put("persistent", persistent)
                    .put("default_value", defaultValue == null ? "" : defaultValue).put("daily_reset", dailyReset)
                    .put("updated_at", System.currentTimeMillis());
        } catch (JSONException ignored) { return; }
        boolean found = false;
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i);
            if (item == null) continue;
            if (item.optString("name").equals(name.trim())) { next.put(replacement); found = true; }
            else next.put(item);
        }
        if (!found) next.put(replacement);
        prefs(c).edit().putString(VARIABLES, next.toString()).apply();
    }

    static void saveVariableObject(Context c, JSONObject replacement) {
        if (replacement == null || replacement.optString("name").trim().isEmpty()) return;
        JSONArray old = variables(c), next = new JSONArray(); boolean found = false;
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i); if (item == null) continue;
            if (item.optString("name").equals(replacement.optString("name"))) { next.put(replacement); found = true; }
            else next.put(item);
        }
        if (!found) next.put(replacement);
        prefs(c).edit().putString(VARIABLES, next.toString()).apply();
    }

    static JSONObject variableObject(Context c, String name) {
        if (name == null) return null;
        JSONArray all = variables(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && item.optString("name").equals(name.trim())) return item;
        }
        return null;
    }

    static void clearTemporaryVariables(Context c) {
        JSONArray old = variables(c), next = new JSONArray();
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i);
            if (item != null && item.optBoolean("persistent", true)) next.put(item);
        }
        prefs(c).edit().putString(VARIABLES, next.toString()).apply();
    }

    static void restoreTemporaryVariables(Context c, JSONArray snapshot) {
        JSONArray current = variables(c), restored = new JSONArray();
        for (int i = 0; i < current.length(); i++) {
            JSONObject item = current.optJSONObject(i);
            if (item != null && item.optBoolean("persistent", true)) restored.put(item);
        }
        if (snapshot != null) for (int i = 0; i < snapshot.length(); i++) {
            JSONObject item = snapshot.optJSONObject(i);
            if (item != null && !item.optBoolean("persistent", true)) restored.put(item);
        }
        prefs(c).edit().putString(VARIABLES, restored.toString()).apply();
    }

    static void resetVariable(Context c, String name) {
        JSONObject item = variableObject(c, name);
        if (item == null) return;
        try { item.put("value", item.optString("default_value", "")); item.put("updated_at", System.currentTimeMillis()); }
        catch (JSONException ignored) { return; }
        JSONArray all = variables(c), next = new JSONArray();
        for (int i = 0; i < all.length(); i++) { JSONObject row = all.optJSONObject(i); if (row != null) next.put(row.optString("name").equals(name) ? item : row); }
        prefs(c).edit().putString(VARIABLES, next.toString()).apply();
    }

    static void applyDailyVariableResets(Context c) {
        String today = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(new Date());
        JSONArray all = variables(c), next = new JSONArray(); boolean changed = false;
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i); if (item == null) continue;
            if (item.optBoolean("daily_reset", false) && !today.equals(item.optString("last_reset_date"))) {
                try { item.put("value", item.optString("default_value", "")); item.put("last_reset_date", today); item.put("updated_at", System.currentTimeMillis()); changed = true; }
                catch (JSONException ignored) { }
            }
            next.put(item);
        }
        if (changed) prefs(c).edit().putString(VARIABLES, next.toString()).apply();
    }

    /** Resets every persistent variable to its declared default once on the first run of a day. */
    static boolean resetPersistentVariablesForDailyRun(Context c) {
        if (!prefs(c).getBoolean(DAILY_PERSISTENT_RESET, false)) return false;
        String today = new SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(new Date());
        if (today.equals(prefs(c).getString(DAILY_PERSISTENT_RESET_DATE, ""))) return false;
        resetAllPersistentVariables(c);
        prefs(c).edit().putString(DAILY_PERSISTENT_RESET_DATE, today).apply();
        return true;
    }

    static boolean dailyPersistentResetEnabled(Context c) { return prefs(c).getBoolean(DAILY_PERSISTENT_RESET, false); }
    static void setDailyPersistentResetEnabled(Context c, boolean enabled) {
        prefs(c).edit().putBoolean(DAILY_PERSISTENT_RESET, enabled).apply();
        if (!enabled) prefs(c).edit().remove(DAILY_PERSISTENT_RESET_DATE).apply();
        performAutoBackup(c);
    }

    static void resetAllPersistentVariables(Context c) {
        JSONArray all = variables(c), next = new JSONArray();
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item == null) continue;
            if (item.optBoolean("persistent", true)) {
                try { item.put("value", item.optString("default_value", "")); item.put("updated_at", System.currentTimeMillis()); }
                catch (JSONException ignored) { }
            }
            next.put(item);
        }
        prefs(c).edit().putString(VARIABLES, next.toString()).apply(); performAutoBackup(c);
    }

    static String taskSortMode(Context c) { return prefs(c).getString(TASK_SORT, "order"); }
    static void setTaskSortMode(Context c, String mode) { if ("name".equals(mode) || "priority".equals(mode) || "favorites".equals(mode)) prefs(c).edit().putString(TASK_SORT, mode).apply(); else prefs(c).edit().putString(TASK_SORT, "order").apply(); performAutoBackup(c); }
    static boolean gestureTrailsEnabled(Context c) { return prefs(c).getBoolean(GESTURE_TRAILS_ENABLED, false); }
    static void setGestureTrailsEnabled(Context c, boolean enabled) { prefs(c).edit().putBoolean(GESTURE_TRAILS_ENABLED, enabled).apply(); performAutoBackup(c); }

    static String recognitionPrecision(Context c) { return prefs(c).getString(RECOGNITION_PRECISION, "balanced"); }
    static void setRecognitionPrecision(Context c, String mode) { if ("fast".equals(mode) || "accurate".equals(mode)) prefs(c).edit().putString(RECOGNITION_PRECISION, mode).apply(); else prefs(c).edit().putString(RECOGNITION_PRECISION, "balanced").apply(); }

    static String variable(Context c, String name, String fallback) {
        JSONArray all = variables(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && item.optString("name").equals(name)) return item.optString("value", fallback);
        }
        return fallback;
    }

    static void restoreVariables(Context c, JSONArray snapshot) {
        if (snapshot == null) return;
        prefs(c).edit().putString(VARIABLES, snapshot.toString()).apply();
    }

    static void deleteVariable(Context c, String name) {
        JSONArray old = variables(c), next = new JSONArray();
        for (int i = 0; i < old.length(); i++) {
            JSONObject item = old.optJSONObject(i);
            if (item != null && !item.optString("name").equals(name)) next.put(item);
        }
        prefs(c).edit().putString(VARIABLES, next.toString()).apply();
    }

    static void deleteFolder(Context c, String name) {
        if (name == null) return;
        JSONArray old = folders(c), next = new JSONArray();
        for (int i = 0; i < old.length(); i++) { String item = old.optString(i); if (!item.equalsIgnoreCase(name.trim())) next.put(item); }
        prefs(c).edit().putString(FOLDERS, next.toString()).apply(); performAutoBackup(c);
    }

    static void saveFolder(Context c, String name) {
        if (name == null || name.trim().isEmpty()) return;
        JSONArray old = folders(c);
        for (int i = 0; i < old.length(); i++) if (name.trim().equalsIgnoreCase(old.optString(i))) return;
        old.put(name.trim()); prefs(c).edit().putString(FOLDERS, old.toString()).apply(); performAutoBackup(c);
    }

    static JSONObject exportAll(Context c) throws JSONException {
        JSONArray portableHistory = new JSONArray();
        JSONArray localHistory = history(c);
        for (int i = 0; i < localHistory.length(); i++) {
            JSONObject item = localHistory.optJSONObject(i); if (item == null) continue;
            JSONObject portable = new JSONObject(item.toString()); portable.remove("screenshot_path"); portableHistory.put(portable);
        }
        return new JSONObject().put("format", "mila-backup")
                .put("schema", 10).put("created_at", System.currentTimeMillis())
                .put("tasks", tasks(c)).put("variables", variables(c))
                .put("folders", folders(c)).put("history", portableHistory)
                .put("action_group_templates", actionGroupTemplates(c))
                .put("recognition_assets", recognitionAssets(c)).put("asset_groups", assetGroups(c)).put("text_groups", textGroups(c))
                .put("task_sort_mode", taskSortMode(c)).put("recognition_precision", recognitionPrecision(c))
                .put("daily_persistent_reset_enabled", dailyPersistentResetEnabled(c))
                .put("gesture_trails_enabled", gestureTrailsEnabled(c))
                .put("stats_total_executions", totalExecutions(c))
                .put("stats_total_runtime_ms", totalRuntimeMs(c))
                .put("counter_state", counterStateForBackup(c))
                .put("application_settings", applicationSettings(c))
                .put("appearance_settings", MilaTheme.exportSettings(c));
    }

    static JSONObject applicationSettings(Context c) throws JSONException {
        return new JSONObject()
                .put("default_action_delay_ms", defaultActionDelayMs(c))
                .put("default_swipe_duration_ms", defaultSwipeDurationMs(c))
                .put("default_random_offset_px", defaultRandomOffsetPx(c))
                .put("point_size_dp", pointSizeDp(c))
                .put("gesture_trail_opacity", gestureTrailOpacity(c))
                .put("show_panel_text", showPanelText(c))
                .put("show_duration", showDuration(c))
                .put("show_repeat", showRepeat(c))
                .put("show_preview", showPreview(c))
                .put("show_performance", showPerformance(c))
                .put("failure_screenshot_default", failureScreenshotDefault(c))
                .put("default_task_max_runtime_seconds", defaultTaskMaxRuntimeSeconds(c))
                .put("default_task_max_action_executions", defaultTaskMaxActionExecutions(c))
                .put("default_repeat_click_count", defaultRepeatClickCount(c))
                .put("record_actions_enabled", recordActionsEnabled(c))
                .put("raw_touch_recording_enabled", rawTouchRecordingEnabled(c))
                .put("pause_message", pauseMessage(c))
                .put("action_delay_enabled", actionDelayEnabled(c))
                .put("batch_duration_edit_enabled", batchDurationEditingEnabled(c))
                .put("default_random_wait_min_ms", defaultRandomWaitMinMs(c))
                .put("default_random_wait_max_ms", defaultRandomWaitMaxMs(c));
    }

    private static JSONObject counterStateForBackup(Context c) {
        try { return new JSONObject(prefs(c).getString(COUNTER_STATE, "{}")); }
        catch (Exception ignored) { return new JSONObject(); }
    }

    private static long countRunHistory(JSONArray entries) {
        long count = 0;
        if (entries == null) return count;
        for (int i = 0; i < entries.length(); i++) {
            JSONObject item = entries.optJSONObject(i);
            if (item == null) continue;
            String status = item.optString("status", "");
            if ("success".equals(status) || "failed".equals(status) || "stopped".equals(status) || "interrupted".equals(status)) count++;
        }
        return count;
    }

    private static long sumRunHistoryDuration(JSONArray entries) {
        long total = 0;
        if (entries == null) return total;
        for (int i = 0; i < entries.length(); i++) {
            JSONObject item = entries.optJSONObject(i);
            if (item == null) continue;
            long value = Math.max(0L, item.optLong("duration_ms", 0L));
            total = safeAdd(total, value);
        }
        return total;
    }

    /** Append tasks imported from a CMmBK archive without replacing existing Mila data. */
    static int appendCmmbkImport(Context c, JSONObject report) throws JSONException {
        if (report == null || !"cmmbk-import-report".equals(report.optString("format")))
            throw new JSONException("Unsupported reference backup report");
        JSONArray incoming = report.optJSONArray("tasks");
        JSONArray incomingGroups = report.optJSONArray("text_groups");
        if (incoming == null) throw new JSONException("The reference backup contains no task list");
        if (incoming.length() > 200) throw new JSONException("Too many reference tasks");
        JSONArray current = tasks(c), merged = new JSONArray();
        java.util.HashSet<String> ids = new java.util.HashSet<>();
        java.util.HashSet<String> sourceKeys = new java.util.HashSet<>();
        for (int i = 0; i < current.length(); i++) {
            JSONObject item = current.optJSONObject(i); if (item == null) continue;
            merged.put(item); ids.add(item.optString("id"));
            String sourceKey = item.optString("reference_task_key", "");
            String sourceBundle = item.optString("reference_bundle_id", "");
            if (!sourceKey.isEmpty()) sourceKeys.add(sourceBundle + "|" + sourceKey);
        }
        Map<String, JSONArray> persistedAssetsByBundle = persistCmmbkArchiveEntries(c, report);
        Map<String, JSONObject> sourceRecordPathsByBundle = persistCmmbkSourceRecords(c, report);
        String originalArchivePath = persistCmmbkOriginalArchive(c, report);
        int added = 0;
        for (int i = 0; i < incoming.length(); i++) {
            JSONObject item = incoming.optJSONObject(i); if (item == null) continue;
            String sourceKey = item.optString("reference_task_key", "");
            String bundleId = item.optString("reference_bundle_id", "");
            String sourceIdentity = bundleId + "|" + sourceKey;
            if (!sourceKey.isEmpty() && sourceKeys.contains(sourceIdentity)) continue;
            JSONObject safe = sanitizeImportedTask(item);
            bundleId = safe.optString("reference_bundle_id", bundleId);
            JSONArray persistedAssets = persistedAssetsByBundle.get(bundleId);
            if (persistedAssets != null) safe.put("reference_archive_assets", new JSONArray(persistedAssets.toString()));
            JSONObject sourceRecordPaths = sourceRecordPathsByBundle.get(bundleId);
            if (sourceRecordPaths != null) safe.put("reference_source_record_paths", new JSONObject(sourceRecordPaths.toString()));
            safe.put("enabled", false);
            safe.put("external_run_enabled", false);
            safe.put("reference_import_state", "review_required");
            if (originalArchivePath != null) safe.put("reference_original_archive_path", originalArchivePath);
            safe.put("reference_archive_sha256", report.optString("archive_sha256", ""));
            String id = safe.optString("id", "");
            if (id.isEmpty() || ids.contains(id)) id = "cmmbk-" + System.currentTimeMillis() + "-" + i;
            safe.put("id", id);
            safe.put("order", System.currentTimeMillis() + i);
            ids.add(id); if (!sourceKey.isEmpty()) sourceKeys.add(sourceIdentity);
            merged.put(safe); added++;
        }
        JSONArray existingGroups = textGroups(c), mergedGroups = new JSONArray();
        java.util.HashSet<String> groupIds = new java.util.HashSet<>();
        for (int i = 0; i < existingGroups.length(); i++) {
            JSONObject item = existingGroups.optJSONObject(i); if (item == null) continue;
            mergedGroups.put(item); groupIds.add(item.optString("id"));
        }
        if (incomingGroups != null) for (int i = 0; i < incomingGroups.length(); i++) {
            JSONObject item = incomingGroups.optJSONObject(i); if (item == null) continue;
            String id = item.optString("id", "");
            if (id.isEmpty() || groupIds.contains(id)) continue;
            mergedGroups.put(item); groupIds.add(id);
        }
        prefs(c).edit().putString(TASKS, merged.toString()).putString(TEXT_GROUPS, mergedGroups.toString()).apply();
        performAutoBackup(c);
        return added;
    }

    /** Persist binary image_file members from a reference backup outside SharedPreferences. */
    private static Map<String, JSONArray> persistCmmbkArchiveEntries(Context c, JSONObject report) throws JSONException {
        Map<String, JSONArray> byBundle = new java.util.HashMap<>();
        JSONArray assets = report.optJSONArray("archive_assets");
        if (assets == null) return byBundle;
        File root = new File(c.getFilesDir(), "reference_imports/cmmbk");
        for (int i = 0; i < assets.length(); i++) {
            JSONObject asset = assets.optJSONObject(i); if (asset == null) continue;
            String bundleId = safePathPart(asset.optString("bundle_id", "root"));
            String sourcePath = asset.optString("source_path", "");
            String content = asset.optString("content_base64", "");
            if (sourcePath.isEmpty() || content.isEmpty()) continue;
            String[] rawParts = sourcePath.split("/");
            File bundleRoot = new File(root, bundleId);
            File target = bundleRoot;
            int firstRelativePart = "root".equals(bundleId) ? 0 : 1;
            for (int p = firstRelativePart; p < rawParts.length; p++) target = new File(target, safePathPart(rawParts[p]));
            try {
                File canonicalRoot = bundleRoot.getCanonicalFile();
                File canonicalTarget = target.getCanonicalFile();
                if (!canonicalTarget.getPath().startsWith(canonicalRoot.getPath() + File.separator)) continue;
                File parent = canonicalTarget.getParentFile();
                if (parent != null && !parent.exists() && !parent.mkdirs()) continue;
                byte[] bytes = Base64.decode(content, Base64.DEFAULT);
                if (bytes.length > 4 * 1024 * 1024 || bytes.length != asset.optInt("size", bytes.length)) continue;
                try (FileOutputStream out = new FileOutputStream(canonicalTarget)) { out.write(bytes); out.flush(); }
                JSONArray list = byBundle.get(bundleId);
                if (list == null) { list = new JSONArray(); byBundle.put(bundleId, list); }
                list.put(new JSONObject().put("source_path", sourcePath)
                        .put("local_path", canonicalTarget.getAbsolutePath())
                        .put("size", bytes.length).put("sha256", asset.optString("sha256", "")));
            } catch (Exception ignored) { }
        }
        return byBundle;
    }

    /** Preserve the exact compressed .cmmbk bytes, including files and record types Mila does not interpret. */
    private static String persistCmmbkOriginalArchive(Context c, JSONObject report) {
        String encoded = report.optString("archive_base64", "");
        if (encoded.isEmpty()) return null;
        try {
            byte[] bytes = Base64.decode(encoded, Base64.DEFAULT);
            if (bytes.length == 0 || bytes.length > 32 * 1024 * 1024
                    || bytes.length != report.optInt("archive_size", bytes.length)) return null;
            String hash = report.optString("archive_sha256", "");
            if (!hash.matches("[a-fA-F0-9]{64}")) return null;
            File dir = new File(c.getFilesDir(), "reference_imports/cmmbk");
            if (!dir.exists() && !dir.mkdirs()) return null;
            File target = new File(dir, "original-" + hash.toLowerCase(Locale.ROOT) + ".cmmbk").getCanonicalFile();
            if (!target.getPath().startsWith(dir.getCanonicalPath() + File.separator)) return null;
            if (!target.exists()) try (FileOutputStream out = new FileOutputStream(target)) { out.write(bytes); out.flush(); }
            return target.getAbsolutePath();
        } catch (Exception ignored) { return null; }
    }

    /** Persist the original source JSON records and opaque base_info outside SharedPreferences. */
    private static Map<String, JSONObject> persistCmmbkSourceRecords(Context c, JSONObject report) throws JSONException {
        Map<String, JSONObject> paths = new java.util.HashMap<>();
        JSONArray bundles = report.optJSONArray("archive_bundles");
        if (bundles == null) return paths;
        File root = new File(c.getFilesDir(), "reference_imports/cmmbk");
        String[] records = {"task_info", "action_info", "folder_task_info", "variable_info", "base_info"};
        for (int i = 0; i < bundles.length(); i++) {
            JSONObject bundle = bundles.optJSONObject(i); if (bundle == null) continue;
            String bundleId = safePathPart(bundle.optString("bundle_id", "root"));
            File dir = new File(root, bundleId);
            JSONObject stored = new JSONObject();
            try {
                if (!dir.exists() && !dir.mkdirs()) continue;
                String canonicalDir = dir.getCanonicalPath();
                for (String record : records) {
                    String encoded = bundle.optString(record + "_base64", "");
                    if (encoded.isEmpty()) continue;
                    byte[] bytes = Base64.decode(encoded, Base64.DEFAULT);
                    int limit = "action_info".equals(record) ? 12 * 1024 * 1024 : 4 * 1024 * 1024;
                    if (bytes.length > limit) continue;
                    String filename = "base_info".equals(record) ? "base_info.opaque" : record + ".json";
                    File target = new File(dir, filename).getCanonicalFile();
                    if (!target.getPath().startsWith(canonicalDir + File.separator)) continue;
                    try (FileOutputStream out = new FileOutputStream(target)) { out.write(bytes); out.flush(); }
                    stored.put(filename, new JSONObject()
                            .put("local_path", target.getAbsolutePath())
                            .put("size", bytes.length)
                            .put("sha256", bundle.optString(record + "_sha256", ""))
                            .put("opaque", "base_info".equals(record)));
                }
                if (stored.length() > 0) paths.put(bundleId, stored);
            } catch (Exception ignored) { }
        }
        return paths;
    }

    private static String safePathPart(String value) {
        if (value == null || value.isEmpty() || ".".equals(value) || "..".equals(value)) return "unknown";
        return value.replaceAll("[^A-Za-z0-9._-]", "_");
    }

    static JSONObject taskByReferenceKey(Context c, String key) {
        if (key == null || key.trim().isEmpty()) return null;
        JSONArray all = tasks(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item != null && key.equals(item.optString("reference_task_key", ""))) return item;
        }
        return null;
    }

    static void importAll(Context c, JSONObject backup) throws JSONException {
        if (!"mila-backup".equals(backup.optString("format"))) throw new JSONException("Unsupported backup format");
        JSONArray importedTasks = backup.optJSONArray("tasks");
        if (importedTasks == null) throw new JSONException("Backup has no task list");
        if (importedTasks.length() > 500) throw new JSONException("Backup contains more than 500 tasks");
        JSONArray safeTasks = new JSONArray();
        java.util.HashSet<String> seenTaskIds = new java.util.HashSet<>();
        long totalSteps = 0;
        for (int i = 0; i < importedTasks.length(); i++) {
            JSONObject item = importedTasks.optJSONObject(i);
            if (item == null) continue;
            JSONArray steps = item.optJSONArray("steps");
            if (steps == null) throw new JSONException("A task is missing its action list");
            if (steps.length() > 5000) throw new JSONException("A task contains more than 5,000 actions");
            totalSteps += steps.length();
            if (totalSteps > 50000) throw new JSONException("Backup contains too many actions");
            JSONObject safeTask = sanitizeImportedTask(item);
            String id = safeTask.optString("id", "").trim();
            if (id.isEmpty() || seenTaskIds.contains(id)) id = "imported-" + System.currentTimeMillis() + "-" + i;
            seenTaskIds.add(id); safeTask.put("id", id);
            safeTasks.put(safeTask);
        }
        JSONArray importedVars = backup.optJSONArray("variables");
        JSONArray importedFolders = backup.optJSONArray("folders");
        JSONArray importedHistory = backup.optJSONArray("history");
        JSONArray importedTemplates = backup.optJSONArray("action_group_templates");
        JSONArray importedAssets = backup.optJSONArray("recognition_assets");
        JSONArray importedTextGroups = backup.optJSONArray("text_groups");
        JSONArray importedAssetGroups = backup.optJSONArray("asset_groups");
        if (importedVars != null && importedVars.length() > 2000) throw new JSONException("Backup contains too many variables");
        if (importedFolders != null && importedFolders.length() > 500) throw new JSONException("Backup contains too many folders");
        if (importedTemplates != null && importedTemplates.length() > 500) throw new JSONException("Backup contains too many action templates");
        if (importedAssets != null && importedAssets.length() > 1000) throw new JSONException("Backup contains too many recognition resources");
        if (importedTextGroups != null && importedTextGroups.length() > 1000) throw new JSONException("Backup contains too many text groups");
        JSONArray currentTasks = tasks(c);
        for (int i = 0; i < currentTasks.length(); i++) {
            JSONObject current = currentTasks.optJSONObject(i);
            if (current != null) TaskScheduler.cancelTask(c, current.optString("id", ""));
        }
        SharedPreferences.Editor e = prefs(c).edit().putString(TASKS, safeTasks.toString());
        e.putString(VARIABLES, importedVars == null ? "[]" : importedVars.toString());
        e.putString(FOLDERS, importedFolders == null ? "[]" : importedFolders.toString());
        e.putString(ACTION_GROUP_TEMPLATES, importedTemplates == null ? "[]" : importedTemplates.toString());
        e.putString(RECOGNITION_ASSETS, importedAssets == null ? "[]" : importedAssets.toString());
        JSONArray safeAssetGroups = new JSONArray();
        safeAssetGroups.put("Default");
        if (importedAssetGroups != null) for (int i = 0; i < importedAssetGroups.length(); i++) { String g = importedAssetGroups.optString(i, "").trim(); if (!g.isEmpty() && !containsIgnoreCase(safeAssetGroups, g)) safeAssetGroups.put(g); }
        if (importedAssets != null) for (int i = 0; i < importedAssets.length(); i++) { JSONObject asset = importedAssets.optJSONObject(i); if (asset != null) { String g = asset.optString("asset_group", "Default").trim(); if (!g.isEmpty() && !containsIgnoreCase(safeAssetGroups, g)) safeAssetGroups.put(g); } }
        e.putString(ASSET_GROUPS, safeAssetGroups.toString());
        e.putString(TEXT_GROUPS, importedTextGroups == null ? "[]" : importedTextGroups.toString());
        JSONArray safeHistory = new JSONArray();
        if (importedHistory != null) for (int i = 0; i < importedHistory.length(); i++) {
            JSONObject item = importedHistory.optJSONObject(i); if (item == null) continue;
            JSONObject safe = new JSONObject(item.toString()); safe.remove("screenshot_path"); safeHistory.put(safe);
        }
        e.putString(HISTORY, safeHistory.toString());
        setTaskSortMode(c, backup.optString("task_sort_mode", "order"));
        setRecognitionPrecision(c, backup.optString("recognition_precision", "balanced"));
        e.putBoolean(DAILY_PERSISTENT_RESET, backup.optBoolean("daily_persistent_reset_enabled", false));
        e.putBoolean(GESTURE_TRAILS_ENABLED, backup.optBoolean("gesture_trails_enabled", false));
        long importedExecutions = backup.has("stats_total_executions")
                ? Math.max(0L, backup.optLong("stats_total_executions", 0L)) : countRunHistory(safeHistory);
        long importedRuntime = backup.has("stats_total_runtime_ms")
                ? Math.max(0L, backup.optLong("stats_total_runtime_ms", 0L)) : sumRunHistoryDuration(safeHistory);
        e.putLong(STATS_EXECUTIONS, importedExecutions);
        e.putLong(STATS_RUNTIME_MS, importedRuntime);
        JSONObject importedCounterState = backup.optJSONObject("counter_state");
        JSONObject safeCounterState = new JSONObject();
        if (importedCounterState != null) {
            java.util.Iterator<String> counterKeys = importedCounterState.keys();
            int counterEntries = 0;
            while (counterKeys.hasNext() && counterEntries < 2000) {
                String key = counterKeys.next(); JSONObject value = importedCounterState.optJSONObject(key);
                if (value == null || key.length() > 300) continue;
                String[] parts = key.split("\\|", 4);
                if (parts.length != 4 || !("execution_counter".equals(parts[0]) || "task_counter".equals(parts[0]) || "time_counter".equals(parts[0]))) continue;
                JSONObject cleaned = new JSONObject();
                cleaned.put("value", Math.max(-1000000000L, Math.min(1000000000L, value.optLong("value", 0L))));
                cleaned.put("elapsed_ms", Math.max(0L, Math.min(315360000000L, value.optLong("elapsed_ms", 0L))));
                cleaned.put("active", value.optBoolean("active", false));
                cleaned.put("started_elapsed_ms", 0L);
                cleaned.put("updated_at", Math.max(0L, value.optLong("updated_at", 0L)));
                safeCounterState.put(key, cleaned); counterEntries++;
            }
        }
        e.putString(COUNTER_STATE, safeCounterState.toString());
        JSONObject appearanceSettings = backup.optJSONObject("appearance_settings");
        if (appearanceSettings != null) MilaTheme.importSettings(c, appearanceSettings);
        JSONObject appSettings = backup.optJSONObject("application_settings");
        if (appSettings != null) {
            e.putInt(CONFIG_ACTION_DELAY, clampConfig(appSettings.optInt("default_action_delay_ms", 250), 0, 60000));
            e.putInt(CONFIG_SWIPE_DURATION, clampConfig(appSettings.optInt("default_swipe_duration_ms", 400), 40, 60000));
            e.putInt(CONFIG_RANDOM_OFFSET, clampConfig(appSettings.optInt("default_random_offset_px", 0), 0, 300));
            e.putInt(CONFIG_POINT_SIZE, clampConfig(appSettings.optInt("point_size_dp", 4), 1, 20));
            e.putInt(CONFIG_TRAIL_OPACITY, clampConfig(appSettings.optInt("gesture_trail_opacity", 90), 10, 100));
            e.putBoolean(CONFIG_PANEL_TEXT, appSettings.optBoolean("show_panel_text", false));
            e.putBoolean(CONFIG_SHOW_DURATION, appSettings.optBoolean("show_duration", true));
            e.putBoolean(CONFIG_SHOW_REPEAT, appSettings.optBoolean("show_repeat", true));
            e.putBoolean(CONFIG_SHOW_PREVIEW, appSettings.optBoolean("show_preview", true));
            e.putBoolean(CONFIG_SHOW_PERFORMANCE, appSettings.optBoolean("show_performance", true));
            e.putBoolean(CONFIG_FAILURE_SCREENSHOT, appSettings.optBoolean("failure_screenshot_default", false));
            e.putInt(CONFIG_TASK_MAX_RUNTIME_SEC, clampConfig(appSettings.optInt("default_task_max_runtime_seconds", 0), 0, 86400));
            e.putInt(CONFIG_TASK_MAX_ACTIONS, clampConfig(appSettings.optInt("default_task_max_action_executions", 0), 0, 50000));
            e.putInt(CONFIG_REPEAT_CLICK_COUNT, clampConfig(appSettings.optInt("default_repeat_click_count", 3), 1, 999));
            e.putBoolean(CONFIG_RECORD_ACTIONS_ENABLED, appSettings.optBoolean("record_actions_enabled", true));
            e.putBoolean(CONFIG_RAW_TOUCH_RECORDING_ENABLED, appSettings.optBoolean("raw_touch_recording_enabled", true));
            String pauseMessage = appSettings.optString("pause_message", "Automation paused · tap Resume in Mila controls");
            if (pauseMessage.length() > 240) pauseMessage = pauseMessage.substring(0, 240);
            e.putString(CONFIG_PAUSE_MESSAGE, pauseMessage);
            e.putBoolean(CONFIG_ACTION_DELAY_ENABLED, appSettings.optBoolean("action_delay_enabled", true));
            e.putBoolean(CONFIG_BATCH_DURATION_EDIT_ENABLED, appSettings.optBoolean("batch_duration_edit_enabled", true));
            int randomMin = clampConfig(appSettings.optInt("default_random_wait_min_ms", 300), 0, 600000);
            int randomMax = Math.max(randomMin, clampConfig(appSettings.optInt("default_random_wait_max_ms", 1200), 0, 600000));
            e.putInt(CONFIG_RANDOM_WAIT_MIN_MS, randomMin);
            e.putInt(CONFIG_RANDOM_WAIT_MAX_MS, randomMax);
        }
        e.remove(LAST_MANUAL_TASK_ID);
        e.remove(DAILY_PERSISTENT_RESET_DATE);
        e.apply(); performAutoBackup(c);
    }

    static String expandVariables(Context c, String input) {
        if (input == null) return "";
        String out = input;
        JSONArray all = variables(c);
        for (int i = 0; i < all.length(); i++) {
            JSONObject item = all.optJSONObject(i);
            if (item == null) continue;
            String name = item.optString("name");
            if (!name.isEmpty()) out = out.replace("${" + name + "}", item.optString("value", ""));
        }
        out = out.replace("${now}", String.valueOf(System.currentTimeMillis()));
        out = out.replace("${date}", new java.text.SimpleDateFormat("yyyy-MM-dd", java.util.Locale.getDefault()).format(new java.util.Date()));
        java.util.Date nowDate = new java.util.Date();
        java.util.Calendar cal = java.util.Calendar.getInstance();
        out = out.replace("${time}", new java.text.SimpleDateFormat("HH:mm:ss", java.util.Locale.getDefault()).format(nowDate));
        out = out.replace("${weekday}", new java.text.SimpleDateFormat("EEEE", java.util.Locale.getDefault()).format(nowDate));
        out = out.replace("${hour}", String.valueOf(cal.get(java.util.Calendar.HOUR_OF_DAY)));
        out = out.replace("${minute}", String.valueOf(cal.get(java.util.Calendar.MINUTE)));
        out = out.replace("${day}", String.valueOf(cal.get(java.util.Calendar.DAY_OF_MONTH)));
        out = out.replace("${month}", String.valueOf(cal.get(java.util.Calendar.MONTH) + 1));
        out = out.replace("${year}", String.valueOf(cal.get(java.util.Calendar.YEAR)));
        out = out.replace("${device_model}", android.os.Build.MODEL == null ? "Android" : android.os.Build.MODEL);
        out = out.replace("${android_version}", String.valueOf(android.os.Build.VERSION.SDK_INT));
        String foregroundPackage = AutomationAccessibilityService.currentForegroundPackage();
        String foregroundClass = AutomationAccessibilityService.currentForegroundClass();
        out = out.replace("${screen_package}", foregroundPackage == null ? "" : foregroundPackage);
        out = out.replace("${current_app}", foregroundPackage == null ? "" : foregroundPackage);
        out = out.replace("${screen_class}", foregroundClass == null ? "" : foregroundClass);
        out = out.replace("${current_activity}", foregroundClass == null ? "" : foregroundClass);
        out = out.replace("${button_text}", AutomationAccessibilityService.currentButtonText());
        out = out.replace("${last_button_text}", AutomationAccessibilityService.currentButtonText());
        try {
            if (foregroundPackage != null && !foregroundPackage.isEmpty()) {
                android.content.pm.ApplicationInfo appInfo = c.getPackageManager().getApplicationInfo(foregroundPackage, 0);
                CharSequence appLabel = c.getPackageManager().getApplicationLabel(appInfo);
                out = out.replace("${current_app_name}", appLabel == null ? foregroundPackage : appLabel.toString());
            } else out = out.replace("${current_app_name}", "");
        } catch (Exception ignored) { out = out.replace("${current_app_name}", foregroundPackage == null ? "" : foregroundPackage); }
        android.util.DisplayMetrics metrics = c.getResources().getDisplayMetrics();
        out = out.replace("${screen_width}", String.valueOf(metrics.widthPixels));
        out = out.replace("${screen_height}", String.valueOf(metrics.heightPixels));
        out = out.replace("${screen_density}", String.valueOf(metrics.density));
        try {
            android.content.ClipboardManager clipboard = (android.content.ClipboardManager) c.getSystemService(Context.CLIPBOARD_SERVICE);
            String clip = clipboard != null && clipboard.hasPrimaryClip() && clipboard.getPrimaryClip().getItemCount() > 0
                    ? String.valueOf(clipboard.getPrimaryClip().getItemAt(0).coerceToText(c)) : "";
            out = out.replace("${clipboard}", clip);
        } catch (Exception ignored) { out = out.replace("${clipboard}", ""); }
        try {
            android.content.Intent battery = c.registerReceiver(null, new android.content.IntentFilter(android.content.Intent.ACTION_BATTERY_CHANGED));
            int level = battery == null ? -1 : battery.getIntExtra("level", -1);
            int scale = battery == null ? -1 : battery.getIntExtra("scale", -1);
            String percentage = level >= 0 && scale > 0 ? String.valueOf(Math.round(level * 100f / scale)) : "";
            out = out.replace("${battery_percent}", percentage);
        } catch (Exception ignored) { out = out.replace("${battery_percent}", ""); }
        return out;
    }

    static boolean autoBackupEnabled(Context c) { return prefs(c).getBoolean(AUTO_BACKUP, true); }

    static void setAutoBackupEnabled(Context c, boolean enabled) {
        prefs(c).edit().putBoolean(AUTO_BACKUP, enabled).apply();
        if (enabled) performAutoBackup(c);
    }

    static String autoBackupPath(Context c) { return new File(new File(c.getFilesDir(), "auto_backup"), "mila-auto-backup-latest.json").getAbsolutePath(); }

    static File latestAutoBackupFile(Context c) {
        File file = new File(autoBackupPath(c)); return file.isFile() && file.length() > 0 ? file : null;
    }

    static JSONObject readAutoBackup(Context c) throws Exception {
        File file = latestAutoBackupFile(c); if (file == null) throw new java.io.FileNotFoundException("No automatic backup exists");
        try (FileInputStream in = new FileInputStream(file); ByteArrayOutputStream out = new ByteArrayOutputStream()) {
            byte[] buffer = new byte[8192]; int n; while ((n = in.read(buffer)) != -1) out.write(buffer, 0, n);
            return new JSONObject(new String(out.toByteArray(), StandardCharsets.UTF_8));
        }
    }

    static void performAutoBackup(Context c) {
        if (!autoBackupEnabled(c)) return;
        File dir = new File(c.getFilesDir(), "auto_backup");
        if (!dir.exists() && !dir.mkdirs()) return;
        try {
            byte[] bytes = exportAll(c).toString(2).getBytes(StandardCharsets.UTF_8);
            writeBackupFile(new File(dir, "mila-auto-backup-latest.json"), bytes);
            String day = new SimpleDateFormat("yyyyMMdd", Locale.ROOT).format(new Date());
            File daily = new File(dir, "mila-auto-backup-" + day + ".json");
            if (!daily.exists()) writeBackupFile(daily, bytes);
            File[] snapshots = dir.listFiles((d, name) -> name.startsWith("mila-auto-backup-") && name.endsWith(".json") && !name.endsWith("latest.json"));
            if (snapshots != null && snapshots.length > 7) {
                Arrays.sort(snapshots, Comparator.comparingLong(File::lastModified).reversed());
                for (int i = 7; i < snapshots.length; i++) snapshots[i].delete();
            }
        } catch (Exception ignored) { }
    }

    private static void writeBackupFile(File file, byte[] bytes) throws Exception {
        File temp = new File(file.getParentFile(), file.getName() + ".tmp");
        try (FileOutputStream out = new FileOutputStream(temp)) { out.write(bytes); out.flush(); out.getFD().sync(); }
        if (file.exists() && !file.delete()) { temp.delete(); return; }
        if (!temp.renameTo(file)) { temp.delete(); throw new java.io.IOException("Could not finalize automatic backup"); }
    }

    private static SharedPreferences prefs(Context c) { return c.getSharedPreferences(PREFS, Context.MODE_PRIVATE); }
}
