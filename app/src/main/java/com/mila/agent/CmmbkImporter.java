package com.mila.agent;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.ByteArrayInputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.Collections;
import java.util.Comparator;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.security.MessageDigest;
import android.util.Base64;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;

/**
 * Bounded reader for the reference application's .cmmbk archive.
 * Original records are retained verbatim in reference_source; only action forms whose
 * semantics are sufficiently clear are converted into Mila actions. Imported tasks
 * are disabled until reviewed by the user.
 */
final class CmmbkImporter {
    private static final int MAX_ARCHIVE_BYTES = 32 * 1024 * 1024;
    private static final int MAX_ENTRY_BYTES = 12 * 1024 * 1024;
    private static final int MAX_TASKS = 200;
    private static final int MAX_ACTIONS = 10000;

    private CmmbkImporter() {}

    private static final int MAX_ARCHIVE_ASSET_BYTES = 8 * 1024 * 1024;
    private static final int MAX_SINGLE_ASSET_BYTES = 4 * 1024 * 1024;

    /**
     * Reads every task bundle in a CMmBK ZIP. The format is directory-scoped: a backup
     * can contain one or more task-key directories, each with its own JSON records,
     * opaque base_info and optional image_file assets. Shared action records are kept
     * in the same bundle and resolved by action key.
     */
    static JSONObject read(InputStream input) throws Exception {
        if (input == null) throw new IOException("No backup stream was provided");
        byte[] originalArchive = readBounded(input, MAX_ARCHIVE_BYTES);
        Map<String, Map<String, byte[]>> bundles = new LinkedHashMap<>();
        JSONArray archiveManifest = new JSONArray();
        JSONArray archiveAssets = new JSONArray();
        JSONArray archiveBundles = new JSONArray();
        int total = 0;
        int capturedAssetBytes = 0;
        try (ZipInputStream zip = new ZipInputStream(new ByteArrayInputStream(originalArchive))) {
            ZipEntry entry;
            while ((entry = zip.getNextEntry()) != null) {
                if (entry.isDirectory()) continue;
                String rawName = entry.getName().replace('\\', '/');
                String name = normalizeArchivePath(rawName);
                if (name.isEmpty()) throw new IOException("Backup contains an invalid file path");
                byte[] bytes = readBounded(zip, MAX_ENTRY_BYTES);
                total += bytes.length;
                if (total > MAX_ARCHIVE_BYTES) throw new IOException("The decompressed backup exceeds the import limit");

                String bundleId = archiveBundleId(name);
                String leaf = name.substring(name.lastIndexOf('/') + 1);
                archiveManifest.put(new JSONObject()
                        .put("bundle_id", bundleId).put("path", name)
                        .put("size", bytes.length).put("sha256", sha256(bytes)));

                if ("task_info.json".equals(leaf) || "action_info.json".equals(leaf)
                        || "folder_task_info.json".equals(leaf) || "variable_info.json".equals(leaf)
                        || "base_info.json".equals(leaf)) {
                    Map<String, byte[]> files = bundles.get(bundleId);
                    if (files == null) { files = new HashMap<>(); bundles.put(bundleId, files); }
                    // Prefer the first record if a malformed ZIP repeats the same path.
                    if (!files.containsKey(leaf)) files.put(leaf, bytes);
                } else if (name.contains("/image_file/") || name.startsWith("image_file/")) {
                    if (bytes.length <= MAX_SINGLE_ASSET_BYTES && capturedAssetBytes + bytes.length <= MAX_ARCHIVE_ASSET_BYTES) {
                        archiveAssets.put(new JSONObject()
                                .put("bundle_id", bundleId).put("source_path", name)
                                .put("size", bytes.length).put("sha256", sha256(bytes))
                                .put("content_base64", Base64.encodeToString(bytes, Base64.NO_WRAP)));
                        capturedAssetBytes += bytes.length;
                    }
                }
            }
        }
        if (bundles.isEmpty()) throw new IOException("This is not a recognized CMmBK task backup");

        JSONArray convertedTasks = new JSONArray();
        JSONArray importedTextGroups = new JSONArray();
        JSONArray warnings = new JSONArray();
        int sourceTaskCount = 0, sourceActionCount = 0, sourceFolderCount = 0, sourceVariableCount = 0;
        int convertedActions = 0, preservedUnsupported = 0, unresolvedReferences = 0;

        for (Map.Entry<String, Map<String, byte[]>> bundle : bundles.entrySet()) {
            String bundleId = bundle.getKey();
            Map<String, byte[]> files = bundle.getValue();
            if (!files.containsKey("task_info.json") || !files.containsKey("action_info.json")) {
                warnings.put("Bundle " + bundleId + " has no task_info.json or action_info.json and was not converted.");
                continue;
            }
            JSONArray sourceTasks = new JSONArray(new String(files.get("task_info.json"), java.nio.charset.StandardCharsets.UTF_8));
            JSONArray sourceActions = new JSONArray(new String(files.get("action_info.json"), java.nio.charset.StandardCharsets.UTF_8));
            JSONArray sourceFolders = parseArray(files.get("folder_task_info.json"));
            JSONArray sourceVariables = parseArray(files.get("variable_info.json"));
            if (sourceTasks.length() > MAX_TASKS || sourceActions.length() > MAX_ACTIONS)
                throw new IOException("Bundle " + bundleId + " contains more tasks or actions than Mila can safely import");

            sourceTaskCount += sourceTasks.length();
            sourceActionCount += sourceActions.length();
            if (sourceTaskCount > MAX_TASKS || sourceActionCount > MAX_ACTIONS)
                throw new IOException("The archive contains more than the safe total task/action import limit");
            sourceFolderCount += sourceFolders.length();
            sourceVariableCount += sourceVariables.length();
            JSONObject bundleInfo = new JSONObject().put("bundle_id", bundleId)
                    .put("task_count", sourceTasks.length()).put("action_count", sourceActions.length());
            for (String recordName : new String[] {"task_info.json", "action_info.json", "folder_task_info.json", "variable_info.json"}) {
                byte[] recordBytes = files.get(recordName);
                if (recordBytes != null) {
                    String recordKey = recordName.substring(0, recordName.length() - ".json".length());
                    bundleInfo.put(recordKey + "_base64", Base64.encodeToString(recordBytes, Base64.NO_WRAP));
                    bundleInfo.put(recordKey + "_sha256", sha256(recordBytes));
                }
            }
            byte[] baseInfo = files.get("base_info.json");
            if (baseInfo != null) {
                // This value is opaque/encrypted in the inspected backup. Preserve it without decoding.
                bundleInfo.put("base_info_base64", Base64.encodeToString(baseInfo, Base64.NO_WRAP));
                bundleInfo.put("base_info_sha256", sha256(baseInfo));
            }
            archiveBundles.put(bundleInfo);

            for (int i = 0; i < sourceTasks.length(); i++) {
                JSONObject sourceTask = sourceTasks.optJSONObject(i);
                if (sourceTask == null) continue;
                String sourceKey = sourceTask.optString("key", "").trim();
                if (sourceKey.isEmpty()) {
                    warnings.put("Task at index " + i + " in bundle " + bundleId + " has no source key and was not converted.");
                    continue;
                }
                ArrayList<JSONObject> taskActions = new ArrayList<>();
                for (int j = 0; j < sourceActions.length(); j++) {
                    JSONObject action = sourceActions.optJSONObject(j);
                    if (action != null && sourceKey.equals(action.optString("taskInfoKey"))) taskActions.add(action);
                }
                Collections.sort(taskActions, Comparator
                        .comparingInt((JSONObject o) -> o.optInt("index", Integer.MAX_VALUE))
                        .thenComparingLong(o -> o.optLong("order", 0L)));

                ImportContext context = new ImportContext(sourceKey, sourceActions, importedTextGroups, warnings);
                JSONArray steps = new JSONArray();
                for (JSONObject action : taskActions) {
                    JSONObject mapped = context.convertAction(action, 0, new HashSet<String>());
                    steps.put(mapped);
                }
                JSONObject task = new JSONObject()
                        .put("id", "cmmbk-" + safeId(bundleId) + "-" + sourceKey)
                        .put("name", sourceTask.optString("name", "Imported reference task"))
                        .put("enabled", false)
                        .put("external_run_enabled", false)
                        .put("repeat", 1)
                        .put("steps", steps)
                        .put("reference_format", "cmmbk")
                        .put("reference_bundle_id", bundleId)
                        .put("reference_task_key", sourceKey)
                        .put("reference_import_state", "review_required")
                        .put("reference_source_task", new JSONObject(sourceTask.toString()))
                        .put("reference_source_variables", sourceVariables)
                        .put("reference_source_folder_tasks", sourceFolders)
                        .put("reference_source_task_type", sourceTask.optString("type", ""))
                        .put("reference_source_sort_type", sourceTask.optString("sortType", ""))
                        .put("reference_stop_info", sourceTask.opt("stopInfo"))
                        .put("reference_schedule", new JSONObject()
                                .put("alarmMode", sourceTask.optString("alarmMode", ""))
                                .put("interval", sourceTask.optInt("interval", 0))
                                .put("startGap", sourceTask.optInt("startGap", 0))
                                .put("isFixedIntervalTaskEnable", sourceTask.optBoolean("isFixedIntervalTaskEnable", false)))
                        .put("reference_display", new JSONObject()
                                .put("displayDialogType", sourceTask.optString("displayDialogType", ""))
                                .put("isShowStatus", sourceTask.optBoolean("isShowStatus", false)))
                        .put("reference_imported_action_count", taskActions.size())
                        .put("reference_archive_manifest", archiveManifestForBundle(archiveManifest, bundleId));
                if (sourceTask.has("isTodayTask")) task.put("daily_required", sourceTask.optBoolean("isTodayTask", false));
                if (sourceTask.has("isTop")) task.put("reference_is_top", sourceTask.optBoolean("isTop", false));
                convertedTasks.put(task);
                unresolvedReferences += context.unresolvedReferences;
            }
        }
        if (convertedTasks.length() == 0) throw new IOException("The archive did not contain any valid CMmBK tasks");
        int[] actionTotals = new int[] {0, 0}; // converted, preserved unsupported
        for (int i = 0; i < convertedTasks.length(); i++) {
            JSONObject task = convertedTasks.optJSONObject(i);
            if (task != null) countActionTree(task.optJSONArray("steps"), actionTotals, 0);
        }
        convertedActions = actionTotals[0];
        preservedUnsupported = actionTotals[1];
        int uncapturedAssets = 0;
        for (int i = 0; i < archiveManifest.length(); i++) {
            JSONObject item = archiveManifest.optJSONObject(i);
            if (item != null && (item.optString("path").contains("/image_file/") || item.optString("path").startsWith("image_file/"))) {
                boolean found = false;
                for (int j = 0; j < archiveAssets.length(); j++) {
                    JSONObject asset = archiveAssets.optJSONObject(j);
                    if (asset != null && asset.optString("source_path").equals(item.optString("path"))) { found = true; break; }
                }
                if (!found) uncapturedAssets++;
            }
        }
        if (uncapturedAssets > 0) warnings.put(uncapturedAssets + " image-file asset(s) were inventoried but not embedded because the safe import asset limit was reached.");
        return new JSONObject()
                .put("format", "cmmbk-import-report")
                .put("archive_base64", Base64.encodeToString(originalArchive, Base64.NO_WRAP))
                .put("archive_size", originalArchive.length)
                .put("archive_sha256", sha256(originalArchive))
                .put("tasks", convertedTasks)
                .put("text_groups", importedTextGroups)
                .put("warnings", warnings)
                .put("archive_bundles", archiveBundles)
                .put("archive_manifest", archiveManifest)
                .put("archive_assets", archiveAssets)
                .put("source_counts", new JSONObject()
                        .put("bundles", bundles.size()).put("tasks", sourceTaskCount)
                        .put("actions", sourceActionCount).put("folders", sourceFolderCount).put("variables", sourceVariableCount))
                .put("conversion_counts", new JSONObject()
                        .put("converted_actions", convertedActions)
                        .put("preserved_unsupported_actions", preservedUnsupported)
                        .put("unresolved_references", unresolvedReferences)
                        .put("embedded_image_assets", archiveAssets.length())
                        .put("uncaptured_image_assets", uncapturedAssets));
    }

    private static String normalizeArchivePath(String path) throws IOException {
        if (path == null) return "";
        String value = path.trim();
        if (value.startsWith("/") || value.matches("^[A-Za-z]:.*")) throw new IOException("Absolute paths are not allowed in backups");
        String[] parts = value.split("/");
        ArrayList<String> clean = new ArrayList<>();
        for (String part : parts) {
            if (part.isEmpty() || ".".equals(part)) continue;
            if ("..".equals(part)) throw new IOException("Path traversal was found in the backup");
            clean.add(part);
        }
        StringBuilder normalized = new StringBuilder();
        for (String part : clean) {
            if (normalized.length() > 0) normalized.append('/');
            normalized.append(part);
        }
        return normalized.toString();
    }

    private static String archiveBundleId(String path) {
        if (path == null || path.isEmpty() || path.startsWith("image_file/")) return "root";
        int slash = path.indexOf('/');
        return slash < 0 ? "root" : safeId(path.substring(0, slash));
    }

    private static JSONArray archiveManifestForBundle(JSONArray manifest, String bundleId) {
        JSONArray result = new JSONArray();
        for (int i = 0; i < manifest.length(); i++) {
            JSONObject item = manifest.optJSONObject(i);
            if (item != null && bundleId.equals(item.optString("bundle_id", ""))) result.put(item);
        }
        return result;
    }

    private static String sha256(byte[] bytes) throws Exception {
        byte[] digest = MessageDigest.getInstance("SHA-256").digest(bytes);
        StringBuilder out = new StringBuilder(digest.length * 2);
        for (byte b : digest) out.append(String.format(java.util.Locale.ROOT, "%02x", b & 0xff));
        return out.toString();
    }

    private static byte[] readBounded(InputStream in, int max) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buffer = new byte[8192];
        int total = 0, n;
        while ((n = in.read(buffer)) != -1) {
            total += n;
            if (total > max) throw new IOException("A backup entry exceeds the import limit");
            out.write(buffer, 0, n);
        }
        return out.toByteArray();
    }

    private static JSONArray parseArray(byte[] bytes) throws JSONException {
        return bytes == null ? new JSONArray() : new JSONArray(new String(bytes, java.nio.charset.StandardCharsets.UTF_8));
    }

    private static final class ImportContext {
        final String taskKey;
        final JSONArray allActions;
        final JSONArray textGroups;
        final JSONArray warnings;
        final Map<String, JSONObject> byKey = new HashMap<>();
        final Map<String, List<JSONObject>> folderChildren = new HashMap<>();
        int unresolvedReferences;

        ImportContext(String taskKey, JSONArray actions, JSONArray groups, JSONArray warnings) {
            this.taskKey = taskKey; this.allActions = actions; this.textGroups = groups; this.warnings = warnings;
            for (int i = 0; i < actions.length(); i++) {
                JSONObject action = actions.optJSONObject(i);
                if (action == null) continue;
                String key = action.optString("key", "");
                if (!key.isEmpty()) byKey.put(key, action);
                String parentFolderKey = action.optString("folderKey", "");
                if (!parentFolderKey.isEmpty()) {
                    List<JSONObject> children = folderChildren.get(parentFolderKey);
                    if (children == null) { children = new ArrayList<>(); folderChildren.put(parentFolderKey, children); }
                    children.add(action);
                }
            }
            for (List<JSONObject> children : folderChildren.values()) {
                Collections.sort(children, Comparator.comparingLong(o -> o.optLong("order", 0L)));
            }
        }

        /**
         * Resolves a source jump only against the exact sibling sequence used by this importer:
         * top-level task actions use index/order ordering; folder children use their folder list.
         */
        private int resolveJumpTargetIndex(JSONObject source, String targetUuid, int explicitIndex) {
            String scopeTaskInfo = source.optString("taskInfoKey", taskKey);
            String scopeFolderKey = source.optString("folderKey", "");
            List<JSONObject> scopedActions = new ArrayList<>();
            if (!scopeFolderKey.isEmpty()) {
                List<JSONObject> folder = folderChildren.get(scopeFolderKey);
                if (folder != null) {
                    for (JSONObject candidate : folder) {
                        if (scopeTaskInfo.equals(candidate.optString("taskInfoKey", ""))
                                && scopeFolderKey.equals(candidate.optString("folderKey", ""))) {
                            scopedActions.add(candidate);
                        }
                    }
                }
            } else {
                for (int i = 0; i < allActions.length(); i++) {
                    JSONObject candidate = allActions.optJSONObject(i);
                    if (candidate == null) continue;
                    if (scopeTaskInfo.equals(candidate.optString("taskInfoKey", ""))
                            && candidate.optString("folderKey", "").isEmpty()) {
                        scopedActions.add(candidate);
                    }
                }
                Collections.sort(scopedActions, Comparator
                        .comparingInt((JSONObject o) -> o.optInt("index", Integer.MAX_VALUE))
                        .thenComparingLong(o -> o.optLong("order", 0L)));
            }
            List<ReferenceJumpPolicy.ActionRef> refs = new ArrayList<>();
            for (JSONObject candidate : scopedActions) {
                refs.add(new ReferenceJumpPolicy.ActionRef(
                        candidate.optString("uuid", ""), candidate.optInt("index", -1)));
            }
            return ReferenceJumpPolicy.resolveTargetIndex(refs, targetUuid, explicitIndex);
        }

        JSONObject convertAction(JSONObject source, int depth, Set<String> path) throws JSONException {
            if (depth > 8) return unsupported(source, "Nested source action depth exceeded Mila's safe import limit");
            String key = source.optString("key", "");
            if (!key.isEmpty() && path.contains(key)) return unsupported(source, "Circular source action reference");
            Set<String> nextPath = new HashSet<>(path);
            if (!key.isEmpty()) nextPath.add(key);
            String originalType = source.optString("type", "unknown");
            JSONObject step = baseStep(source);
            int sourceLoopCount = source.optInt("loopCount", 1);
            if (sourceLoopCount > 100) {
                JSONObject preserved = unsupported(source, "Per-action repeat count exceeds Mila's safe execution limit of 100");
                preserved.put("reference_loop_count", sourceLoopCount);
                return preserved;
            }
            if (sourceLoopCount > 1) step.put("repeat_count", sourceLoopCount);
            switch (originalType) {
                case "launchApp": {
                    JSONObject app = source.optJSONObject("appInfo");
                    String pkg = app == null ? "" : app.optString("packageName", "");
                    if (pkg.isEmpty()) return unsupported(source, "Launch-app action has no package name");
                    if (app.optBoolean("isRetry", false) || app.optBoolean("isLaunchTwinApp", false)
                            || app.optInt("appIndex", 0) != 0) {
                        JSONObject preserved = unsupported(source, "Launch retry/twin-app/index options are not reproduced by Mila's standard launch action");
                        preserved.put("reference_launch_options", new JSONObject(app.toString()));
                        return preserved;
                    }
                    step.put("type", "launch_app").put("target", pkg).put("package", pkg)
                            .put("reference_app_name", app.optString("appName", ""));
                    step.put("reference_launch_options", app);
                    return step;
                }
                case "checkActivity": {
                    JSONObject check = source.optJSONObject("checkActivityInfo");
                    String pkg = check == null ? "" : check.optString("packageName", "");
                    JSONArray classes = check == null ? null : check.optJSONArray("classNameInfos");
                    if (pkg.isEmpty() || (classes != null && classes.length() > 0))
                        return unsupported(source, "Activity match includes class-name rules that are not yet mapped losslessly");
                    step.put("type", "if_app").put("target", pkg).put("reference_app_name", check.optString("appName", ""));
                    attachRecognitionBranches(step, source.optJSONObject("recognizeInfo"), depth, nextPath);
                    return step;
                }
                case "buttonRecognize": {
                    JSONObject recognize = source.optJSONObject("recognizeInfo");
                    JSONArray buttons = recognize == null ? null : recognize.optJSONArray("orButtonInfoList");
                    JSONArray colors = recognize == null ? null : recognize.optJSONArray("orColorInfoList");
                    JSONArray images = recognize == null ? null : recognize.optJSONArray("orImageInfoList");
                    if (buttons == null || buttons.length() == 0 || (colors != null && colors.length() > 0)
                            || (images != null && images.length() > 0)) {
                        JSONObject preserved = unsupported(source, "Mixed color/image alternatives or an empty button list need the reference recognition engine");
                        preserved.put("reference_or_button_criteria", buttons == null ? JSONObject.NULL : new JSONArray(buttons.toString()));
                        preserved.put("reference_or_color_criteria", colors == null ? JSONObject.NULL : new JSONArray(colors.toString()));
                        preserved.put("reference_or_image_criteria", images == null ? JSONObject.NULL : new JSONArray(images.toString()));
                        attachRecognitionBranches(preserved, recognize, depth, nextPath);
                        return preserved;
                    }
                    JSONArray supportedCriteria = new JSONArray();
                    for (int i = 0; i < buttons.length(); i++) {
                        JSONObject button = buttons.optJSONObject(i);
                        if (button == null) return unsupported(source, "Recognition contains an empty button criterion");
                        String text = button.optString("text", "");
                        String desc = button.optString("desc", "");
                        String id = button.optString("id", "");
                        String className = button.optString("className", "");
                        String packageName = button.optString("packageName", "");
                        String rect = button.optString("rectFlatten", "");
                        String recognitionRect = button.optString("recognizeRectFlatten", "");
                        if (text.isEmpty() && desc.isEmpty() && id.isEmpty() && className.isEmpty() && rect.isEmpty())
                            return unsupported(source, "Recognition button has no usable text, description, resource ID, class or screen region");
                        boolean variableCriteria = button.optJSONObject("textVariableKeyInfo") != null
                                || button.optJSONObject("idVariableKeyInfo") != null
                                || button.optJSONObject("descVariableKeyInfo") != null;
                        String searchType = button.optString("searchType", "unset");
                        if (variableCriteria || !"unset".equals(searchType))
                            return unsupported(source, "Recognition uses variable-backed criteria or an unverified search mode");
                        if (!rect.isEmpty() && ReferenceButtonMatcher.parseRect(rect) == null)
                            return unsupported(source, "Recognition screen rectangle is malformed");
                        if (!recognitionRect.isEmpty() && ReferenceButtonMatcher.parseRect(recognitionRect) == null)
                            return unsupported(source, "Recognition search rectangle is malformed");
                        int clickIndex = button.optInt("clickIndex", 1);
                        if (clickIndex < 0 || clickIndex > 501)
                            return unsupported(source, "Recognition result index is outside Mila's safe range");
                        supportedCriteria.put(new JSONObject(button.toString()));
                    }
                    JSONObject first = supportedCriteria.optJSONObject(0);
                    String firstText = first == null ? "" : first.optString("text", "");
                    String firstDescription = first == null ? "" : first.optString("desc", "");
                    String firstId = first == null ? "" : first.optString("id", "");
                    step.put("type", "if_button");
                    if (!firstText.isEmpty()) step.put("target", firstText);
                    else if (!firstDescription.isEmpty()) step.put("target", firstDescription);
                    else if (!firstId.isEmpty()) step.put("target", firstId);
                    step.put("match_mode", first != null && first.optBoolean("isFullMatch", true) ? "exact" : "contains");
                    step.put("reference_or_button_criteria", supportedCriteria);
                    step.put("reference_device_info", source.opt("deviceInfo"));
                    attachRecognitionBranches(step, recognize, depth, nextPath);
                    return step;
                }
                case "click": {
                    String clickType = source.optString("clickType", "");
                    String mappedClickType = ReferenceClickTypeMapper.map(clickType);
                    if (mappedClickType == null || source.optBoolean("isRandomData", false)
                            || (source.has("clickOffsetInfo") && !source.isNull("clickOffsetInfo"))) {
                        JSONObject preserved = unsupported(source,
                                "Click uses an unknown type, random-data mode or anchored offset that has not been mapped");
                        preserved.put("reference_click_type", clickType);
                        preserved.put("reference_random_data", source.opt("isRandomData"));
                        preserved.put("reference_click_offset", source.opt("clickOffsetInfo"));
                        return preserved;
                    }
                    step.put("type", mappedClickType);
                    if (source.has("randomOffset") && !source.isNull("randomOffset"))
                        step.put("random_offset", clampInt(source.optInt("randomOffset", 0), 0, 300));
                    if (source.has("xp")) step.put("x_ratio", clampRatio(source.optDouble("xp", 0.5)));
                    if (source.has("yp")) step.put("y_ratio", clampRatio(source.optDouble("yp", 0.5)));
                    step.put("reference_coordinate_space", "normalized_to_source_screen");
                    step.put("reference_device_info", source.opt("deviceInfo"));
                    return step;
                }
                case "copyText": {
                    JSONObject groupInfo = source.optJSONObject("textGroupInfo");
                    if (groupInfo == null) return unsupported(source, "Text-copy action does not contain a text group");
                    String groupId = "cmmbk-text-" + safeId(source.optString("key", String.valueOf(source.optInt("id"))));
                    JSONArray items = new JSONArray();
                    JSONArray itemInfo = groupInfo.optJSONArray("textGroupItemInfoList");
                    if (itemInfo != null) for (int i = 0; i < itemInfo.length(); i++) {
                        JSONObject item = itemInfo.optJSONObject(i);
                        if (item != null && !item.optString("text", "").isEmpty()) items.put(item.optString("text"));
                    }
                    JSONArray legacyItems = groupInfo.optJSONArray("textList");
                    if (legacyItems != null) for (int i = 0; i < legacyItems.length(); i++) {
                        String value = legacyItems.optString(i, ""); if (!value.isEmpty()) items.put(value);
                    }
                    if (items.length() == 0) return unsupported(source, "Text group contains no recoverable text items");
                    boolean variableItems = false;
                    if (itemInfo != null) for (int i = 0; i < itemInfo.length(); i++) {
                        JSONObject item = itemInfo.optJSONObject(i);
                        if (item != null && !item.optString("variableKey", "").isEmpty()) variableItems = true;
                    }
                    String sourceTextAction = groupInfo.optString("textAction", "");
                    int inputViewIndex = groupInfo.has("inputViewIndex") && !groupInfo.isNull("inputViewIndex")
                            ? groupInfo.optInt("inputViewIndex", -1) : -1;
                    if (inputViewIndex < -1 || inputViewIndex > 500)
                        return unsupported(source, "Text group inputViewIndex is outside Mila's supported editable-field range");
                    boolean randomSelection = groupInfo.optBoolean("isRandom", false);
                    if (!ReferenceTextGroupPolicy.isSupported(items.length(), variableItems, sourceTextAction, randomSelection)) {
                        JSONObject preserved = unsupported(source, "Text group contains variable-backed, non-random multi-option, random clipboard, or unknown paste/copy behavior not reproduced losslessly");
                        preserved.put("reference_text_group", new JSONObject(groupInfo.toString()));
                        return preserved;
                    }
                    String groupName = "Imported · " + source.optString("desc", "Text group");
                    textGroups.put(new JSONObject().put("id", groupId).put("name", groupName).put("items", items)
                            .put("reference_source", new JSONObject(groupInfo.toString())));
                    String action = groupInfo.optString("textAction", "paste");
                    if ("copy".equalsIgnoreCase(action) || "clipboard".equalsIgnoreCase(action)) {
                        step.put("type", "set_clipboard").put("target", items.optString(0, ""));
                    } else {
                        step.put("type", "paste_text_group").put("target", groupId);
                        step.put("match_index", ReferenceTextGroupPolicy.selectionIndex(randomSelection));
                        if (inputViewIndex >= 0) step.put("input_view_index", inputViewIndex);
                    }
                    step.put("reference_text_group", new JSONObject(groupInfo.toString()));
                    return step;
                }
                case "stopTask": {
                    JSONObject stop = source.optJSONObject("stopTaskInfo");
                    if (stop == null || !"task".equals(stop.optString("type", "task")))
                        return unsupported(source, "Stop action has an unrecognized stop target");
                    step.put("type", "stop").put("message", "Stopped by imported reference action");
                    return step;
                }
                case "folder": {
                    JSONObject folder = source.optJSONObject("folderInfo");
                    if (folder == null) return unsupported(source, "Action-group marker has no folder metadata");
                    String folderKey = folder.optString("key", "");
                    List<JSONObject> children = folderChildren.get(folderKey);
                    JSONArray nested = new JSONArray();
                    if (children != null) for (JSONObject child : children) nested.put(convertAction(child, depth + 1, nextPath));
                    step.put("type", "microtask").put("target", folder.optString("title", "Imported action group"))
                            .put("microtask_steps", nested).put("reference_folder", new JSONObject(folder.toString()));
                    if (children == null || children.isEmpty()) step.put("reference_empty_group", true);
                    return step;
                }
                case "jump": {
                    JSONObject jump = source.optJSONObject("jumpInfo");
                    String uuid = jump == null ? "" : jump.optString("toUUID", "");
                    int explicitIndex = jump != null && jump.has("toIndex") && !jump.isNull("toIndex")
                            ? jump.optInt("toIndex", -1) : -1;
                    int resolvedIndex = resolveJumpTargetIndex(source, uuid, explicitIndex);
                    if (resolvedIndex >= 0) {
                        step.put("type", "jump").put("to_step", resolvedIndex)
                                .put("reference_jump_target_uuid", uuid)
                                .put("reference_jump_target_index", explicitIndex)
                                .put("reference_jump_scope_task_info", source.optString("taskInfoKey", taskKey))
                                .put("reference_jump_scope_folder_key", source.optString("folderKey", ""));
                        return step;
                    }
                    if (!uuid.isEmpty()) step.put("target_uuid", uuid);
                    if (explicitIndex >= 0) step.put("reference_jump_target_index", explicitIndex);
                    step.put("type", "reference_unsupported").put("enabled", false)
                            .put("reference_warning", "Reference jump destination is preserved because a unique target inside the same ordered task/folder sequence could not be proven");
                    warnings.put("jump: destination is empty, ambiguous, cross-sequence, or has non-contiguous sibling indices; preserved but disabled");
                    return step;
                }
                default:
                    return unsupported(source, "Reference action type is not mapped: " + originalType);
            }
        }

        private void attachRecognitionBranches(JSONObject step, JSONObject recognize, int depth, Set<String> path) throws JSONException {
            if (recognize == null) return;
            JSONObject success = recognize.optJSONObject("successResult");
            JSONObject failure = recognize.optJSONObject("failResult");
            JSONObject retry = recognize.optJSONObject("retryResult");
            JSONArray successActions = resolveResult(success, depth + 1, path);
            JSONArray failureActions = resolveResult(failure, depth + 1, path);
            JSONArray retryActions = resolveResult(retry, depth + 1, path);
            if (successActions.length() > 0) step.put("on_success_actions", successActions);
            if (failureActions.length() > 0) step.put("on_failure_actions", failureActions);
            if (retryActions.length() > 0) step.put("retry_actions", retryActions);
            JSONObject retryMeta = retry == null ? null : retry.optJSONObject("retry");
            if (retryMeta != null) {
                step.put("retry_count", Math.max(0, Math.min(20, retryMeta.optInt("count", 0))));
                if (retryMeta.optBoolean("isChecked", false)) step.put("on_fail", "retry");
            }
            step.put("reference_result_break_loop", (success != null && success.optBoolean("isBreakLoop", false))
                    || (failure != null && failure.optBoolean("isBreakLoop", false)));
        }

        private JSONArray resolveResult(JSONObject result, int depth, Set<String> path) throws JSONException {
            JSONArray out = new JSONArray();
            if (result == null) return out;
            String[] fields = {"clickResult", "folderResult", "jumpResult"};
            for (String field : fields) {
                JSONObject ref = result.optJSONObject(field);
                if (ref == null || !ref.optBoolean("isChecked", false)) continue;
                String actionKey = ref.optString("actionKey", "");
                JSONObject target = byKey.get(actionKey);
                if (target == null) {
                    unresolvedReferences++;
                    out.put(new JSONObject().put("type", "reference_unsupported").put("enabled", false)
                            .put("reference_action_key", actionKey).put("reference_warning", "Referenced follow-up record was not present in the archive"));
                } else out.put(convertAction(target, depth + 1, path));
            }
            return out;
        }

        private JSONObject baseStep(JSONObject source) throws JSONException {
            JSONObject step = new JSONObject()
                    .put("id", "ref-action-" + safeId(source.optString("key", String.valueOf(source.optInt("id")))))
                    .put("enabled", source.optBoolean("isEnable", true))
                    .put("delay_ms", 0)
                    .put("duration_ms", 100)
                    .put("reference_delay_raw", source.opt("delay"))
                    .put("reference_duration_raw", source.opt("duration"))
                    .put("reference_loop_count_raw", source.opt("loopCount"))
                    .put("reference_random_offset_raw", source.opt("randomOffset"))
                    .put("reference_type", source.optString("type", "unknown"))
                    .put("reference_key", source.optString("key", ""))
                    .put("reference_uuid", source.optString("uuid", ""))
                    .put("reference_index", source.optInt("index", -1))
                    .put("reference_source", new JSONObject(source.toString()))
                    .put("reference_device_info", source.opt("deviceInfo"));
            if (source.has("delay") && !source.isNull("delay"))
                step.put("delay_ms", clampInt(source.optInt("delay", 0), 0, 60000));
            if (source.has("duration") && !source.isNull("duration"))
                step.put("duration_ms", clampInt(source.optInt("duration", 100), 0, 600000));
            String desc = source.optString("desc", "");
            if (!desc.isEmpty()) step.put("description", desc);
            if (!source.optBoolean("isEnable", true)) step.put("enabled", false);
            return step;
        }

        private JSONObject unsupported(JSONObject source, String why) throws JSONException {
            JSONObject result;
            if (source.has("reference_source")) result = new JSONObject(source.toString());
            else result = baseStep(source);
            result.put("type", "reference_unsupported").put("enabled", false).put("reference_warning", why);
            warnings.put(source.optString("type", "unknown") + ": " + why);
            return result;
        }

    }

    private static void countActionTree(JSONArray steps, int[] totals, int depth) {
        if (steps == null || depth > 12) return;
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null) continue;
            if ("reference_unsupported".equals(step.optString("type", ""))) totals[1]++;
            else if (!step.optString("type", "").startsWith("__mila_")) totals[0]++;
            String[] nestedKeys = {"microtask_steps", "on_success_actions", "on_failure_actions", "retry_actions",
                    "on_task_success_actions", "on_task_failure_actions", "else_actions"};
            for (String key : nestedKeys) countActionTree(step.optJSONArray(key), totals, depth + 1);
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null) for (int j = 0; j < branches.length(); j++) {
                JSONObject branch = branches.optJSONObject(j);
                if (branch != null) countActionTree(branch.optJSONArray("actions"), totals, depth + 1);
            }
        }
    }

    private static String safeId(String value) {
        if (value == null || value.isEmpty()) return "unknown";
        return value.replaceAll("[^A-Za-z0-9_-]", "_");
    }
    private static int clampInt(int value, int min, int max) { return Math.max(min, Math.min(max, value)); }
    private static double clampRatio(double value) { return Math.max(0.0, Math.min(1.0, value)); }
}
