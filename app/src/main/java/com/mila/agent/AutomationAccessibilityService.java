package com.mila.agent;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.accessibilityservice.AccessibilityService.TakeScreenshotCallback;
import android.accessibilityservice.AccessibilityService.ScreenshotResult;
import android.content.BroadcastReceiver;
import android.content.ClipData;
import android.content.ClipboardManager;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Bitmap;
import android.graphics.ColorSpace;
import android.hardware.HardwareBuffer;
import android.graphics.Color;
import android.graphics.Path;
import android.graphics.Rect;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.os.PowerManager;
import android.os.SystemClock;
import android.app.KeyguardManager;
import android.provider.AlarmClock;
import android.view.View;
import android.view.WindowManager;
import android.view.Display;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.io.ByteArrayOutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Calendar;
import java.util.ArrayList;
import java.util.Locale;
import java.util.List;
import java.util.HashMap;
import java.util.Map;
import java.util.Random;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Automation runner. Runs only user-authored steps through Android's Accessibility API. */
public class AutomationAccessibilityService extends AccessibilityService {
    private static volatile boolean serviceConnected;

    public static boolean isServiceConnected() {
        return serviceConnected;
    }
    static final String ACTION_RUN_TASK = "com.mila.agent.RUN_TASK";
    static final String ACTION_EXECUTE_SINGLE_STEP = "com.mila.agent.EXECUTE_SINGLE_STEP";
    static final String ACTION_CANCEL_SINGLE_STEP = "com.mila.agent.CANCEL_SINGLE_STEP";
    static final String ACTION_SINGLE_STEP_RESULT = "com.mila.agent.SINGLE_STEP_RESULT";
    static final String ACTION_EVALUATE_SINGLE_BRANCH = "com.mila.agent.EVALUATE_SINGLE_BRANCH";
    static final String ACTION_SINGLE_BRANCH_RESULT = "com.mila.agent.SINGLE_BRANCH_RESULT";
    static final String ACTION_UPDATE_DART_RUN_STATE = "com.mila.agent.UPDATE_DART_RUN_STATE";
    static final String ACTION_FLOATING_CONTROL = "com.mila.agent.FLOATING_CONTROL";
    static final String ACTION_STOP = "com.mila.agent.STOP_TASK";
    static final String ACTION_RESUME = "com.mila.agent.RESUME_TASK";
    static final String ACTION_RECORD_START = "com.mila.agent.RECORD_START";
    static final String ACTION_RECORD_STOP = "com.mila.agent.RECORD_STOP";
    static final String ACTION_TOGGLE_OVERLAY = "com.mila.agent.TOGGLE_OVERLAY";
    static final String ACTION_REFRESH_OVERLAY = "com.mila.agent.REFRESH_OVERLAY";
    static final String ACTION_PICK_NODE = "com.mila.agent.PICK_ACCESSIBILITY_NODE";
    static final String ACTION_NODE_PICKED = "com.mila.agent.ACCESSIBILITY_NODE_PICKED";
    static final String ACTION_PICK_AREA = "com.mila.agent.PICK_SCREEN_AREA";
    static final String ACTION_AREA_PICKED = "com.mila.agent.SCREEN_AREA_PICKED";
    static final String ACTION_PICK_POINT = "com.mila.agent.PICK_SCREEN_POINT";
    static final String ACTION_POINT_PICKED = "com.mila.agent.SCREEN_POINT_PICKED";
    static final String ACTION_IMAGE_PICKED = "com.mila.agent.SCREEN_IMAGE_PICKED";
    static final String ACTION_TEXT_PICKED = "com.mila.agent.SCREEN_TEXT_PICKED";
    static final String ACTION_COLOR_PICKED = "com.mila.agent.SCREEN_COLOR_PICKED";
    static final String ACTION_PICK_FAILED = "com.mila.agent.SCREEN_PICK_FAILED";
    static final String ACTION_OPEN_LAUNCH_APP_PICKER = "com.mila.agent.OPEN_LAUNCH_APP_PICKER";
    static final String EXTRA_PICK_INPUT_ONLY = "pick_input_only";
    static final String ACTION_INPUT_RESULT = "com.mila.agent.INPUT_RESULT";
    static final String ACTION_NOTIFICATION_EVENT = "com.mila.agent.NOTIFICATION_EVENT";
    static final String EXTRA_NOTIFICATION_PACKAGE = "notification_package";
    static final String EXTRA_NOTIFICATION_TITLE = "notification_title";
    static final String EXTRA_NOTIFICATION_BODY = "notification_body";
    static final String EXTRA_INPUT_VARIABLE = "input_variable";
    static final String EXTRA_INPUT_VALUE = "input_value";
    static final String EXTRA_TASK = "task_json";

    /** UI/lifecycle callbacks must survive stopping an automation. */
    private final Handler handler = new Handler(Looper.getMainLooper());
    /** All per-run callbacks use a separate queue so Stop cannot cancel picker/overlay/service UI work. */
    private final Handler executionHandler = new Handler(Looper.getMainLooper());
    /** Exactly one scheduled transition may advance the runner at a time. */
    private Runnable scheduledRunnerAdvance;
    /** Continuation held when Pause arrives during a timed action between safe boundaries. */
    private Runnable pausedActionContinuation;
    /** True while Android, a worker, or a timed wait still owns the current action. */
    private boolean asyncOperationPending;
    /** True only while Dart owns task sequencing and Android executes one primitive action. */
    private boolean singleActionMode;
    private boolean singleActionSucceeded;
    private String singleActionRequestId = "";
    private boolean dartRunInProgress;
    private boolean dartRunPaused;
    private String dartTaskId = "";
    private String dartTaskName = "";
    private String dartCurrentStep = "";
    private int dartCompletedActions;
    private int dartFailedActions;
    private int dartRetryCount;
    private long dartElapsedMs;
    private final Random random = new Random();
    private static final class LoopFrame { final int startIndex, bodyStart, total; final String variableName; int endIndex, remaining, iteration=1; LoopFrame(int start, int end, int count, String variable) { startIndex=start; endIndex=end; bodyStart=start+1; remaining=count; total=count; variableName=variable; } }
    private final ArrayList<LoopFrame> loopFrames = new ArrayList<>();
    private final ArrayList<Integer> subtaskEndIndices = new ArrayList<>();
    private int executionSteps;
    private int actionExecutions;
    private int maxActionExecutions;
    private long maxRuntimeMs;
    private Runnable maxRuntimeStopRunnable;
    private long runGeneration;
    private int subtaskInsertions;
    private long taskStartedAt;
    private long taskStartedElapsedAtMs;
    private long recordingStartedElapsedAtMs;
    private Runnable overlayStatusUpdater;
    private static volatile long activeRunStartedElapsedAtMs;
    private JSONArray executedActionDetails = new JSONArray();
    private long actionTraceSequence;
    private JSONObject activeActionTraceStep;
    private final ExecutorService recognitionExecutor = Executors.newSingleThreadExecutor();
    private final ExecutorService networkExecutor = Executors.newSingleThreadExecutor();
    private BroadcastReceiver commands;
    private JSONArray runningSteps;
    private JSONArray recordedSteps = new JSONArray();
    private int recordedInputCounter;
    private String lastRecordedInputKey = "";
    private String lastRecordedPackage = "";
    private boolean inputRecordedForFocus;
    private String promptReturnPackage = "";
    private String runningName = "Automation";
    private String runningId = "";
    private static volatile String lastForegroundPackage = "";
    private static volatile String lastForegroundClass = "";
    private static volatile String lastButtonText = "";
    static String currentForegroundPackage() { return lastForegroundPackage; }
    static String currentForegroundClass() { return lastForegroundClass; }
    static String currentButtonText() { return lastButtonText == null ? "" : lastButtonText; }
    static long activeRunElapsedMs() { long started = activeRunStartedElapsedAtMs; return started > 0L ? Math.max(0L, SystemClock.elapsedRealtime() - started) : 0L; }
    private int stepIndex;
    private int remainingRuns;
    private final Map<String, Integer> retryAttemptsByStep = new HashMap<>();
    private long runtimeStepIdSequence;
    private boolean stopped = true;
    private boolean paused;
    private boolean recording;
    private boolean rawTouchRecording;
    private boolean rawRecordingPaused;
    private boolean rawRecordingHasEditableFocus;
    private RawTouchCaptureOverlay rawTouchOverlay;
    private MilaFlutterOverlayHost flutterSelectionOverlayHost;
    private MilaFlutterOverlayHost flutterRecordingOverlayHost;
    private boolean selectingNodeMode;
    private boolean selectingInputOnly;
    private Runnable nodePickTimeout;
    private Intent pendingNodePickResult;
    private boolean selectionDetailsPending;
    private Bitmap pendingSelectionFrame;
    private String pendingAreaPurpose = "area";
    private String pendingAreaTitle = "Select screen area";
    private String pendingPointPurpose = "point";
    private long lastAppTriggerAt;
    private long waitTextStartedAt;
    private int waitTextStep = -1;
    private int waitAppStep = -1;
    private long waitAppStartedAt;
    private int waitNotificationStep = -1;
    private long waitNotificationStartedAt;
    private long waitNotificationStartedElapsedAt;
    private int waitUnlockStep = -1;
    private long waitUnlockStartedAt;
    private String lastNotificationPackage = "";
    private String lastNotificationTitle = "";
    private String lastNotificationBody = "";
    private long lastNotificationAt;
    private JSONObject pendingUserStep;
    private int pendingUserDelay;
    private JSONArray variablesBeforeRun;
    private boolean retainVariables = true;
    private boolean resetTemporaryVariables;
    private boolean notifyResult = true;
    private boolean stopAfterSuccess;
    private boolean repeatUntilStopped;
    private int recognitionRepeatStep = -1;
    private int recognitionRepeatAttempts;
    private boolean recognitionRepeatAnyMatched;
    private boolean recognitionRepeatEveryMatched = true;
    private long recognitionRepeatStartedAt;
    private String successCheckVariable = "";
    private String successCheckType = "variable";
    private String successCheckOperator = "equals";
    private String successCheckValue = "true";
    private JSONArray dailyTaskMembers = new JSONArray();
    private JSONArray taskSuccessActions = new JSONArray();
    private JSONArray taskFailureActions = new JSONArray();
    private boolean taskEndActionsInserted;
    private WindowManager windowManager;
    private View overlay;
    private MilaFlutterOverlayHost flutterOverlayHost;
    private MilaFlutterOverlayHost flutterClockOverlayHost;
    private boolean overlayExpanded;
    private WindowManager.LayoutParams overlayParams;
    private boolean overlayDragLocked;
    private MilaFlutterOverlayHost flutterGestureTrailOverlayHost;
    private MilaFlutterOverlayHost flutterNoticeOverlayHost;
    private final ArrayList<Map<String, Object>> gestureTrailLines = new ArrayList<>();
    private Runnable hideTrailRunnable;
    private Runnable hideNoticeRunnable;
    private long noticeSequence;

    @Override public void onServiceConnected() {
        super.onServiceConnected();
        serviceConnected = true;
        android.util.Log.i("MilaAccessibility", "MILA_ACCESSIBILITY_CONNECTED");
        windowManager = (WindowManager) getSystemService(WINDOW_SERVICE);
        overlayDragLocked = MilaTheme.panelDragLocked(this);
        IntentFilter filter = new IntentFilter();
        filter.addAction(ACTION_RUN_TASK); filter.addAction(ACTION_EXECUTE_SINGLE_STEP);
        filter.addAction(ACTION_CANCEL_SINGLE_STEP); filter.addAction(ACTION_EVALUATE_SINGLE_BRANCH);
        filter.addAction(ACTION_UPDATE_DART_RUN_STATE);
        filter.addAction(ACTION_STOP); filter.addAction(ACTION_RESUME);
        filter.addAction(ACTION_RECORD_START); filter.addAction(ACTION_RECORD_STOP); filter.addAction(ACTION_TOGGLE_OVERLAY); filter.addAction(ACTION_REFRESH_OVERLAY); filter.addAction(ACTION_PICK_NODE); filter.addAction(ACTION_PICK_AREA); filter.addAction(ACTION_PICK_POINT); filter.addAction(ACTION_OPEN_LAUNCH_APP_PICKER); filter.addAction(ACTION_INPUT_RESULT); filter.addAction(ACTION_NOTIFICATION_EVENT);
        commands = new BroadcastReceiver() {
            @Override public void onReceive(Context context, Intent intent) {
                String action = intent.getAction();
                if (ACTION_RUN_TASK.equals(action)) {
                    try { startTask(new JSONObject(intent.getStringExtra(EXTRA_TASK))); }
                    catch (Exception ex) { toast("Mila could not read this automation"); }
                } else if (ACTION_EXECUTE_SINGLE_STEP.equals(action)) {
                    try {
                        JSONObject task = new JSONObject(intent.getStringExtra("single_task_json"));
                        JSONObject step = new JSONObject(intent.getStringExtra("single_step_json"));
                        startSingleStep(task, step, intent.getStringExtra("request_id"));
                    } catch (Exception ex) {
                        sendSingleStepResult(intent.getStringExtra("request_id"), false,
                                "Mila could not prepare this action");
                    }
                } else if (ACTION_CANCEL_SINGLE_STEP.equals(action)) {
                    if (singleActionMode) stopTask("Stopped by user", "stopped");
                } else if (ACTION_UPDATE_DART_RUN_STATE.equals(action)) {
                    dartRunInProgress = intent.getBooleanExtra("running", false);
                    dartRunPaused = intent.getBooleanExtra("paused", false);
                    dartTaskId = intent.getStringExtra("task_id") == null ? "" : intent.getStringExtra("task_id");
                    dartTaskName = intent.getStringExtra("task_name") == null ? "" : intent.getStringExtra("task_name");
                    dartCurrentStep = intent.getStringExtra("current_step") == null ? "" : intent.getStringExtra("current_step");
                    dartCompletedActions = intent.getIntExtra("completed_actions", 0);
                    dartFailedActions = intent.getIntExtra("failed_actions", 0);
                    dartRetryCount = intent.getIntExtra("retry_count", 0);
                    dartElapsedMs = intent.getLongExtra("elapsed_ms", 0L);
                    updateExpandedOverlayControls();
                } else if (ACTION_EVALUATE_SINGLE_BRANCH.equals(action)) {
                    try {
                        JSONObject branch = new JSONObject(intent.getStringExtra("branch_json"));
                        boolean matched = evaluateConditionalBranch(branch);
                        Intent response = new Intent(ACTION_SINGLE_BRANCH_RESULT).setPackage(getPackageName())
                                .putExtra("request_id", intent.getStringExtra("request_id"))
                                .putExtra("matched", matched);
                        sendBroadcast(response);
                    } catch (Exception ex) {
                        Intent response = new Intent(ACTION_SINGLE_BRANCH_RESULT).setPackage(getPackageName())
                                .putExtra("request_id", intent.getStringExtra("request_id"))
                                .putExtra("matched", false)
                                .putExtra("message", "Could not check this condition");
                        sendBroadcast(response);
                    }
                } else if (ACTION_STOP.equals(action)) stopTask("Stopped by user", "stopped");
                else if (ACTION_RESUME.equals(action)) resumeTask();
                else if (ACTION_RECORD_START.equals(action)) startRecording();
                else if (ACTION_RECORD_STOP.equals(action)) stopRecording();
                else if (ACTION_TOGGLE_OVERLAY.equals(action)) toggleOverlay();
                else if (ACTION_PICK_NODE.equals(action)) {
                    beginNodePickMode(intent.getBooleanExtra(EXTRA_PICK_INPUT_ONLY, false));
                }
                else if (ACTION_PICK_AREA.equals(action)) {
                    android.util.Log.i("MilaAccessibility", "MILA_PICK_AREA_COMMAND_RECEIVED");
                    beginAreaPickMode(intent.getStringExtra("area_title"), intent.getStringExtra("area_purpose"));
                }
                else if (ACTION_PICK_POINT.equals(action)) {
                    beginScreenPointPickMode(intent.getStringExtra("point_purpose"));
                }
                else if (ACTION_OPEN_LAUNCH_APP_PICKER.equals(action)) {
                    showLaunchAppPicker();
                }
                else if (ACTION_REFRESH_OVERLAY.equals(action)) {
                    overlayDragLocked = MilaTheme.panelDragLocked(AutomationAccessibilityService.this);
                    boolean wasVisible = isFloatingOverlayShown();
                    boolean wasExpanded = overlayExpanded;
                    if (wasVisible) {
                        removeOverlay();
                        if (wasExpanded) expandOverlay(); else showOverlay();
                    }
                }
                else if (ACTION_INPUT_RESULT.equals(action)) {
                    String name = intent.getStringExtra(EXTRA_INPUT_VARIABLE);
                    String value = intent.getStringExtra(EXTRA_INPUT_VALUE);
                    if (name != null && !name.trim().isEmpty()) TaskStore.setVariable(AutomationAccessibilityService.this, name, value == null ? "" : value, "string");
                    if (paused) {
                        paused = false;
                        if (pendingUserStep != null) {
                            JSONObject done = pendingUserStep; int wait = pendingUserDelay; pendingUserStep = null;
                            String returnPackage = promptReturnPackage; promptReturnPackage = "";
                            resumeAfterPrompt(done, wait, returnPackage);
                        } else runNextStep();
                    }
                }
            }
        };
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(commands, filter, Context.RECEIVER_NOT_EXPORTED);
        else registerReceiver(commands, filter);
        handler.postDelayed(() -> TaskScheduler.runPendingAfterUnlock(this), 700L);
    }

    @Override public void onAccessibilityEvent(AccessibilityEvent event) {
        if (event == null) return;
        int type = event.getEventType();
        AccessibilityNodeInfo source = event.getSource();
        captureButtonText(event, source);
        if (selectingNodeMode && capturePickedNode(event, source, type)) return;
        if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED) {
            String pkg = event.getPackageName() == null ? "" : event.getPackageName().toString();
            // Ignore IME and transient system windows. Keep the last real foreground app stable.
            boolean launchableApp = false;
            try { launchableApp = !pkg.isEmpty() && getPackageManager().getLaunchIntentForPackage(pkg) != null; }
            catch (Exception ignored) { }
            if (launchableApp || pkg.equals(getPackageName())) {
                if (rawTouchRecording) {
                    rawRecordingHasEditableFocus = pkg.equals(getPackageName());
                    refreshRawTouchCaptureAvailability();
                    if (launchableApp && !pkg.equals(getPackageName()) && !isFloatingOverlayShown()) showOverlay();
                }
                CharSequence cls = event.getClassName();
                lastForegroundPackage = pkg;
                lastForegroundClass = cls == null ? "" : cls.toString();
                if (launchableApp) triggerAppTask(pkg);
                if (recording && launchableApp && !pkg.equals(getPackageName())) {
                    try {
                        if (!pkg.equals(lastRecordedPackage)) {
                            recordedSteps.put(new JSONObject().put("type", "launch_app").put("target", pkg).put("delay_ms", 500));
                            lastRecordedPackage = pkg;
                        }
                    } catch (Exception ignored) { }
                }
            }
        }
        if (!recording) return;
        if (source == null) return;
        Rect bounds = new Rect(); source.getBoundsInScreen(bounds);
        boolean hasBounds = bounds.width() > 0 && bounds.height() > 0;
        String nodeKey = safeViewId(source);
        if (nodeKey.isEmpty()) {
            CharSequence cls = source.getClassName();
            nodeKey = (cls == null ? "node" : cls.toString()) + ":" + bounds.left + ":" + bounds.top + ":" + bounds.right + ":" + bounds.bottom;
        }
        try {
            if (type == AccessibilityEvent.TYPE_VIEW_FOCUSED && source.isEditable()) {
                if (!nodeKey.equals(lastRecordedInputKey)) { lastRecordedInputKey = nodeKey; inputRecordedForFocus = false; }
                if (rawTouchRecording) { rawRecordingHasEditableFocus = true; refreshRawTouchCaptureAvailability(); }
                return;
            }
            if (rawTouchRecording && (type == AccessibilityEvent.TYPE_VIEW_CLICKED
                    || type == AccessibilityEvent.TYPE_VIEW_LONG_CLICKED
                    || type == AccessibilityEvent.TYPE_VIEW_SCROLLED)) {
                if (type == AccessibilityEvent.TYPE_VIEW_CLICKED && !source.isEditable()) {
                    boolean wasTyping = rawRecordingHasEditableFocus;
                    rawRecordingHasEditableFocus = false;
                    refreshRawTouchCaptureAvailability();
                    if (wasTyping && hasBounds && !source.isPassword()) {
                        String label = nodeLabel(source);
                        recordedSteps.put(new JSONObject().put("type", label.isEmpty() ? "tap" : "tap_button")
                                .put("x", bounds.centerX()).put("y", bounds.centerY())
                                .put("target", label).put("view_id", safeViewId(source)).put("delay_ms", 180)
                                .put("record_fallback", true).put("source_package", lastForegroundPackage));
                    }
                }
                return;
            }
            if (type == AccessibilityEvent.TYPE_VIEW_CLICKED && hasBounds && !source.isPassword()) {
                String label = nodeLabel(source);
                JSONObject step = new JSONObject().put("type", label.isEmpty() ? "tap" : "tap_button")
                        .put("x", bounds.centerX()).put("y", bounds.centerY())
                        .put("target", label).put("view_id", safeViewId(source)).put("delay_ms", 180)
                        .put("record_fallback", true).put("source_package", lastForegroundPackage);
                recordedSteps.put(step);
            } else if (type == AccessibilityEvent.TYPE_VIEW_LONG_CLICKED && hasBounds && !source.isPassword()) {
                recordedSteps.put(new JSONObject().put("type", "long_press")
                        .put("x", bounds.centerX()).put("y", bounds.centerY())
                        .put("duration_ms", 700).put("delay_ms", 220)
                        .put("source_package", lastForegroundPackage));
            } else if (type == AccessibilityEvent.TYPE_VIEW_SCROLLED && hasBounds) {
                int dx = Build.VERSION.SDK_INT >= 28 ? event.getScrollDeltaX() : event.getScrollX();
                int dy = Build.VERSION.SDK_INT >= 28 ? event.getScrollDeltaY() : event.getScrollY();
                boolean vertical = Math.abs(dy) >= Math.abs(dx);
                int direction = (vertical ? dy : dx) >= 0 ? 1 : -1;
                JSONObject swipe = new JSONObject().put("type", "swipe").put("delay_ms", 220).put("duration_ms", 360)
                        .put("source_package", lastForegroundPackage);
                if (vertical) swipe.put("x", bounds.centerX()).put("y", bounds.centerY() + 90 * direction)
                        .put("x2", bounds.centerX()).put("y2", bounds.centerY() - 90 * direction);
                else swipe.put("x", bounds.centerX() + 90 * direction).put("y", bounds.centerY())
                        .put("x2", bounds.centerX() - 90 * direction).put("y2", bounds.centerY());
                recordedSteps.put(swipe);
            } else if (type == AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED && source.isEditable()) {
                // Never save typed text or password contents into a recording. Prompt for replacement text on replay.
                if (rawTouchRecording) { rawRecordingHasEditableFocus = true; refreshRawTouchCaptureAvailability(); }
                if (source.isPassword()) return;
                if (!nodeKey.equals(lastRecordedInputKey)) { lastRecordedInputKey = nodeKey; inputRecordedForFocus = false; }
                if (!inputRecordedForFocus) {
                    inputRecordedForFocus = true;
                    String variable = "recorded_input_" + (++recordedInputCounter);
                    recordedSteps.put(new JSONObject().put("type", "wait_input")
                            .put("target", "Enter text for the recorded field").put("var_name", variable).put("delay_ms", 120));
                    recordedSteps.put(new JSONObject().put("type", "set_text")
                            .put("target", "${" + variable + "}").put("delay_ms", 220));
                }
            }
        } catch (Exception ignored) { }
    }

    private void ensureFlutterSelectionOverlayHost() {
        if (flutterSelectionOverlayHost != null) return;
        flutterSelectionOverlayHost = new MilaFlutterOverlayHost(this,
                (action, arguments) -> handleFlutterSelectionAction(action, arguments));
    }

    private void dismissFlutterSelectionOverlay() {
        if (flutterSelectionOverlayHost != null) {
            flutterSelectionOverlayHost.destroy();
            flutterSelectionOverlayHost = null;
        }
    }


    private interface SelectionFrameCallback {
        void onCaptured(Bitmap frame);
    }

    private void clearPendingSelectionFrame() {
        Bitmap previous = pendingSelectionFrame;
        pendingSelectionFrame = null;
        if (previous != null && !previous.isRecycled()) previous.recycle();
    }

    /**
     * API 30+ AccessibilityService screenshot. The selection overlay is displayed only
     * after this callback, so the captured frame contains the target app, not Mila UI.
     * A previously approved frame is a fallback when Android refuses the screenshot.
     */
    private void captureSelectionFrame(SelectionFrameCallback callback) {
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                takeScreenshot(Display.DEFAULT_DISPLAY, getMainExecutor(), new TakeScreenshotCallback() {
                    @Override public void onSuccess(ScreenshotResult result) {
                        callback.onCaptured(copyScreenshot(result));
                    }
                    @Override public void onFailure(int errorCode) {
                        callback.onCaptured(ScreenRecognition.frameCopy());
                    }
                });
                return;
            } catch (Exception ignored) { }
        }
        callback.onCaptured(ScreenRecognition.frameCopy());
    }

    private Bitmap copyScreenshot(ScreenshotResult result) {
        if (result == null) return null;
        HardwareBuffer buffer = null;
        Bitmap hardwareBitmap = null;
        try {
            buffer = result.getHardwareBuffer();
            ColorSpace colorSpace = result.getColorSpace();
            hardwareBitmap = Bitmap.wrapHardwareBuffer(buffer, colorSpace);
            if (hardwareBitmap == null) return ScreenRecognition.frameCopy();
            return hardwareBitmap.copy(Bitmap.Config.ARGB_8888, false);
        } catch (Exception ignored) {
            return ScreenRecognition.frameCopy();
        } finally {
            if (hardwareBitmap != null && !hardwareBitmap.isRecycled()) hardwareBitmap.recycle();
            if (buffer != null) buffer.close();
        }
    }

    private void sendPickUnavailable(String purpose, String message) {
        sendBroadcast(new Intent(ACTION_PICK_FAILED).setPackage(getPackageName())
                .putExtra("purpose", purpose == null ? "selection" : purpose)
                .putExtra("message", message == null ? "Selection is unavailable on this screen" : message));
    }

    private void showAreaPickSurface() {
        ensureFlutterSelectionOverlayHost();
        Map<String, Object> state = new HashMap<>();
        state.put("title", pendingAreaTitle);
        MilaTheme.Palette palette = MilaTheme.load(this);
        state.put("accent", palette.accent);
        state.put("panel", palette.panel);
        state.put("panelInk", palette.panelInk);
        try {
            flutterSelectionOverlayHost.show("areaPicker", state, -1, -1, 0, 0);
            android.util.Log.i("MilaAccessibility", "MILA_AREA_PICKER_SHOWN");
        } catch (Exception failure) {
            clearPendingSelectionFrame();
            dismissFlutterSelectionOverlay();
            toast("Could not open the Flutter area selector");
        }
    }

    private void beginNodePickMode(boolean inputOnly) {
        clearNodePickMode();
        selectingNodeMode = true;
        selectingInputOnly = inputOnly;
        selectionDetailsPending = false;
        ensureFlutterSelectionOverlayHost();
        Map<String, Object> state = new HashMap<>();
        state.put("inputOnly", inputOnly);
        state.put("secondsRemaining", 60);
        state.put("accent", MilaTheme.load(this).accent);
        state.put("panel", MilaTheme.load(this).panel);
        state.put("panelInk", MilaTheme.load(this).panelInk);
        try {
            flutterSelectionOverlayHost.show("nodePicker", state, 360, 72,
                    MilaTheme.panelX(this), MilaTheme.panelY(this));
        } catch (Exception failure) {
            clearNodePickMode();
            toast("Could not open the Flutter control picker");
            return;
        }
        nodePickTimeout = () -> {
            if (selectingNodeMode && !selectionDetailsPending) {
                clearNodePickMode();
                toast("Screen picker expired · return to Mila and try again");
            }
        };
        handler.postDelayed(nodePickTimeout, 60_000L);
    }

    private void beginScreenPointPickMode() {
        beginScreenPointPickMode("point");
    }

    private void beginScreenPointPickMode(String purpose) {
        pendingPointPurpose = purpose == null || purpose.trim().isEmpty() ? "point" : purpose;
        clearPendingSelectionFrame();
        dismissFlutterSelectionOverlay();
        if (!"color".equals(pendingPointPurpose)) {
            showScreenPointPickSurface();
            return;
        }
        captureSelectionFrame(frame -> {
            if (frame == null) {
                sendPickUnavailable("color", "Colour sampling is unavailable on this screen. Try another visible point.");
                return;
            }
            pendingSelectionFrame = frame;
            showScreenPointPickSurface();
        });
    }

    private void showScreenPointPickSurface() {
        ensureFlutterSelectionOverlayHost();
        Map<String, Object> state = new HashMap<>();
        MilaTheme.Palette palette = MilaTheme.load(this);
        state.put("accent", palette.accent);
        state.put("panel", palette.panel);
        state.put("panelInk", palette.panelInk);
        state.put("purpose", pendingPointPurpose);
        try {
            flutterSelectionOverlayHost.show("pointPicker", state, -1, -1, 0, 0);
            android.util.Log.i("MilaAccessibility", "MILA_POINT_PICKER_SHOWN");
        } catch (Exception failure) {
            clearPendingSelectionFrame();
            android.util.Log.e("MilaAccessibility", "MILA_POINT_PICKER_FAILED", failure);
            dismissFlutterSelectionOverlay();
            toast("Could not open the Flutter click-point selector");
        }
    }

    private void beginAreaPickMode(String title) {
        beginAreaPickMode(title, "area");
    }

    private void beginAreaPickMode(String title, String purpose) {
        pendingAreaPurpose = purpose == null || purpose.trim().isEmpty() ? "area" : purpose;
        pendingAreaTitle = title == null || title.trim().isEmpty() ? "Select screen area" : title;
        clearPendingSelectionFrame();
        dismissFlutterSelectionOverlay();
        if (!"image".equals(pendingAreaPurpose) && !"text".equals(pendingAreaPurpose)
                && !"color".equals(pendingAreaPurpose)) {
            showAreaPickSurface();
            return;
        }
        captureSelectionFrame(frame -> {
            if (frame == null) {
                sendPickUnavailable(pendingAreaPurpose,
                        "Visual selection is unavailable. Try an accessible control or choose an image from your device.");
                return;
            }
            pendingSelectionFrame = frame;
            showAreaPickSurface();
        });
    }

    private void handleFlutterSelectionAction(String action, Map<String, Object> arguments) {
        if ("pointCancel".equals(action)) {
            clearPendingSelectionFrame();
            pendingPointPurpose = "point";
            dismissFlutterSelectionOverlay();
            return;
        }
        if ("pointSelected".equals(action)) {
            android.util.Log.i("MilaAccessibility", "MILA_POINT_PICKER_SELECTED");
            int x = Math.max(0, Math.round(numberArgument(arguments, "x", 0f)));
            int y = Math.max(0, Math.round(numberArgument(arguments, "y", 0f)));
            android.util.DisplayMetrics display = new android.util.DisplayMetrics();
            try { windowManager.getDefaultDisplay().getRealMetrics(display); } catch (Exception ignored) { }
            String purpose = pendingPointPurpose;
            Bitmap frame = pendingSelectionFrame;
            pendingSelectionFrame = null;
            pendingPointPurpose = "point";
            dismissFlutterSelectionOverlay();
            if ("color".equals(purpose)) {
                String color = ScreenRecognition.sampleColor(frame, x, y,
                        Math.max(1, display.widthPixels), Math.max(1, display.heightPixels));
                if (frame != null && !frame.isRecycled()) frame.recycle();
                if (color.isEmpty()) {
                    sendPickUnavailable("color", "Could not sample that colour. Pick another visible point.");
                } else {
                    sendBroadcast(new Intent(ACTION_COLOR_PICKED).setPackage(getPackageName())
                            .putExtra("color", color));
                }
            } else {
                if (frame != null && !frame.isRecycled()) frame.recycle();
                sendBroadcast(new Intent(ACTION_POINT_PICKED).setPackage(getPackageName())
                        .putExtra("screen_x", x).putExtra("screen_y", y)
                        .putExtra("screen_width_px", Math.max(1, display.widthPixels))
                        .putExtra("screen_height_px", Math.max(1, display.heightPixels)));
            }
            return;
        }
        if ("areaCancel".equals(action)) {
            dismissFlutterSelectionOverlay();
            toast("Area selection cancelled");
            return;
        }
        if ("areaClear".equals(action)) {
            if (flutterSelectionOverlayHost != null) {
                Map<String, Object> state = new HashMap<>();
                state.put("title", "Select screen area");
                state.put("accent", MilaTheme.load(this).accent);
                state.put("panel", MilaTheme.load(this).panel);
                state.put("panelInk", MilaTheme.load(this).panelInk);
                flutterSelectionOverlayHost.update(state);
            }
            return;
        }
        if ("areaSelected".equals(action)) {
            android.util.Log.i("MilaAccessibility", "MILA_AREA_PICKER_SELECTED");
            float density = getResources().getDisplayMetrics().density;
            int left = Math.round(numberArgument(arguments, "left", 0f) * density);
            int top = Math.round(numberArgument(arguments, "top", 0f) * density);
            int right = Math.round(numberArgument(arguments, "right", 0f) * density);
            int bottom = Math.round(numberArgument(arguments, "bottom", 0f) * density);
            String purpose = pendingAreaPurpose;
            Bitmap frame = pendingSelectionFrame;
            pendingSelectionFrame = null;
            pendingAreaPurpose = "area";
            dismissFlutterSelectionOverlay();
            if (right <= left || bottom <= top) {
                if (frame != null && !frame.isRecycled()) frame.recycle();
                toast("Select a larger area");
                return;
            }
            android.util.DisplayMetrics display = new android.util.DisplayMetrics();
            try { windowManager.getDefaultDisplay().getRealMetrics(display); } catch (Exception ignored) { }
            int displayWidth = Math.max(1, display.widthPixels);
            int displayHeight = Math.max(1, display.heightPixels);
            if ("color".equals(purpose)) {
                if (frame == null || frame.isRecycled()) {
                    sendPickUnavailable("color", "Colour preview is unavailable on this screen.");
                    return;
                }
                int sampleX = left + Math.max(0, (right - left) / 2);
                int sampleY = top + Math.max(0, (bottom - top) / 2);
                String color = ScreenRecognition.sampleColor(
                        frame, sampleX, sampleY, displayWidth, displayHeight);
                if (!frame.isRecycled()) frame.recycle();
                if (color == null || color.trim().isEmpty()) {
                    sendPickUnavailable("color", "Could not sample that colour. Adjust the selected area and try again.");
                } else {
                    sendBroadcast(new Intent(ACTION_COLOR_PICKED).setPackage(getPackageName())
                            .putExtra("color", color));
                }
                return;
            }
            if ("image".equals(purpose)) {
                String imageUri = ScreenRecognition.saveImageTemplate(this, frame, left, top, right, bottom,
                        displayWidth, displayHeight);
                if (frame != null && !frame.isRecycled()) frame.recycle();
                if (imageUri.isEmpty()) {
                    sendPickUnavailable("image", "Could not save that sample. Select a larger visible image.");
                } else {
                    sendBroadcast(new Intent(ACTION_IMAGE_PICKED).setPackage(getPackageName())
                            .putExtra("image_uri", imageUri));
                }
                return;
            }
            if ("text".equals(purpose)) {
                if (frame == null || frame.isRecycled()) {
                    sendPickUnavailable("text", "Text could not be read from this screen.");
                    return;
                }
                double sx = frame.getWidth() / (double) displayWidth;
                double sy = frame.getHeight() / (double) displayHeight;
                int cropLeft = Math.max(0, Math.min(frame.getWidth() - 1, (int) Math.floor(left * sx)));
                int cropTop = Math.max(0, Math.min(frame.getHeight() - 1, (int) Math.floor(top * sy)));
                int cropWidth = Math.max(1, Math.min(frame.getWidth() - cropLeft, (int) Math.ceil((right - left) * sx)));
                int cropHeight = Math.max(1, Math.min(frame.getHeight() - cropTop, (int) Math.ceil((bottom - top) * sy)));
                ScreenRecognition.containsText(frame, "", "latin", cropLeft, cropTop, cropWidth, cropHeight,
                        (matched, fullText, bounds, error) -> {
                            if (!frame.isRecycled()) frame.recycle();
                            if (fullText == null || fullText.trim().isEmpty()) {
                                sendPickUnavailable("text", "No readable text was found there. Select a clearer line.");
                            } else {
                                sendBroadcast(new Intent(ACTION_TEXT_PICKED).setPackage(getPackageName())
                                        .putExtra("text", fullText.trim()));
                            }
                        });
                return;
            }
            if (frame != null && !frame.isRecycled()) frame.recycle();
            sendBroadcast(new Intent(ACTION_AREA_PICKED).setPackage(getPackageName())
                    .putExtra("area_left", left).putExtra("area_top", top)
                    .putExtra("area_right", right).putExtra("area_bottom", bottom)
                    .putExtra("screen_width_px", displayWidth)
                    .putExtra("screen_height_px", displayHeight));
            toast("Area selected");
            return;
        }
        if ("nodeCancel".equals(action)) {
            clearNodePickMode();
            toast("Control selection cancelled");
            return;
        }
        if ("nodeReselect".equals(action)) {
            boolean inputOnly = selectingInputOnly;
            pendingNodePickResult = null;
            selectionDetailsPending = false;
            beginNodePickMode(inputOnly);
            return;
        }
        if ("nodeClear".equals(action)) {
            boolean inputOnly = selectingInputOnly;
            pendingNodePickResult = null;
            selectionDetailsPending = false;
            beginNodePickMode(inputOnly);
            return;
        }
        if ("nodeUse".equals(action)) {
            Intent selected = pendingNodePickResult;
            pendingNodePickResult = null;
            selectionDetailsPending = false;
            clearNodePickMode();
            if (selected != null) sendBroadcast(selected);
            toast("Selected control details sent to Mila · review matching fields before saving");
        }
    }

    private void dismissNodePickGuide() {
        if (nodePickTimeout != null) handler.removeCallbacks(nodePickTimeout);
        nodePickTimeout = null;
        if (flutterSelectionOverlayHost != null && !selectionDetailsPending) {
            flutterSelectionOverlayHost.hide();
        }
    }

    private void showPickedNodeDetails(Intent result, boolean inputOnly,
                                       String label, String text, String resourceId,
                                       String description, String className, String packageName,
                                       Rect bounds) {
        pendingNodePickResult = result;
        selectionDetailsPending = true;
        dismissNodePickGuide();
        ensureFlutterSelectionOverlayHost();
        Map<String, Object> state = new HashMap<>();
        state.put("inputOnly", inputOnly);
        state.put("label", label == null ? "" : label);
        state.put("text", text == null ? "" : text);
        state.put("resourceId", resourceId == null ? "" : resourceId);
        state.put("description", description == null ? "" : description);
        state.put("className", className == null ? "" : className);
        state.put("packageName", packageName == null ? "" : packageName);
        state.put("left", bounds.left);
        state.put("top", bounds.top);
        state.put("right", bounds.right);
        state.put("bottom", bounds.bottom);
        MilaTheme.Palette palette = MilaTheme.load(this);
        state.put("accent", palette.accent);
        state.put("panel", palette.panel);
        state.put("panelInk", palette.panelInk);
        try {
            flutterSelectionOverlayHost.show("nodeDetails", state, -1, -1, 0, 0);
        } catch (Exception failure) {
            clearNodePickMode();
            toast("Could not show Flutter control details");
        }
    }

    private void clearNodePickMode() {
        selectingNodeMode = false;
        selectingInputOnly = false;
        selectionDetailsPending = false;
        pendingNodePickResult = null;
        if (nodePickTimeout != null) handler.removeCallbacks(nodePickTimeout);
        nodePickTimeout = null;
        dismissFlutterSelectionOverlay();
    }

    private boolean capturePickedNode(AccessibilityEvent event, AccessibilityNodeInfo source, int eventType) {
        if (selectionDetailsPending) return true;
        if (source == null) return false;
        String eventPackage = event.getPackageName() == null ? "" : event.getPackageName().toString();
        if (eventPackage.isEmpty() || eventPackage.equals(getPackageName())) return false;
        AccessibilityNodeInfo picked = source;
        if (selectingInputOnly) {
            if (eventType != AccessibilityEvent.TYPE_VIEW_FOCUSED && eventType != AccessibilityEvent.TYPE_VIEW_CLICKED
                    && eventType != AccessibilityEvent.TYPE_VIEW_TEXT_SELECTION_CHANGED) return false;
            if (!picked.isEditable() && picked.getParent() != null) picked = nearestEditableParent(picked);
            if (picked == null || !picked.isEditable() || picked.isPassword()) return false;
        } else {
            if (eventType != AccessibilityEvent.TYPE_VIEW_CLICKED) return false;
            if (!picked.isClickable() && picked.getParent() != null) {
                AccessibilityNodeInfo parent = nearestClickableParent(picked);
                if (parent != null) picked = parent;
            }
            if (picked.isPassword()) return false;
        }
        Rect bounds = new Rect();
        picked.getBoundsInScreen(bounds);
        if (bounds.width() <= 0 || bounds.height() <= 0) return false;
        String label = "";
        if (selectingInputOnly) {
            if (Build.VERSION.SDK_INT >= 26 && picked.getHintText() != null) label = picked.getHintText().toString().trim();
            if (label.isEmpty() && picked.getContentDescription() != null) label = picked.getContentDescription().toString().trim();
            if (label.isEmpty()) label = "Input field";
        } else label = nodeLabel(picked);
        String viewId = safeViewId(picked);
        String description = picked.getContentDescription() == null ? "" : picked.getContentDescription().toString();
        // Input pickers select the control, never echo its current contents into the
        // overlay or automation record. Password values are also always suppressed.
        String nodeText = selectingInputOnly || picked.isPassword() || picked.getText() == null
                ? "" : picked.getText().toString();
        String nodeClass = picked.getClassName() == null ? "" : picked.getClassName().toString();
        String nodePackage = picked.getPackageName() == null ? eventPackage : picked.getPackageName().toString();
        Intent result = new Intent(ACTION_NODE_PICKED).setPackage(getPackageName())
                .putExtra("pick_input_only", selectingInputOnly)
                .putExtra("node_label", label)
                .putExtra("node_text", nodeText)
                .putExtra("node_view_id", viewId)
                .putExtra("node_description", description)
                .putExtra("node_class", nodeClass)
                .putExtra("node_package", nodePackage)
                .putExtra("node_left", bounds.left).putExtra("node_top", bounds.top)
                .putExtra("node_right", bounds.right).putExtra("node_bottom", bounds.bottom);
        showPickedNodeDetails(result, selectingInputOnly, label, nodeText, viewId,
                description, nodeClass, nodePackage, bounds);
        return true;
    }

    private AccessibilityNodeInfo nearestEditableParent(AccessibilityNodeInfo node) {
        AccessibilityNodeInfo current = node;
        for (int i = 0; current != null && i < 6; i++) {
            if (current.isEditable()) return current;
            current = current.getParent();
        }
        return null;
    }

    private AccessibilityNodeInfo nearestClickableParent(AccessibilityNodeInfo node) {
        AccessibilityNodeInfo current = node;
        for (int i = 0; current != null && i < 6; i++) {
            if (current.isClickable()) return current;
            current = current.getParent();
        }
        return null;
    }

    private void triggerAppTask(String packageName) {
        if (packageName == null || packageName.isEmpty() || !stopped) return;
        long now = System.currentTimeMillis();
        if (now - lastAppTriggerAt < 2500L) return;
        JSONArray tasks = TaskStore.tasks(this);
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.optJSONObject(i);
            if (task == null || !task.optBoolean("enabled", true)) continue;
            JSONArray triggers = task.optJSONArray("triggers"); if (triggers == null) continue;
            for (int j = 0; j < triggers.length(); j++) {
                JSONObject trigger = triggers.optJSONObject(j);
                if (trigger != null && "app".equals(trigger.optString("mode"))
                        && packageName.equals(trigger.optString("package"))) {
                    lastAppTriggerAt = now; TaskScheduler.runOrQueue(this, task, true); return;
                }
            }
        }
    }

    @Override public void onInterrupt() {
        if (recording) stopRecording();
        if (rawTouchOverlay != null) { rawTouchOverlay.dismiss(); rawTouchOverlay = null; }
        clearNodePickMode();
        stopTask("Interrupted by Android", "interrupted");
    }

    private boolean isCurrentRun(long generation) {
        return !stopped && generation == runGeneration;
    }

    private void sendSingleStepResult(String requestId, boolean success, String message) {
        if (requestId == null || requestId.trim().isEmpty()) return;
        Intent response = new Intent(ACTION_SINGLE_STEP_RESULT).setPackage(getPackageName())
                .putExtra("request_id", requestId)
                .putExtra("success", success)
                .putExtra("message", message == null ? "" : message);
        sendBroadcast(response);
    }

    private void finishSingleAction(boolean success, String message) {
        if (!singleActionMode) return;
        String requestId = singleActionRequestId;
        singleActionMode = false;
        singleActionSucceeded = false;
        singleActionRequestId = "";
        sendSingleStepResult(requestId, success, message);
    }

    private void startSingleStep(JSONObject sourceTask, JSONObject step, String requestId) {
        if (requestId == null || requestId.trim().isEmpty()) return;
        if (singleActionMode || (runningSteps != null && !stopped)) {
            sendSingleStepResult(requestId, false, "Another automation action is still running");
            return;
        }
        android.app.KeyguardManager keyguard = (android.app.KeyguardManager) getSystemService(KEYGUARD_SERVICE);
        if (keyguard != null && keyguard.isKeyguardLocked()) {
            sendSingleStepResult(requestId, false, "Unlock the device before running this action");
            return;
        }
        try {
            JSONObject isolatedTask = new JSONObject();
            isolatedTask.put("id", sourceTask.optString("id", "dart-task"));
            isolatedTask.put("name", sourceTask.optString("name", "Automation"));
            isolatedTask.put("enabled", true);
            isolatedTask.put("repeat", 1);
            isolatedTask.put("max_runtime_seconds", 0);
            isolatedTask.put("max_action_executions", 0);
            isolatedTask.put("notify_result", false);
            isolatedTask.put("retain_variables", true);
            isolatedTask.put("reset_temporary_variables", false);
            isolatedTask.put("on_task_success_actions", new JSONArray());
            isolatedTask.put("on_task_failure_actions", new JSONArray());
            JSONArray oneStep = new JSONArray();
            oneStep.put(new JSONObject(step.toString()));
            isolatedTask.put("steps", oneStep);

            stopTask(null, "info");
            singleActionMode = true;
            singleActionSucceeded = false;
            singleActionRequestId = requestId;
            startTask(isolatedTask);
        } catch (Exception error) {
            if (singleActionMode) {
                singleActionMode = false;
                singleActionSucceeded = false;
                singleActionRequestId = "";
            }
            sendSingleStepResult(requestId, false, "Could not start this action");
        }
    }

    private void startTask(JSONObject task) {
        if (recording) stopRecording();
        android.app.KeyguardManager keyguard = (android.app.KeyguardManager) getSystemService(KEYGUARD_SERVICE);
        if (keyguard != null && keyguard.isKeyguardLocked()) {
            if (singleActionMode) finishSingleAction(false, "Unlock the device before running this action");
            else TaskStore.addHistory(this, "Automation skipped because the device is locked", task == null ? "" : task.optString("id"), "skipped");
            return;
        }
        if (task != null && !task.optBoolean("enabled", true)) {
            if (singleActionMode) finishSingleAction(false, "This automation is disabled");
            else toast("This automation is disabled");
            return;
        }
        JSONArray steps = task == null ? null : task.optJSONArray("steps");
        if (steps == null || steps.length() == 0) {
            if (singleActionMode) finishSingleAction(false, "This action has no executable step");
            else toast("This automation has no steps");
            return;
        }
        if (runningSteps != null && !stopped) stopTask("Replaced by another automation", "interrupted");
        else if (!singleActionMode) stopTask(null, "info");
        runGeneration++;
        if (!singleActionMode) {
            TaskStore.applyDailyVariableResets(this);
            int runResetVariables = TaskStore.resetRunResetVariables(this);
            if (runResetVariables > 0) TaskStore.addHistory(this, runResetVariables + " variable(s) reset before this run", task.optString("id"), "info");
            if (TaskStore.resetPersistentVariablesForDailyRun(this))
                TaskStore.addHistory(this, "Persistent variables reset for the first daily run", task.optString("id"), "info");
        }
        runningSteps = steps;
        runningName = task.optString("name", "Automation");
        runningId = task.optString("id", "");
        retainVariables = task.optBoolean("retain_variables", true);
        resetTemporaryVariables = task.optBoolean("reset_temporary_variables", false);
        notifyResult = task.optBoolean("notify_result", true);
        stopAfterSuccess = task.optBoolean("stop_after_success", false);
        repeatUntilStopped = task.optBoolean("repeat_until_stopped", false);
        maxRuntimeMs = clamp(task.optInt("max_runtime_seconds", 0), 0, 86400) * 1000L;
        maxActionExecutions = clamp(task.optInt("max_action_executions", 0), 0, 50000);
        successCheckVariable = task.optString("success_check_var", "");
        successCheckType = task.optString("success_check_type", "variable");
        successCheckOperator = task.optString("success_check_operator", "equals");
        successCheckValue = task.optString("success_check_value", "true");
        dailyTaskMembers = task.optJSONArray("daily_member_ids") == null ? new JSONArray() : task.optJSONArray("daily_member_ids");
        taskSuccessActions = task.optJSONArray("on_task_success_actions") == null ? new JSONArray() : task.optJSONArray("on_task_success_actions");
        taskFailureActions = task.optJSONArray("on_task_failure_actions") == null ? new JSONArray() : task.optJSONArray("on_task_failure_actions");
        taskEndActionsInserted = false;
        loopFrames.clear(); subtaskEndIndices.clear(); executionSteps = 0; actionExecutions = 0; subtaskInsertions = 0;
        taskStartedAt = System.currentTimeMillis();
        taskStartedElapsedAtMs = SystemClock.elapsedRealtime();
        activeRunStartedElapsedAtMs = taskStartedElapsedAtMs;
        executedActionDetails = new JSONArray();
        actionTraceSequence = 0L; activeActionTraceStep = null;
        if (!singleActionMode) {
            TaskStore.recordExecutionStarted(this);
            TaskStore.recordTaskCounterRun(this, runningId);
            variablesBeforeRun = TaskStore.variables(this);
        } else {
            variablesBeforeRun = null;
        }
        remainingRuns = Math.max(1, Math.min(999, task.optInt("repeat", 1)));
        stepIndex = 0; retryAttemptsByStep.clear(); runtimeStepIdSequence = 0L; paused = false; stopped = false;
        if (maxRuntimeStopRunnable != null) handler.removeCallbacks(maxRuntimeStopRunnable);
        maxRuntimeStopRunnable = null;
        if (maxRuntimeMs > 0L) {
            final long generation = runGeneration;
            maxRuntimeStopRunnable = () -> {
                if (isCurrentRun(generation)) stopTask("Task runtime limit reached (" + (maxRuntimeMs / 1000L) + " seconds)", "stopped");
            };
            handler.postDelayed(maxRuntimeStopRunnable, maxRuntimeMs);
        }
        asyncOperationPending = false; scheduledRunnerAdvance = null; pausedActionContinuation = null;
        recognitionRepeatStep = -1; recognitionRepeatAttempts = 0; recognitionRepeatAnyMatched = false; recognitionRepeatEveryMatched = true; recognitionRepeatStartedAt = 0L;
        waitAppStep = -1; waitAppStartedAt = 0L; waitUnlockStep = -1; waitUnlockStartedAt = 0L;
        waitNotificationStep = -1; waitNotificationStartedAt = 0L; waitNotificationStartedElapsedAt = 0L;
        if (!singleActionMode && !isFloatingOverlayShown()) showOverlay();
        if (!singleActionMode) TaskStore.addHistory(this, "Started · " + runningName, runningId, "started");
        runNextStep();
    }

    private void captureButtonText(AccessibilityEvent event, AccessibilityNodeInfo source) {
        int eventType = event.getEventType();
        if (eventType != AccessibilityEvent.TYPE_VIEW_CLICKED && eventType != AccessibilityEvent.TYPE_VIEW_SELECTED
                && eventType != AccessibilityEvent.TYPE_VIEW_TEXT_CHANGED) return;
        AccessibilityNodeInfo node = source;
        boolean owned = false;
        for (int depth = 0; node != null && depth < 24; depth++) {
            AccessibilityNodeInfo parent = null;
            try {
                CharSequence cls = node.getClassName();
                String className = cls == null ? "" : cls.toString().toLowerCase(Locale.ROOT);
                boolean buttonLike = node.isClickable() && !node.isEditable()
                        || className.contains("button") || className.contains("checkbox")
                        || className.contains("radiobutton") || className.contains("switch");
                CharSequence text = node.getText();
                if (buttonLike && text != null && text.length() > 0) {
                    lastButtonText = text.toString().trim();
                    return;
                }
                if (buttonLike) {
                    CharSequence desc = node.getContentDescription();
                    if (desc != null && desc.length() > 0) { lastButtonText = desc.toString().trim(); return; }
                }
                parent = node.getParent();
            } catch (Exception ignored) { break; }
            finally { if (owned) recycleNode(node); }
            node = parent;
            owned = true;
        }
        if (eventType == AccessibilityEvent.TYPE_VIEW_CLICKED) {
            try {
                if (!event.getText().isEmpty()) {
                    CharSequence first = event.getText().get(0);
                    if (first != null && first.length() > 0) lastButtonText = first.toString().trim();
                }
            } catch (Exception ignored) { }
        }
    }

    private void resumeTask() {
        if (stopped || !paused) return;
        if (pendingUserStep != null && !"pause".equals(pendingUserStep.optString("type"))) {
            toast("Complete the open input or choice prompt to continue");
            return;
        }
        if (asyncOperationPending) {
            toast("The current action is still running · resume when it finishes");
            return;
        }
        paused = false;
        toast("Automation resumed");
        if (pendingUserStep != null) {
            JSONObject done = pendingUserStep;
            int wait = pendingUserDelay;
            pendingUserStep = null;
            completeStep(done, wait);
        } else if (pausedActionContinuation != null) {
            Runnable continuation = pausedActionContinuation;
            pausedActionContinuation = null;
            continuation.run();
        } else {
            postRunnerAdvance(0L);
        }
    }

    /** Replace any stale runner transition instead of allowing duplicate advances after resume. */
    private void postRunnerAdvance(long delayMs) {
        if (scheduledRunnerAdvance != null) executionHandler.removeCallbacks(scheduledRunnerAdvance);
        final Runnable[] holder = new Runnable[1];
        holder[0] = () -> {
            if (scheduledRunnerAdvance != holder[0]) return;
            scheduledRunnerAdvance = null;
            runNextStep();
        };
        scheduledRunnerAdvance = holder[0];
        executionHandler.postDelayed(holder[0], Math.max(0L, delayMs));
    }

    /** A scheduled poll owns the runner until it fires; resume cannot jump past it. */
    private void postPollAdvance(long delayMs) {
        asyncOperationPending = true;
        if (scheduledRunnerAdvance != null) executionHandler.removeCallbacks(scheduledRunnerAdvance);
        final Runnable[] holder = new Runnable[1];
        holder[0] = () -> {
            if (scheduledRunnerAdvance != holder[0]) return;
            scheduledRunnerAdvance = null;
            asyncOperationPending = false;
            runNextStep();
        };
        scheduledRunnerAdvance = holder[0];
        executionHandler.postDelayed(holder[0], Math.max(0L, delayMs));
    }

    /** A timed action completes exactly once, even if Pause/Resume is pressed during its delay. */
    private void postTimedCompletion(long delayMs, Runnable completion) {
        asyncOperationPending = true;
        if (scheduledRunnerAdvance != null) executionHandler.removeCallbacks(scheduledRunnerAdvance);
        final Runnable[] holder = new Runnable[1];
        holder[0] = () -> {
            if (scheduledRunnerAdvance != holder[0]) return;
            scheduledRunnerAdvance = null;
            asyncOperationPending = false;
            if (paused) {
                pausedActionContinuation = completion;
                return;
            }
            completion.run();
        };
        scheduledRunnerAdvance = holder[0];
        executionHandler.postDelayed(holder[0], Math.max(0L, delayMs));
    }

    private void runNextStep() {
        if (scheduledRunnerAdvance != null) {
            executionHandler.removeCallbacks(scheduledRunnerAdvance);
            scheduledRunnerAdvance = null;
        }
        if (stopped || paused || asyncOperationPending || runningSteps == null) return;
        if (maxRuntimeMs > 0L && taskStartedElapsedAtMs > 0L
                && SystemClock.elapsedRealtime() - taskStartedElapsedAtMs >= maxRuntimeMs) {
            stopTask("Task runtime limit reached (" + (maxRuntimeMs / 1000L) + " seconds)", "stopped"); return;
        }
        if (stepIndex >= runningSteps.length()) {
            if (singleActionMode) {
                stopTask(singleActionSucceeded ? "Action completed" : "Action could not be completed",
                        singleActionSucceeded ? "success" : "failed");
                return;
            }
            if (repeatUntilStopped) {
                stepIndex = 0;
                loopFrames.clear();
                subtaskEndIndices.clear();
                postRunnerAdvance(250L);
            } else {
                if (stopAfterSuccess && evaluateTaskSuccessCondition()) remainingRuns = 1;
                remainingRuns--;
                if (remainingRuns > 0) {
                    stepIndex = 0;
                    loopFrames.clear();
                    subtaskEndIndices.clear();
                    postRunnerAdvance(250L);
                } else {
                    boolean success = evaluateTaskSuccessCondition();
                    String finalReason = success ? "Completed · " + runningName
                            : "Task steps completed but the configured success condition was not met";
                    if (enqueueTaskEndActions(success, finalReason, success ? "success" : "failed")) return;
                    if (success) stopTask("Completed · " + runningName, "success");
                    else stopTask("Task steps completed but the configured success condition was not met", "failed");
                }
            }
            return;
        }
        if (++executionSteps > 50000) { stopTask("Safety stop · automation exceeded 50,000 step executions", "failed"); return; }
        final int currentIndex = stepIndex;
        JSONObject step = runningSteps.optJSONObject(stepIndex++);
        if (step == null) { postRunnerAdvance(0L); return; }
        if (step.optInt("repeat_count", 1) > 1 && !step.has("__mila_repeat_index")) {
            try { step.put("__mila_repeat_index", currentIndex).put("__mila_repeat_completed", 0); }
            catch (Exception ignored) { }
        }
        String type = step.optString("type", "tap");
        int delay = TaskStore.actionDelayEnabled(this) ? clamp(step.optInt("delay_ms", TaskStore.defaultActionDelayMs(this)), 0, 60000) : 0;
        if (!step.optBoolean("enabled", true) && !type.startsWith("__mila_")) {
            clearActionRepeatState(step);
            startActionTrace(step, currentIndex, type);
            finishActionTrace(step, "skipped", "Action is disabled");
            TaskStore.addHistory(this, "Skipped disabled action · " + type, runningId, "skipped");
            postRunnerAdvance(delay);
            return;
        }
        int beforeDelay = clamp(step.optInt("before_delay_ms", 0), 0, 60000);
        if (beforeDelay > 0 && !step.optBoolean("__mila_before_delay_done", false)) {
            try { step.put("__mila_before_delay_done", true); } catch (Exception ignored) { }
            stepIndex--;
            postRunnerAdvance(beforeDelay);
            return;
        }
        String target = TaskStore.expandVariables(this, step.optString("target", ""));

        if (step.optBoolean("preview_only", false) && !type.startsWith("__mila_")) {
            clearActionRepeatState(step);
            startActionTrace(step, currentIndex, type);
            String detail = target.isEmpty() ? ("x=" + step.optInt("x", 0) + ", y=" + step.optInt("y", 0)) : target;
            toast("Preview only · " + type.replace('_', ' ') + " · " + detail);
            finishActionTrace(step, "preview", detail);
            TaskStore.addHistory(this, "Previewed action · " + type, runningId, "preview");
            postRunnerAdvance(delay);
            return;
        }
        if (!type.startsWith("__mila_")) {
            if (maxActionExecutions > 0 && actionExecutions >= maxActionExecutions) {
                stopTask("Task action-attempt limit reached (" + maxActionExecutions + " actions)", "stopped"); return;
            }
            actionExecutions++;
            startActionTrace(step, currentIndex, type);
        }

        switch (type) {
            case "__mila_task_end_finish": {
                stopTask(step.optString("reason", "Task finished"), step.optString("status", "success")); return;
            }
            case "__mila_cleanup_injected": {
                finishDeferredParentTrace(step, "success", "Nested action group completed");
                cleanupInjectedSegment(step);
                postRunnerAdvance(0L);
                return;
            }
            case "__mila_failure_resume": {
                JSONObject failed = step.optJSONObject("source_step");
                int sourceIndex = step.optInt("original_index", -1);
                cleanupInjectedSegment(step);
                if (failed == null) { postRunnerAdvance(0L); return; }
                afterCondition(failed, false, clamp(step.optInt("delay_ms", 0), 0, 60000),
                        step.optString("failure_message", "Action failed"), sourceIndex);
                return;
            }
            case "wait":
                postTimedCompletion(Math.max(delay, clamp(step.optInt("duration_ms", 500), 0, 600000)), () -> completeStep(step, delay));
                return;
            case "random_wait": {
                int min = clamp(step.optInt("min_ms", 300), 0, 600000);
                int max = clamp(step.optInt("max_ms", 1200), min, 600000);
                postTimedCompletion(min + (max == min ? 0 : random.nextInt(max - min + 1)), () -> completeStep(step, delay));
                return;
            }
            case "microtask": {
                JSONArray inline = step.optJSONArray("microtask_steps");
                if (inline == null || inline.length() == 0 || !insertMicrotaskSteps(inline)) {
                    afterCondition(step, false, delay, "Microtask is empty or exceeds the inline action limit"); return;
                }
                attachDeferredParentTraceToInsertedSegment(inline.length(), step);
                postRunnerAdvance(delay); return;
            }
            case "wake_screen": {
                wakeScreen(step, delay); return;
            }
            case "wait_unlock": {
                KeyguardManager keyguard = (KeyguardManager) getSystemService(KEYGUARD_SERVICE);
                boolean locked = keyguard != null && keyguard.isKeyguardLocked();
                if (!locked) { waitUnlockStep = -1; waitUnlockStartedAt = 0L; completeStep(step, delay); return; }
                if (waitUnlockStep != currentIndex) { waitUnlockStep = currentIndex; waitUnlockStartedAt = SystemClock.elapsedRealtime(); }
                int timeout = clamp(step.optInt("timeout_ms", 600000), 1000, 3600000);
                if (SystemClock.elapsedRealtime() - waitUnlockStartedAt < timeout) {
                    stepIndex = currentIndex;
                    postPollAdvance(clamp(step.optInt("poll_ms", 1000), 500, 10000));
                } else { waitUnlockStep = -1; waitUnlockStartedAt = 0L; afterCondition(step, false, delay, "Timed out waiting for you to unlock the device"); }
                return;
            }
            case "online_recognition": {
                if (!step.optBoolean("allow_network", false)) { afterCondition(step, false, delay, "Online recognition requires explicit per-action consent"); return; }
                runOnlineRecognition(step, target, delay); return;
            }
            case "open_dialer": {
                String number = target.replaceAll("[^0-9+*#,;]", "");
                if (number.isEmpty()) { afterCondition(step, false, delay, "Enter a phone number first"); return; }
                try {
                    Intent dial = new Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null));
                    dial.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); startActivity(dial); completeStep(step, delay);
                } catch (Exception failure) { afterCondition(step, false, delay, "Could not open the phone dialer"); }
                return;
            }
            case "wait_input": {
                paused = true; pendingUserStep = step; pendingUserDelay = delay;
                promptReturnPackage = lastForegroundPackage;
                try {
                    Intent prompt = new Intent(this, MainActivity.class).setAction(MainActivity.ACTION_PROMPT_INPUT)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP)
                            .putExtra(MainActivity.EXTRA_PROMPT_TEXT, target.isEmpty() ? "Enter a value to continue" : target)
                            .putExtra(MainActivity.EXTRA_PROMPT_VARIABLE, step.optString("var_name", "user_input"))
                            .putExtra(MainActivity.EXTRA_PROMPT_DEFAULT, TaskStore.expandVariables(this, step.optString("value", "")))
                            .putExtra(MainActivity.EXTRA_PROMPT_TIMEOUT_SECONDS, PromptCountdownPolicy.normalizeSeconds(step.optInt("prompt_timeout_seconds", 30)));
                    startActivity(prompt);
                } catch (Exception ex) {
                    paused = false; pendingUserStep = null; pendingUserDelay = 0; promptReturnPackage = "";
                    afterCondition(step, false, delay, "Could not open the input prompt");
                }
                return;
            }
            case "pause":
                paused = true; pendingUserStep = step; pendingUserDelay = delay;
                String pauseText = step.optString("message", "").trim();
                toast(pauseText.isEmpty() ? TaskStore.pauseMessage(this) : pauseText); return;
            case "wait_text": case "wait_button": {
                boolean found = hasMatchingNode(step, target);
                if (found) { waitTextStep = -1; waitTextStartedAt = 0L; completeStep(step, delay); return; }
                if (waitTextStep != currentIndex) { waitTextStep = currentIndex; waitTextStartedAt = SystemClock.elapsedRealtime(); }
                int timeout = clamp(step.optInt("timeout_ms", 10000), 250, 600000);
                if (SystemClock.elapsedRealtime() - waitTextStartedAt < timeout) { stepIndex--; postPollAdvance(clamp(step.optInt("poll_ms", 500), 100, 10000)); }
                else { waitTextStep = -1; waitTextStartedAt = 0L; afterCondition(step, false, delay, "Timed out waiting for text: " + target); }
                return;
            }
            case "wait_app": {
                AccessibilityNodeInfo currentRoot = getRootInActiveWindow();
                String currentPackage = currentRoot == null || currentRoot.getPackageName() == null ? "" : currentRoot.getPackageName().toString();
                recycleNode(currentRoot);
                boolean appReady = !target.isEmpty() && matches(currentPackage, target, step.optString("match_mode", "equals"));
                if (appReady) { waitAppStep = -1; waitAppStartedAt = 0L; completeStep(step, delay); return; }
                if (waitAppStep != currentIndex) { waitAppStep = currentIndex; waitAppStartedAt = SystemClock.elapsedRealtime(); }
                int timeout = clamp(step.optInt("timeout_ms", 15000), 250, 600000);
                if (SystemClock.elapsedRealtime() - waitAppStartedAt < timeout) { stepIndex = currentIndex; postPollAdvance(clamp(step.optInt("poll_ms", 500), 100, 10000)); }
                else { waitAppStep = -1; waitAppStartedAt = 0L; afterCondition(step, false, delay, "Timed out waiting for app: " + target); }
                return;
            }
            case "wait_notification": {
                if (waitNotificationStep != currentIndex) {
                    waitNotificationStep = currentIndex;
                    waitNotificationStartedAt = System.currentTimeMillis();
                    waitNotificationStartedElapsedAt = SystemClock.elapsedRealtime();
                }
                long timeout = clamp(step.optInt("timeout_ms", 60000), 250, 3600000);
                String wantedPackage = step.optString("package", "").trim();
                String wantedTitle = target.trim();
                String wantedBody = step.optString("body_contains", "").trim();
                boolean packageOk = wantedPackage.isEmpty() || wantedPackage.equals(lastNotificationPackage);
                boolean titleOk = wantedTitle.isEmpty() || lastNotificationTitle.toLowerCase(Locale.ROOT).contains(wantedTitle.toLowerCase(Locale.ROOT));
                boolean bodyOk = wantedBody.isEmpty() || lastNotificationBody.toLowerCase(Locale.ROOT).contains(wantedBody.toLowerCase(Locale.ROOT));
                boolean fresh = lastNotificationAt >= waitNotificationStartedAt;
                if (fresh && packageOk && titleOk && bodyOk && (!wantedPackage.isEmpty() || !wantedTitle.isEmpty() || !wantedBody.isEmpty())) {
                    waitNotificationStep = -1; waitNotificationStartedAt = 0L; waitNotificationStartedElapsedAt = 0L;
                    String resultName = step.optString("var_name", "notification_text").trim();
                    if (!resultName.isEmpty()) setStepVariable(step, resultName, lastNotificationTitle + "\n" + lastNotificationBody, "string");
                    completeStep(step, delay); return;
                }
                if (SystemClock.elapsedRealtime() - waitNotificationStartedElapsedAt < timeout) {
                    stepIndex = currentIndex; postPollAdvance(clamp(step.optInt("poll_ms", 400), 100, 5000));
                } else { waitNotificationStep = -1; waitNotificationStartedAt = 0L; waitNotificationStartedElapsedAt = 0L; afterCondition(step, false, delay, "Timed out waiting for a matching notification"); }
                return;
            }
            case "tap_text": case "tap_button": case "click_button": {
                dispatchClickMatchingNode(step, target, delay);
                return;
            }
            case "if_text": case "if_button": {
                boolean found = hasMatchingNode(step, target);
                applyBranch(step, found); completeStep(step, delay); return;
            }
            case "conditional_branch_group": {
                executeConditionalBranchGroup(step, delay); return;
            }
            case "scan_text":
                recognizeStep(step, type, currentIndex, delay); return;
            case "if_variable": {
                String actual = TaskStore.variable(this, step.optString("var_name", target), "");
                boolean match = compare(actual, step.optString("operator", "equals"), TaskStore.expandVariables(this, step.optString("value", "")));
                applyBranch(step, match); completeStep(step, delay); return;
            }
            case "if_app": {
                AccessibilityNodeInfo root = getRootInActiveWindow();
                String pkg = root == null || root.getPackageName() == null ? "" : root.getPackageName().toString();
                recycleNode(root);
                applyBranch(step, !target.isEmpty() && matches(pkg, target, step.optString("match_mode", "equals"))); completeStep(step, delay); return;
            }
            case "if_page": {
                applyBranch(step, matchesCurrentPage(step, target)); completeStep(step, delay); return;
            }
            case "if_time": {
                applyBranch(step, matchesTimeWindow(target, step.optString("value", ""))); completeStep(step, delay); return;
            }
            case "if_color": case "tap_color": case "if_image": case "tap_image": case "if_ocr_text": case "tap_ocr_text":
                recognizeStep(step, type, currentIndex, delay); return;
            case "set_variable": {
                String name = step.optString("var_name", "value");
                String value = TaskStore.expandVariables(this, step.optString("value", ""));
                setStepVariable(step, name, value, step.optString("value_type", "string"));
                completeStep(step, delay); return;
            }
            case "set_variables": {
                try {
                    JSONObject values = new JSONObject(TaskStore.expandVariables(this, step.optString("value", "{}")));
                    java.util.Iterator<String> keys = values.keys();
                    while (keys.hasNext()) {
                        String name = keys.next(); Object raw = values.opt(name); String kind = "string"; String value;
                        if (raw instanceof JSONObject) { JSONObject spec = (JSONObject) raw; kind = spec.optString("type", "string"); Object v = spec.opt("value"); value = v == null ? "" : String.valueOf(v); }
                        else { value = raw == null || raw == JSONObject.NULL ? "" : String.valueOf(raw); if (raw instanceof Number) kind = "number"; else if (raw instanceof Boolean) kind = "boolean"; }
                        setStepVariable(step, name, value, kind);
                    }
                    completeStep(step, delay);
                } catch (Exception invalid) { afterCondition(step, false, delay, "Multiple variables must be a valid JSON object"); }
                return;
            }
            case "device_variable": {
                String name = step.optString("var_name", "device_value");
                String source = step.optString("builtin_name", "current_app");
                String value = readBuiltInValue(source);
                String kind = ("screen_width".equals(source) || "screen_height".equals(source)
                        || "screen_density".equals(source) || "battery_percent".equals(source)
                        || "battery_temperature".equals(source) || "battery_plugged".equals(source)
                        || "now".equals(source) || "hour".equals(source) || "minute".equals(source)
                        || "day".equals(source) || "month".equals(source) || "year".equals(source)
                        || "android_version".equals(source)) ? "number"
                        : (("is_charging".equals(source) || "wifi_enabled".equals(source)
                        || "network_connected".equals(source) || "airplane_mode".equals(source)
                        || "screen_interactive".equals(source)) ? "boolean" : "string");
                setStepVariable(step, name, value, kind);
                completeStep(step, delay); return;
            }
            case "execution_counter": case "task_counter": case "time_counter": {
                String counterName = TaskStore.expandVariables(this, step.optString("counter_key", "main")).trim();
                String operation = step.optString("counter_operation", "read");
                String scope = step.optString("counter_scope", "task");
                double amountNumber = parseDouble(TaskStore.expandVariables(this, step.optString("counter_amount_expression", "1")), 1.0);
                amountNumber = Math.max(-864000000.0, Math.min(864000000.0, amountNumber));
                long amount = Math.round(amountNumber);
                if ("time_counter".equals(type)) {
                    String unit = step.optString("counter_unit", "seconds");
                    long multiplier = "hours".equals(unit) ? 3600000L : "minutes".equals(unit) ? 60000L : "seconds".equals(unit) ? 1000L : 1L;
                    if (amount > 0L && amount > Long.MAX_VALUE / multiplier) amount = Long.MAX_VALUE / multiplier;
                    else if (amount < 0L && amount < Long.MIN_VALUE / multiplier) amount = Long.MIN_VALUE / multiplier;
                    amount *= multiplier;
                }
                long rawValue = TaskStore.performCounterAction(this, type, runningId, counterName, scope, operation, amount);
                String outputValue;
                if ("time_counter".equals(type)) {
                    String unit = step.optString("counter_unit", "seconds");
                    double divisor = "hours".equals(unit) ? 3600000.0 : "minutes".equals(unit) ? 60000.0 : "seconds".equals(unit) ? 1000.0 : 1.0;
                    outputValue = String.valueOf(rawValue / divisor);
                } else outputValue = String.valueOf(rawValue);
                String outputName = step.optString("var_name", "counter_value").trim();
                if (!outputName.isEmpty()) setStepVariable(step, outputName, outputValue, "number");
                completeStep(step, delay); return;
            }
            case "focus_node": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_FOCUS, null), delay, "Could not focus matching element"); return;
            case "clear_focus_node": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_CLEAR_FOCUS, null), delay, "Could not clear focus from matching element"); return;
            case "select_node": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_SELECT, null), delay, "Could not select matching element"); return;
            case "copy_node_text": afterCondition(step, copyMatchingNodeText(step, target), delay, "Could not copy matching element text"); return;
            case "scroll_node_forward": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_SCROLL_FORWARD, null), delay, "Could not scroll matching container forward"); return;
            case "scroll_node_backward": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD, null), delay, "Could not scroll matching container backward"); return;
            case "expand_node": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_EXPAND, null), delay, "Could not expand matching element"); return;
            case "collapse_node": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.ACTION_COLLAPSE, null), delay, "Could not collapse matching element"); return;
            case "show_node": afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.AccessibilityAction.ACTION_SHOW_ON_SCREEN.getId(), null), delay, "Could not bring matching element into view"); return;
            case "set_node_progress": {
                Bundle args = new Bundle();
                args.putFloat(AccessibilityNodeInfo.ACTION_ARGUMENT_PROGRESS_VALUE,
                        (float) parseDouble(TaskStore.expandVariables(this, step.optString("value", "0")), 0));
                afterCondition(step, performMatchingNodeAction(step, target, AccessibilityNodeInfo.AccessibilityAction.ACTION_SET_PROGRESS.getId(), args), delay, "Could not set matching slider progress"); return;
            }
            case "long_click_node": afterCondition(step, longClickMatchingNode(step, target), delay, "Could not long-click matching element"); return;
            case "set_node_text": afterCondition(step, setMatchingNodeText(step, target, TaskStore.expandVariables(this, step.optString("value", ""))), delay, "Could not set text in matching field"); return;
            case "set_node_checked": afterCondition(step, setMatchingNodeChecked(step, target, Boolean.parseBoolean(TaskStore.expandVariables(this, step.optString("value", "true")))), delay, "Could not change matching checkbox or radio state"); return;
            case "if_node_checked": { AccessibilityNodeInfo node = findMatchingNode(step, target); boolean matched = false; try { matched = node != null && node.isCheckable() && node.isChecked(); } finally { recycleNode(node); } applyBranch(step, matched); completeStep(step, delay); return; }
            case "if_node_enabled": { AccessibilityNodeInfo node = findMatchingNode(step, target); boolean matched = false; try { matched = node != null && node.isEnabled(); } finally { recycleNode(node); } applyBranch(step, matched); completeStep(step, delay); return; }
            case "if_node_selected": { AccessibilityNodeInfo node = findMatchingNode(step, target); boolean matched = false; try { matched = node != null && node.isSelected(); } finally { recycleNode(node); } applyBranch(step, matched); completeStep(step, delay); return; }
            case "random_from_list": {
                try {
                    JSONArray options = getChoiceOptions(step);
                    if (options == null || options.length() == 0) { afterCondition(step, false, delay, "Random list is empty"); return; }
                    String result = options.optString(random.nextInt(options.length()), "");
                    setStepVariable(step, step.optString("var_name", "random_item"), result, "string");
                    completeStep(step, delay);
                } catch (Exception invalid) { afterCondition(step, false, delay, "Random list must be a JSON array"); }
                return;
            }
            case "choice_dialog": {
                try {
                    JSONArray options = getChoiceOptions(step);
                    if (options == null || options.length() == 0) { afterCondition(step, false, delay, "Choice list is empty"); return; }
                    paused = true; pendingUserStep = step; pendingUserDelay = delay;
                    promptReturnPackage = lastForegroundPackage;
                    Intent prompt = new Intent(this, MainActivity.class).setAction(MainActivity.ACTION_PROMPT_CHOICE)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP)
                            .putExtra(MainActivity.EXTRA_PROMPT_TEXT, target.isEmpty() ? "Choose an option" : target)
                            .putExtra(MainActivity.EXTRA_PROMPT_VARIABLE, step.optString("var_name", "choice"))
                            .putExtra(MainActivity.EXTRA_CHOICE_ITEMS, options.toString())
                            .putExtra(MainActivity.EXTRA_PROMPT_TIMEOUT_SECONDS, PromptCountdownPolicy.normalizeSeconds(step.optInt("prompt_timeout_seconds", 30)));
                    startActivity(prompt);
                } catch (Exception invalid) {
                    paused = false; pendingUserStep = null; pendingUserDelay = 0; promptReturnPackage = "";
                    afterCondition(step, false, delay, "Choice options are invalid or unavailable");
                }
                return;
            }
            case "request_get": {
                if (!step.optBoolean("allow_network", false)) { afterCondition(step, false, delay, "HTTPS request was not explicitly enabled for this action"); return; }
                runHttpsRequest(step, target, delay); return;
            }
            case "popup_message": {
                toast(target.isEmpty() ? "Mila automation message" : target);
                completeStep(step, delay); return;
            }
            case "search_web": {
                try { Intent search = new Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=" + Uri.encode(target))); search.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); startActivity(search); }
                catch (Exception e) { afterCondition(step, false, delay, "Could not open web search"); return; }
                postTimedCompletion(Math.max(350L, delay), () -> completeStep(step, 0)); return;
            }
            case "read_page_text": {
                String pageText = collectPageText();
                if (pageText.isEmpty()) { afterCondition(step, false, delay, "No accessible text on the current page"); return; }
                setStepVariable(step, step.optString("var_name", "page_text"), pageText, "string");
                completeStep(step, delay); return;
            }
            case "get_input_text": {
                AccessibilityNodeInfo inputNode = findEditableNode(step.optInt("match_index", 0));
                if (inputNode == null) { afterCondition(step, false, delay, "Could not find the requested input field"); return; }
                CharSequence content = inputNode.getText();
                setStepVariable(step, step.optString("var_name", "input_text"), content == null ? "" : content.toString(), "string");
                recycleNode(inputNode);
                completeStep(step, delay); return;
            }
            case "set_input_text_index": {
                AccessibilityNodeInfo inputNode = findEditableNode(step.optInt("match_index", 0));
                if (inputNode == null) { afterCondition(step, false, delay, "Could not find the requested input field"); return; }
                Bundle args = new Bundle(); args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, target);
                boolean set;
                try { set = inputNode.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args); }
                catch (Exception failure) { set = false; }
                finally { recycleNode(inputNode); }
                if (!set) { afterCondition(step, false, delay, "Android rejected text for the selected input field"); return; }
                completeStep(step, delay); return;
            }
            case "reminder": {
                afterCondition(step, sendUserNotification(step, target), delay, "Could not post the reminder notification"); return;
            }
            case "paste_text_group": case "paste_text_group_all": {
                JSONObject group = TaskStore.textGroup(this, target);
                JSONArray storedItems = group == null ? null : group.optJSONArray("items");
                if (storedItems == null || storedItems.length() == 0) {
                    afterCondition(step, false, delay, "Text group not found: " + target);
                    return;
                }
                if (storedItems.length() > TextGroupCursorPolicy.MAX_ITEMS) {
                    afterCondition(step, false, delay, "Text group exceeds the 500 item limit");
                    return;
                }

                // Normalize legacy groups too: each non-empty saved line remains its own message.
                JSONArray items = new JSONArray();
                for (int i = 0; i < storedItems.length(); i++) {
                    String item = storedItems.optString(i, "").trim();
                    if (!item.isEmpty()) items.put(item);
                }
                if (items.length() == 0) {
                    afterCondition(step, false, delay, "Text group contains no messages");
                    return;
                }

                String cursorVariable = TextGroupCursorPolicy.variableName(
                        step.optString("cursor_variable", ""), target);
                boolean randomSelection = step.optBoolean("random_selection", false)
                        || step.optInt("match_index", 0) < 0;
                int selectedIndex;
                int sequentialIndex = -1;
                int jumpCount = step.optBoolean("jump_enabled", false)
                        ? clamp(step.optInt("jump_count", 1), 0, TextGroupCursorPolicy.MAX_ITEMS - 1)
                        : 0;
                if (randomSelection) {
                    selectedIndex = random.nextInt(items.length());
                } else {
                    selectedIndex = TextGroupCursorPolicy.selectionIndex(
                            TaskStore.variable(this, cursorVariable, "0"), items.length(), jumpCount);
                    if (selectedIndex >= items.length()) {
                        // A group can be shorter than its surrounding loop. End this list pass cleanly.
                        if (!loopFrames.isEmpty() && runningSteps != null) {
                            LoopFrame frame = loopFrames.remove(loopFrames.size() - 1);
                            stepIndex = Math.min(runningSteps.length(), frame.endIndex + 1);
                            cleanupInjectedSegmentsSkippedBy(stepIndex);
                            pruneLoopFrames(stepIndex);
                            pruneSubtaskFrames(stepIndex);
                        }
                        completeStep(step, delay);
                        return;
                    }
                    sequentialIndex = selectedIndex;
                }

                // Both legacy paste_text_group_all and normal Paste now insert exactly one message.
                String value = items.optString(selectedIndex, "");
                String expandedValue = TaskStore.expandVariables(this, value);
                int inputViewIndex = step.optInt("input_view_index", -1);
                boolean pasted = inputViewIndex >= 0
                        ? pasteTextAtEditableIndex(expandedValue, inputViewIndex)
                        : setFocusedText(expandedValue, true);
                if (sequentialIndex >= 0) {
                    boolean skipFailedItem = !pasted && step.optBoolean("skip_on_failure", false);
                    if (pasted || skipFailedItem) {
                        // Advance only after a successful paste or an explicitly enabled skip.
                        // Every paste step using this group's cursor continues after intervening actions.
                        int nextIndex = TextGroupCursorPolicy.nextIndex(sequentialIndex, items.length(), jumpCount);
                        TaskStore.setVariable(this, cursorVariable, String.valueOf(nextIndex), "number", true, "0", false);
                    }
                    if (skipFailedItem) {
                        try { step.put("on_fail", "continue"); } catch (Exception ignored) { }
                    }
                }
                afterCondition(step, pasted, delay, inputViewIndex >= 0
                        ? "Could not paste the text group into the requested editable field"
                        : "Could not paste the text group into a focused editable field"); return;
            }
            case "random_number": {
                int min = step.optInt("min_ms", step.optInt("min", 0));
                int max = step.optInt("max_ms", step.optInt("max", 100));
                min = clamp(min, -1000000000, 1000000000);
                max = clamp(max, min, 1000000000);
                long range = (long) max - (long) min + 1L;
                long generated = (long) min + (range <= 1L ? 0L : (long) Math.floor(random.nextDouble() * range));
                setStepVariable(step, step.optString("var_name", "random_number"), String.valueOf(generated), "number");
                completeStep(step, delay); return;
            }
            case "text_variable": {
                String name = step.optString("var_name", "text");
                String current = TaskStore.variable(this, name, "");
                String value = TaskStore.expandVariables(this, step.optString("value", ""));
                String operation = step.optString("operator", "set");
                String result = current;
                if ("append".equals(operation)) result = current + value;
                else if ("prepend".equals(operation)) result = value + current;
                else if ("uppercase".equals(operation)) result = current.toUpperCase(java.util.Locale.getDefault());
                else if ("lowercase".equals(operation)) result = current.toLowerCase(java.util.Locale.getDefault());
                else if ("trim".equals(operation)) result = current.trim();
                else if ("length".equals(operation)) { setStepVariable(step, name + "_length", String.valueOf(current.length()), "number"); result = current; }
                else result = value;
                setStepVariable(step, name, result, "string");
                completeStep(step, delay); return;
            }
            case "math_variable": {
                String name = step.optString("var_name", "counter");
                double current = parseDouble(TaskStore.variable(this, name, "0"), 0);
                double operand = parseDouble(TaskStore.expandVariables(this, step.optString("value", "1")), 1);
                String op = step.optString("operator", "add");
                double result = current;
                if ("subtract".equals(op)) result -= operand;
                else if ("multiply".equals(op)) result *= operand;
                else if ("divide".equals(op)) result = operand == 0 ? current : result / operand;
                else if ("set".equals(op)) result = operand;
                else result += operand;
                setStepVariable(step, name, trimNumber(result), "number");
                completeStep(step, delay); return;
            }
            case "set_text": case "paste_text": {
                boolean ok = setFocusedText(target, "paste_text".equals(type));
                afterCondition(step, ok, delay, "Could not set text · no editable field is focused or Android rejected the input");
                return;
            }
            case "set_clipboard": {
                ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                boolean ok = false;
                try { if (cm != null) { cm.setPrimaryClip(ClipData.newPlainText("Mila", target)); ok = true; } }
                catch (Exception ignored) { }
                afterCondition(step, ok, delay, "Could not write to the clipboard"); return;
            }
            case "copy_text": {
                AccessibilityNodeInfo node = findMatchingNode(step, target);
                String value = "";
                try { value = node == null ? "" : nodeLabel(node); }
                finally { recycleNode(node); }
                ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                boolean ok = false;
                try { if (cm != null && !value.isEmpty()) { cm.setPrimaryClip(ClipData.newPlainText("Mila", value)); ok = true; } }
                catch (Exception ignored) { }
                afterCondition(step, ok, delay, "Could not find text to copy or clipboard access failed"); return;
            }
            case "intent_uri": {
                if (!step.optBoolean("allow_intent_uri", false)) {
                    afterCondition(step, false, delay, "Intent URI has not been explicitly reviewed and approved"); return;
                }
                try {
                    Intent parsed = Intent.parseUri(target, Intent.URI_INTENT_SCHEME);
                    String action = parsed.getAction();
                    if (action != null && !Intent.ACTION_VIEW.equals(action)) {
                        afterCondition(step, false, delay, "Only Android VIEW Intent URIs are accepted"); return;
                    }
                    if (parsed.getSelector() != null || parsed.getClipData() != null) {
                        afterCondition(step, false, delay, "Intent selectors and clip data are not allowed"); return;
                    }
                    Uri data = parsed.getData();
                    String scheme = data == null ? "" : String.valueOf(data.getScheme()).toLowerCase(java.util.Locale.ROOT);
                    if (data == null || scheme.isEmpty() || "file".equals(scheme) || "content".equals(scheme)
                            || "javascript".equals(scheme) || "data".equals(scheme) || "blob".equals(scheme)
                            || "package".equals(scheme) || "android.resource".equals(scheme)) {
                        afterCondition(step, false, delay, "This Intent URI uses a blocked or unsupported data scheme"); return;
                    }
                    parsed.setAction(Intent.ACTION_VIEW);
                    parsed.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    if (parsed.resolveActivity(getPackageManager()) == null) {
                        afterCondition(step, false, delay, "No installed activity can handle this Intent URI"); return;
                    }
                    startActivity(parsed);
                    completeStep(step, Math.max(350, delay));
                } catch (Exception invalid) {
                    afterCondition(step, false, delay, "The reviewed Intent URI is malformed or could not be opened");
                }
                return;
            }
            case "reference_unsupported": {
                afterCondition(step, false, delay, step.optString("reference_warning", "This imported action is not supported by Mila yet"));
                return;
            }
            case "launch_app": {
                String packageName = target.trim();
                try {
                    Intent launch = getPackageManager().getLaunchIntentForPackage(packageName);
                    if (launch == null) { afterCondition(step, false, delay, "App not found · " + packageName); return; }
                    launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); startActivity(launch);
                    completeStep(step, Math.max(350, delay));
                } catch (Exception e) { afterCondition(step, false, delay, "Could not launch app · " + packageName); }
                return;
            }
            case "open_contacts": {
                try {
                    Intent contacts = new Intent(Intent.ACTION_VIEW, android.provider.ContactsContract.Contacts.CONTENT_URI);
                    contacts.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    startActivity(contacts);
                    completeStep(step, Math.max(350, delay));
                } catch (Exception error) {
                    afterCondition(step, false, delay, "Could not open contacts");
                }
                return;
            }
            case "open_url": {
                try {
                    Uri parsed = Uri.parse(target);
                    if (parsed.getScheme() == null || !("https".equalsIgnoreCase(parsed.getScheme()) || "http".equalsIgnoreCase(parsed.getScheme()))) {
                        afterCondition(step, false, delay, "Only valid HTTP or HTTPS URLs can be opened"); return;
                    }
                    Intent open = new Intent(Intent.ACTION_VIEW, parsed); open.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); startActivity(open);
                    completeStep(step, Math.max(350, delay));
                } catch (Exception e) { afterCondition(step, false, delay, "Could not open URL"); }
                return;
            }
            case "open_app_settings": {
                try { Intent settings = new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:" + target)); settings.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK); startActivity(settings); completeStep(step, Math.max(350, delay)); }
                catch (Exception e) { afterCondition(step, false, delay, "Could not open application settings"); }
                return;
            }
            case "back": runGlobalAction(GLOBAL_ACTION_BACK, delay, step, true, "Android rejected the Back action"); return;
            case "home": runGlobalAction(GLOBAL_ACTION_HOME, delay, step, true, "Android rejected the Home action"); return;
            case "recents": runGlobalAction(GLOBAL_ACTION_RECENTS, delay, step, true, "Android rejected the Recents action"); return;
            case "lock_screen": runGlobalAction(GLOBAL_ACTION_LOCK_SCREEN, delay, step, Build.VERSION.SDK_INT >= 28, "Lock screen needs Android 9 or later"); return;
            case "notifications_panel": runGlobalAction(GLOBAL_ACTION_NOTIFICATIONS, delay, step, true, "Could not open notification shade"); return;
            case "quick_settings": runGlobalAction(GLOBAL_ACTION_QUICK_SETTINGS, delay, step, true, "Could not open quick settings"); return;
            case "power_dialog": runGlobalAction(GLOBAL_ACTION_POWER_DIALOG, delay, step, true, "Could not open power menu"); return;
            case "split_screen": runGlobalAction(GLOBAL_ACTION_TOGGLE_SPLIT_SCREEN, delay, step, Build.VERSION.SDK_INT >= 24, "Split screen needs Android 7.0 or later"); return;
            case "take_screenshot": runGlobalAction(GLOBAL_ACTION_TAKE_SCREENSHOT, delay, step, Build.VERSION.SDK_INT >= 28, "System screenshot action needs Android 9 or later"); return;
            case "notification": afterCondition(step, sendUserNotification(step, target), delay, "Could not post the notification"); return;
            case "set_timer": {
                try {
                    Intent timer = new Intent(AlarmClock.ACTION_SET_TIMER)
                            .putExtra(AlarmClock.EXTRA_LENGTH, clamp(step.optInt("duration_seconds", 60), 1, 86400))
                            .putExtra(AlarmClock.EXTRA_SKIP_UI, false);
                    timer.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    if (timer.resolveActivity(getPackageManager()) == null) throw new IllegalStateException("No clock app can set a timer");
                    startActivity(timer); completeStep(step, Math.max(350, delay));
                } catch (Exception failure) { afterCondition(step, false, delay, "Could not open the system timer"); }
                return;
            }
            case "run_subtask": {
                JSONObject child = TaskStore.task(this, step.optString("task_id", ""));
                if (child == null || child.optJSONArray("steps") == null) { afterCondition(step, false, delay, "Subtask not found"); return; }
                if (!insertSubtask(child)) { afterCondition(step, false, delay, "Subtask nesting or expanded sequence limit reached"); return; }
                attachSubtaskSuccessActions(step);
                postRunnerAdvance(delay); return;
            }
            case "subtask_start": {
                int end = findMatchingSubtaskEnd(currentIndex + 1);
                if (end >= 0) subtaskEndIndices.add(end);
                else TaskStore.addHistory(this, "Subtask boundary is missing", runningId, "warning");
                completeStep(step, delay); return;
            }
            case "subtask_end": {
                if (!subtaskEndIndices.isEmpty() && subtaskEndIndices.get(subtaskEndIndices.size() - 1) == currentIndex)
                    subtaskEndIndices.remove(subtaskEndIndices.size() - 1);
                finishDeferredParentTrace(step, "success", "Subtask completed");
                completeStep(step, delay); return;
            }
            case "stop_subtask": case "interrupt_subtask": {
                if (subtaskEndIndices.isEmpty()) { afterCondition(step, false, delay, "There is no active subtask to stop"); return; }
                int end = subtaskEndIndices.remove(subtaskEndIndices.size() - 1);
                JSONObject endMarker = runningSteps == null ? null : runningSteps.optJSONObject(end);
                finishDeferredParentTrace(endMarker, "success", "Subtask stopped by an automation action");
                stepIndex = Math.min(runningSteps.length(), end + 1); cleanupInjectedSegmentsSkippedBy(stepIndex);
                pruneLoopFrames(stepIndex); pruneSubtaskFrames(stepIndex);
                completeStep(step, delay); return;
            }
            case "loop_jump": {
                if (loopFrames.isEmpty()) { afterCondition(step, false, delay, "There is no active loop to jump within"); return; }
                LoopFrame frame = loopFrames.get(loopFrames.size() - 1);
                if ("end".equalsIgnoreCase(target)) {
                    loopFrames.remove(loopFrames.size() - 1); stepIndex = Math.min(runningSteps.length(), frame.endIndex + 1);
                    cleanupInjectedSegmentsSkippedBy(stepIndex); pruneSubtaskFrames(stepIndex);
                } else {
                    stepIndex = frame.bodyStart;
                }
                completeStep(step, delay); return;
            }
            case "jump": {
                stepIndex = clamp(step.optInt("to_step", stepIndex), 0, runningSteps.length());
                cleanupInjectedSegmentsSkippedBy(stepIndex);
                pruneLoopFrames(stepIndex); pruneSubtaskFrames(stepIndex); completeStep(step, delay); return;
            }
            case "loop": {
                int end = findMatchingLoopEnd(currentIndex + 1);
                if (end < 0 || loopFrames.size() >= 24) { afterCondition(step, false, delay, "Loop is missing its end marker or exceeds the nesting limit"); return; }
                String loopVariable = step.optString("var_name", "loop_index");
                LoopFrame frame = new LoopFrame(currentIndex, end, clamp(step.optInt("count", 1), 1, 999), loopVariable);
                loopFrames.add(frame);
                TaskStore.setVariable(this, loopVariable, "1", "number", false);
                TaskStore.setVariable(this, "loop_count", String.valueOf(frame.total), "number", false);
                completeStep(step, delay); return;
            }
            case "loop_end": {
                if (!loopFrames.isEmpty() && loopFrames.get(loopFrames.size() - 1).endIndex == currentIndex) {
                    LoopFrame frame = loopFrames.get(loopFrames.size() - 1);
                    frame.remaining--;
                    if (frame.remaining > 0) { frame.iteration++; TaskStore.setVariable(this, frame.variableName, String.valueOf(frame.iteration), "number", false); stepIndex = frame.bodyStart; }
                    else loopFrames.remove(loopFrames.size() - 1);
                }
                completeStep(step, delay); return;
            }
            case "break_loop": {
                if (loopFrames.isEmpty()) { afterCondition(step, false, delay, "There is no active loop to break"); return; }
                LoopFrame frame = loopFrames.remove(loopFrames.size() - 1); stepIndex = Math.min(runningSteps.length(), frame.endIndex + 1);
                cleanupInjectedSegmentsSkippedBy(stepIndex); pruneLoopFrames(stepIndex); completeStep(step, delay); return;
            }
            case "continue_loop": {
                if (loopFrames.isEmpty()) { afterCondition(step, false, delay, "There is no active loop to continue"); return; }
                LoopFrame frame = loopFrames.get(loopFrames.size() - 1); stepIndex = frame.endIndex;
                cleanupInjectedSegmentsSkippedBy(stepIndex);
                completeStep(step, delay); return;
            }
            case "jump_group": {
                String wanted = target.isEmpty() ? step.optString("group_name", "") : target;
                int destination = -1;
                for (int i = stepIndex; i < runningSteps.length(); i++) { JSONObject candidate = runningSteps.optJSONObject(i); if (candidate != null && wanted.equals(candidate.optString("group_name"))) { destination = i; break; } }
                if (destination < 0) { afterCondition(step, false, delay, "Action group not found: " + wanted); return; }
                stepIndex = destination; cleanupInjectedSegmentsSkippedBy(stepIndex);
                pruneLoopFrames(stepIndex); pruneSubtaskFrames(stepIndex); completeStep(step, delay); return;
            }
            case "send_broadcast": {
                if (!step.optBoolean("allow_broadcast", false)) { afterCondition(step, false, delay, "Broadcast action requires explicit approval in the action editor"); return; }
                try {
                    Intent broadcast = new Intent(target);
                    String packageName = step.optString("package", "").trim(); if (!packageName.isEmpty()) broadcast.setPackage(packageName);
                    String rawExtras = TaskStore.expandVariables(this, step.optString("value", "{}"));
                    JSONObject extras = new JSONObject(rawExtras); java.util.Iterator<String> keys = extras.keys();
                    while (keys.hasNext()) { String key = keys.next(); Object value = extras.opt(key); if (value instanceof Boolean) broadcast.putExtra(key, (Boolean)value); else if (value instanceof Integer) broadcast.putExtra(key, (Integer)value); else if (value instanceof Long) broadcast.putExtra(key, (Long)value); else if (value instanceof Double) broadcast.putExtra(key, (Double)value); else if (value != null && value != JSONObject.NULL) broadcast.putExtra(key, String.valueOf(value)); }
                    sendBroadcast(broadcast); completeStep(step, delay);
                } catch (Exception invalid) { afterCondition(step, false, delay, "Broadcast action or extras are invalid"); }
                return;
            }
            case "stop": stopTask(step.optString("message", "Stopped by automation"), "stopped"); return;
            case "scroll": {
                AccessibilityNodeInfo node = findMatchingNode(step, target);
                boolean forward = !"backward".equals(step.optString("direction", "forward"));
                boolean moved = false;
                try { moved = node != null && node.performAction(forward ? AccessibilityNodeInfo.ACTION_SCROLL_FORWARD : AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD); }
                catch (Exception ignored) { moved = false; }
                finally { recycleNode(node); }
                if (!moved) dispatchLine(step.optInt("x", 540), step.optInt("y", 1200), step.optInt("x2", 540), step.optInt("y2", 500), clamp(step.optInt("duration_ms", 420), 100, 60000), delay, step);
                else completeStep(step, delay);
                return;
            }
            case "multi_tap": { dispatchMultiTap(step, delay); return; }
            case "double_tap": case "repeat_click": case "random_tap": {
                dispatchRepeatedTaps(step, delay); return;
            }
            case "area_click": {
                dispatchAreaTaps(step, delay); return;
            }
            case "multi_swipe": {
                dispatchMultiSwipe(step, delay); return;
            }
            case "long_press": {
                int pressX = actionCoordinate(step, "x_ratio", "x", true, 0);
                int pressY = actionCoordinate(step, "y_ratio", "y", false, 0);
                int platformLongPressMs = Math.max(1, android.view.ViewConfiguration.get(this).getLongPressTimeout());
                int pressDuration = clamp(Math.max(platformLongPressMs, step.optInt("duration_ms", platformLongPressMs)),
                        platformLongPressMs, 60000);
                dispatchLine(pressX, pressY, pressX, pressY, pressDuration, delay, step);
                return;
            }
            case "swipe":
                dispatchLine(step.optInt("x", 0), step.optInt("y", 0), step.optInt("x2", 0), step.optInt("y2", 0), Math.max(100, step.optInt("duration_ms", 400)), delay, step); return;
            case "tap": {
                int tapX = actionCoordinate(step, "x_ratio", "x", true, 0);
                int tapY = actionCoordinate(step, "y_ratio", "y", false, 0);
                dispatchLine(tapX, tapY, tapX, tapY, clamp(Math.max(40, step.optInt("duration_ms", 65)), 40, 60000), delay, step); return;
            }
            default:
                afterCondition(step, false, delay, "Unknown or unsupported action type: " + type); return;
        }
    }

    private void executeConditionalBranchGroup(JSONObject step, int delay) {
        JSONArray branches = step.optJSONArray("branches");
        JSONArray selectedActions = null;
        if (branches != null) {
            for (int i = 0; i < branches.length(); i++) {
                JSONObject branch = branches.optJSONObject(i);
                if (branch != null && evaluateConditionalBranch(branch)) {
                    selectedActions = branch.optJSONArray("actions");
                    break; // Reference behavior: execute the first matching branch only.
                }
            }
        }
        if (selectedActions == null) selectedActions = step.optJSONArray("else_actions");
        if (selectedActions != null && selectedActions.length() > 0) {
            if (!insertMicrotaskSteps(selectedActions)) {
                afterCondition(step, false, delay, "Selected conditional branch exceeds the inline action limit");
                return;
            }
            attachDeferredParentTraceToInsertedSegment(selectedActions.length(), step);
            postRunnerAdvance(delay);
        } else {
            completeStep(step, delay);
        }
    }

    private boolean evaluateConditionalBranch(JSONObject branch) {
        String type = branch.optString("condition_type", "text");
        String target = TaskStore.expandVariables(this, branch.optString("target", ""));
        String expected = TaskStore.expandVariables(this, branch.optString("expected", ""));
        String matchMode = branch.optString("match_mode", "contains");
        switch (type) {
            case "text": case "button":
                return hasMatchingNode(branch, target);
            case "variable": {
                String name = branch.optString("variable_name", "").trim();
                if (name.isEmpty()) return false;
                String actual = TaskStore.variable(this, name, "");
                return compare(actual, branch.optString("operator", "equals"), expected);
            }
            case "app": {
                AccessibilityNodeInfo root = getRootInActiveWindow();
                String pkg = root == null || root.getPackageName() == null ? "" : root.getPackageName().toString();
                recycleNode(root);
                return !target.isEmpty() && matches(pkg, target, matchMode);
            }
            case "page":
                return matchesCurrentPage(branch, target);
            case "time":
                return matchesTimeWindow(target, expected);
            case "element_checked": {
                AccessibilityNodeInfo node = findMatchingNode(branch, target); boolean result = false;
                try { result = node != null && node.isCheckable() && node.isChecked(); } finally { recycleNode(node); }
                return result;
            }
            case "element_enabled": {
                AccessibilityNodeInfo node = findMatchingNode(branch, target); boolean result = false;
                try { result = node != null && node.isEnabled(); } finally { recycleNode(node); }
                return result;
            }
            case "element_selected": {
                AccessibilityNodeInfo node = findMatchingNode(branch, target); boolean result = false;
                try { result = node != null && node.isSelected(); } finally { recycleNode(node); }
                return result;
            }
            default: return false;
        }
    }

    private void resumeAfterPrompt(JSONObject completedStep, int delay, String returnPackage) {
        Runnable continueTask = () -> completeStep(completedStep, delay);
        if (returnPackage != null && !returnPackage.isEmpty() && !returnPackage.equals(getPackageName())) {
            try {
                Intent launch = getPackageManager().getLaunchIntentForPackage(returnPackage);
                if (launch != null) {
                    launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
                    startActivity(launch);
                    postTimedCompletion(550L, continueTask);
                    return;
                }
            } catch (Exception ignored) { }
        }
        continueTask.run();
    }

    private String readBuiltInValue(String name) {
        if (name == null) return "";
        if ("button_text".equals(name) || "last_button_text".equals(name)) return currentButtonText();
        if ("timezone".equals(name)) return java.util.TimeZone.getDefault().getID();
        if ("orientation".equals(name)) {
            int orientation = getResources().getConfiguration().orientation;
            return orientation == android.content.res.Configuration.ORIENTATION_LANDSCAPE ? "landscape"
                    : (orientation == android.content.res.Configuration.ORIENTATION_PORTRAIT ? "portrait" : "undefined");
        }
        if ("is_charging".equals(name) || "battery_status".equals(name) || "battery_temperature".equals(name) || "battery_plugged".equals(name)) {
            try {
                Intent battery = registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
                if (battery == null) return "";
                int status = battery.getIntExtra("status", -1);
                if ("battery_status".equals(name)) return status == android.os.BatteryManager.BATTERY_STATUS_CHARGING ? "charging"
                        : (status == android.os.BatteryManager.BATTERY_STATUS_FULL ? "full"
                        : (status == android.os.BatteryManager.BATTERY_STATUS_DISCHARGING ? "discharging" : "unknown"));
                if ("battery_temperature".equals(name)) return String.valueOf(battery.getIntExtra("temperature", 0) / 10.0f);
                if ("battery_plugged".equals(name)) return String.valueOf(battery.getIntExtra("plugged", 0));
                return String.valueOf(status == android.os.BatteryManager.BATTERY_STATUS_CHARGING || status == android.os.BatteryManager.BATTERY_STATUS_FULL);
            } catch (Exception ignored) { return ""; }
        }
        if ("airplane_mode".equals(name)) {
            try { return String.valueOf(android.provider.Settings.Global.getInt(getContentResolver(), android.provider.Settings.Global.AIRPLANE_MODE_ON, 0) == 1); }
            catch (Exception ignored) { return "false"; }
        }
        if ("screen_interactive".equals(name)) {
            try { PowerManager power = (PowerManager) getSystemService(POWER_SERVICE); return String.valueOf(power != null && power.isInteractive()); }
            catch (Exception ignored) { return "false"; }
        }
        if ("wifi_enabled".equals(name)) {
            try { android.net.wifi.WifiManager wifi = (android.net.wifi.WifiManager) getApplicationContext().getSystemService(WIFI_SERVICE); return String.valueOf(wifi != null && wifi.isWifiEnabled()); }
            catch (Exception ignored) { return "false"; }
        }
        if ("network_connected".equals(name) || "network_transport".equals(name)) {
            try {
                android.net.ConnectivityManager cm = (android.net.ConnectivityManager) getSystemService(CONNECTIVITY_SERVICE);
                android.net.Network network = cm == null ? null : cm.getActiveNetwork();
                android.net.NetworkCapabilities caps = network == null || cm == null ? null : cm.getNetworkCapabilities(network);
                if ("network_connected".equals(name)) return String.valueOf(caps != null && caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET));
                if (caps == null) return "none";
                if (caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI)) return "wifi";
                if (caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR)) return "cellular";
                if (caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_ETHERNET)) return "ethernet";
                if (caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_VPN)) return "vpn";
                return "other";
            } catch (Exception ignored) { return "unknown"; }
        }
        return TaskStore.expandVariables(this, "${" + name + "}");
    }

    private void runGlobalAction(int action, int delay, JSONObject step, boolean supported, String message) {
        if (!supported) { afterCondition(step, false, delay, message); return; }
        boolean success = false;
        try { success = performGlobalAction(action); } catch (Exception ignored) { }
        if (!success) { afterCondition(step, false, delay, message); return; }
        completeStep(step, delay);
    }

    private boolean matchesCurrentPage(JSONObject step, String wantedPackage) {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;
        String pkg = root.getPackageName() == null ? "" : root.getPackageName().toString();
        String cls = root.getClassName() == null ? "" : root.getClassName().toString();
        boolean packageMatch = wantedPackage == null || wantedPackage.trim().isEmpty() || matches(pkg, wantedPackage.trim(), step.optString("match_mode", "equals"));
        String wantedClass = step.optString("description", "").trim();
        boolean classMatch = wantedClass.isEmpty() || matches(cls, wantedClass, step.optString("match_mode", "contains"));
        recycleNode(root);
        return packageMatch && classMatch;
    }

    private boolean matchesTimeWindow(String range, String daysRaw) {
        try {
            String[] parts = range.split("-", 2); if (parts.length != 2) return false;
            int start = parseClockMinutes(parts[0]), end = parseClockMinutes(parts[1]);
            Calendar now = Calendar.getInstance();
            int current = now.get(Calendar.HOUR_OF_DAY) * 60 + now.get(Calendar.MINUTE);
            int day = now.get(Calendar.DAY_OF_WEEK);
            boolean dayAllowed = daysRaw == null || daysRaw.trim().isEmpty();
            if (!dayAllowed) for (String d : daysRaw.split(",")) try { if (Integer.parseInt(d.trim()) == day) { dayAllowed = true; break; } } catch (Exception ignored) { }
            boolean timeAllowed = start <= end ? current >= start && current <= end : current >= start || current <= end;
            return dayAllowed && timeAllowed;
        } catch (Exception ignored) { return false; }
    }

    private int parseClockMinutes(String raw) {
        String[] p = raw.trim().split(":", 2); if (p.length != 2) throw new IllegalArgumentException("Invalid clock time");
        int h = Integer.parseInt(p[0]), m = Integer.parseInt(p[1]);
        if (h < 0 || h > 23 || m < 0 || m > 59) throw new IllegalArgumentException("Clock time out of range");
        return h * 60 + m;
    }

    private void attachDeferredParentTraceToInsertedSegment(int insertedActionCount, JSONObject parentStep) {
        if (runningSteps == null || parentStep == null || insertedActionCount < 1) return;
        int cleanupIndex = stepIndex + insertedActionCount;
        JSONObject cleanupMarker = runningSteps.optJSONObject(cleanupIndex);
        long parentTraceId = parentStep.optLong("__mila_trace_id", 0L);
        if (cleanupMarker == null || !"__mila_cleanup_injected".equals(cleanupMarker.optString("type")) || parentTraceId <= 0L) return;
        try { cleanupMarker.put("__mila_parent_trace_id", parentTraceId); } catch (Exception ignored) { }
    }

    private boolean insertMicrotaskSteps(JSONArray inline) {
        if (runningSteps == null || inline == null || inline.length() < 1 || inline.length() > 500) return false;
        if (runningSteps.length() + inline.length() + 1 > 10000 || stepIndex < 0 || stepIndex > runningSteps.length()) return false;
        int insertion = stepIndex;
        JSONArray additions = new JSONArray();
        for (int i = 0; i < inline.length(); i++) {
            JSONObject action = inline.optJSONObject(i);
            if (action == null || action.optString("type", "").trim().isEmpty()) return false;
            try { additions.put(new JSONObject(action.toString())); } catch (Exception invalid) { return false; }
        }
        return insertTemporarySegment(insertion, additions, "microtask");
    }

    /** Inserts an ephemeral action sequence with a cleanup marker so loops/repeats do not accumulate copies. */
    private boolean insertTemporarySegment(int insertion, JSONArray additions, String source) {
        if (runningSteps == null || additions == null || additions.length() == 0
                || insertion < 0 || insertion > runningSteps.length()) return false;
        int removeCount = additions.length() + 1; // user actions plus the cleanup marker
        if (runningSteps.length() + removeCount > 10000) return false;
        JSONArray merged = new JSONArray();
        for (int i = 0; i < insertion; i++) merged.put(runningSteps.opt(i));
        for (int i = 0; i < additions.length(); i++) merged.put(additions.opt(i));
        try {
            merged.put(new JSONObject().put("type", "__mila_cleanup_injected")
                    .put("remove_start", insertion).put("remove_count", removeCount)
                    .put("injection_source", source == null ? "sequence" : source));
        } catch (Exception invalid) { return false; }
        for (int i = insertion; i < runningSteps.length(); i++) merged.put(runningSteps.opt(i));
        adjustExistingInjectedSegmentsForInsert(insertion, removeCount);
        shiftExistingControlTargetsForInsert(insertion, removeCount);
        shiftFramesForInsert(insertion, removeCount);
        runningSteps = merged;
        return true;
    }

    /** Keeps enclosing temporary segments aware of nested insertions. */
    private void adjustExistingInjectedSegmentsForInsert(int insertion, int amount) {
        if (runningSteps == null || amount <= 0) return;
        for (int i = 0; i < runningSteps.length(); i++) {
            JSONObject marker = runningSteps.optJSONObject(i);
            if (marker == null) continue;
            String type = marker.optString("type", "");
            if (!"__mila_cleanup_injected".equals(type) && !"__mila_failure_resume".equals(type)) continue;
            int start = marker.optInt("remove_start", -1);
            int count = marker.optInt("remove_count", 0);
            if (start < 0 || count <= 0) continue;
            int end = start + count;
            try {
                if (insertion <= start) marker.put("remove_start", start + amount);
                else if (insertion < end) marker.put("remove_count", count + amount);
            } catch (Exception ignored) { }
        }
    }

    private void shiftFramesForInsert(int insertion, int amount) {
        for (LoopFrame frame : loopFrames) if (frame.endIndex >= insertion) frame.endIndex += amount;
        for (int i = 0; i < subtaskEndIndices.size(); i++)
            if (subtaskEndIndices.get(i) >= insertion) subtaskEndIndices.set(i, subtaskEndIndices.get(i) + amount);
    }

    private void shiftExistingControlTargetsForInsert(int insertion, int amount) {
        if (runningSteps == null || amount <= 0) return;
        for (int i = 0; i < runningSteps.length(); i++) {
            JSONObject item = runningSteps.optJSONObject(i);
            if (item == null) continue;
            shiftTargetField(item, "to_step", insertion, amount);
            shiftTargetField(item, "success_to_step", insertion, amount);
            shiftTargetField(item, "fail_to_step", insertion, amount);
        }
    }

    private void shiftTargetField(JSONObject item, String key, int insertion, int amount) {
        if (!item.has(key) || item.isNull(key)) return;
        int value = item.optInt(key, -1);
        if (value >= insertion) try { item.put(key, value + amount); } catch (Exception ignored) { }
    }

    private void cleanupInjectedSegment(JSONObject marker) {
        if (runningSteps == null || marker == null) return;
        int start = marker.optInt("remove_start", -1);
        int count = marker.optInt("remove_count", 0);
        removeInjectedRange(start, count);
    }

    private void cleanupInjectedSegmentsSkippedBy(int destination) {
        if (runningSteps == null) return;
        int safeDestination = clamp(destination, 0, runningSteps.length());
        int safety = 0;
        while (safety++ < 100) {
            boolean removed = false;
            for (int i = 0; i < Math.min(safeDestination, runningSteps.length()); i++) {
                JSONObject candidate = runningSteps.optJSONObject(i);
                if (candidate == null) continue;
                String markerType = candidate.optString("type", "");
                if (!"__mila_cleanup_injected".equals(markerType) && !"__mila_failure_resume".equals(markerType)) continue;
                int start = candidate.optInt("remove_start", -1);
                int count = candidate.optInt("remove_count", 0);
                if (start >= 0 && count > 0 && start + count - 1 == i) {
                    removeInjectedRange(start, count);
                    safeDestination = Math.max(0, safeDestination - count);
                    removed = true;
                    break;
                }
            }
            if (!removed) break;
        }
        stepIndex = clamp(safeDestination, 0, runningSteps.length());
    }

    private void removeInjectedRange(int start, int count) {
        if (runningSteps == null || start < 0 || count <= 0 || start >= runningSteps.length()) return;
        int safeCount = Math.min(count, runningSteps.length() - start);
        int endExclusive = start + safeCount;
        // Temporary-segment cleanup can skip a subtask end marker. Close its deferred
        // parent trace before deleting the marker, otherwise history stays "running".
        for (int i = start; i < endExclusive; i++) {
            JSONObject removed = runningSteps.optJSONObject(i);
            if (removed != null && removed.optLong("__mila_parent_trace_id", 0L) > 0L)
                finishDeferredParentTrace(removed, "interrupted", "Nested action sequence was skipped by control flow");
        }
        JSONArray merged = new JSONArray();
        for (int i = 0; i < runningSteps.length(); i++) {
            if (i < start || i >= endExclusive) merged.put(runningSteps.opt(i));
        }
        runningSteps = merged;
        for (int i = 0; i < runningSteps.length(); i++) {
            JSONObject marker = runningSteps.optJSONObject(i);
            if (marker == null) continue;
            String type = marker.optString("type", "");
            if (!"__mila_cleanup_injected".equals(type) && !"__mila_failure_resume".equals(type)) continue;
            int segmentStart = marker.optInt("remove_start", -1);
            int segmentCount = marker.optInt("remove_count", 0);
            if (segmentStart < 0 || segmentCount <= 0) continue;
            int segmentEnd = segmentStart + segmentCount;
            try {
                if (endExclusive <= segmentStart) marker.put("remove_start", Math.max(0, segmentStart - safeCount));
                else if (start >= segmentStart && endExclusive <= segmentEnd) marker.put("remove_count", Math.max(1, segmentCount - safeCount));
            } catch (Exception ignored) { }
        }
        int current = stepIndex;
        if (current >= endExclusive) current -= safeCount;
        else if (current > start) current = start;
        stepIndex = clamp(current, 0, runningSteps.length());
        for (LoopFrame frame : loopFrames) {
            if (frame.endIndex >= endExclusive) frame.endIndex -= safeCount;
            else if (frame.endIndex >= start) frame.endIndex = Math.max(frame.startIndex, start - 1);
        }
        for (int i = subtaskEndIndices.size() - 1; i >= 0; i--) {
            int index = subtaskEndIndices.get(i);
            if (index >= endExclusive) subtaskEndIndices.set(i, index - safeCount);
            else if (index >= start) subtaskEndIndices.remove(i);
        }
        for (int i = 0; i < runningSteps.length(); i++) {
            JSONObject item = runningSteps.optJSONObject(i);
            if (item == null) continue;
            remapTargetFieldAfterRemoval(item, "to_step", start, endExclusive, safeCount);
            remapTargetFieldAfterRemoval(item, "success_to_step", start, endExclusive, safeCount);
            remapTargetFieldAfterRemoval(item, "fail_to_step", start, endExclusive, safeCount);
        }
    }

    private void remapTargetFieldAfterRemoval(JSONObject item, String key, int start, int endExclusive, int amount) {
        if (!item.has(key) || item.isNull(key)) return;
        int value = item.optInt(key, -1);
        if (value >= endExclusive) try { item.put(key, value - amount); } catch (Exception ignored) { }
        else if (value >= start) try { item.put(key, start); } catch (Exception ignored) { }
    }

    @SuppressWarnings("deprecation")
    private void wakeScreen(JSONObject step, int delay) {
        try {
            PowerManager power = (PowerManager) getSystemService(POWER_SERVICE);
            if (power == null || power.isInteractive()) { completeStep(step, delay); return; }
            int flags = PowerManager.SCREEN_BRIGHT_WAKE_LOCK | PowerManager.ACQUIRE_CAUSES_WAKEUP | PowerManager.ON_AFTER_RELEASE;
            PowerManager.WakeLock wake = power.newWakeLock(flags, "MilaAgent:WakeScreen");
            wake.acquire(5000L);
            postTimedCompletion(900L, () -> {
                try { if (wake.isHeld()) wake.release(); } catch (Exception ignored) { }
                completeStep(step, delay);
            });
        } catch (Exception failure) {
            afterCondition(step, false, delay, "Android did not allow the display to wake");
        }
    }

    private void runOnlineRecognition(JSONObject step, String prompt, int delay) {
        final long generation = runGeneration;
        Bitmap frame = ScreenRecognition.frameCopy();
        if (frame == null) { afterCondition(step, false, delay, "Start screen capture and approve Android's screen-sharing prompt first"); return; }
        asyncOperationPending = true;
        try {
            recognitionExecutor.execute(() -> {
                JSONObject result = null; String failure = null;
                try { result = OnlineRecognitionClient.recognize(this, frame, prompt); }
                catch (Exception error) { failure = error.getMessage() == null ? "Remote recognition failed" : error.getMessage(); }
                finally { if (!frame.isRecycled()) frame.recycle(); }
                JSONObject response = result; String errorText = failure;
                executionHandler.post(() -> {
                if (!isCurrentRun(generation)) return;
                if (errorText != null || response == null) { afterCondition(step, false, delay, errorText == null ? "Remote recognition returned no result" : errorText); return; }
                boolean found = response.optBoolean("found", response.optBoolean("success", false));
                setStepVariable(step, step.optString("var_name", "remote_text"), response.optString("text", ""), "string");
                setStepVariable(step, "remote_found", String.valueOf(found), "boolean");
                setStepVariable(step, "remote_x", String.valueOf(response.optDouble("x", -1)), "number");
                setStepVariable(step, "remote_y", String.valueOf(response.optDouble("y", -1)), "number");
                setStepVariable(step, "remote_confidence", String.valueOf(response.optDouble("confidence", 0)), "number");
                afterCondition(step, found, delay, "Remote recognition did not find the requested target");
                });
            });
        } catch (java.util.concurrent.RejectedExecutionException rejected) {
            if (!frame.isRecycled()) frame.recycle();
            afterCondition(step, false, delay, "Remote recognition worker is unavailable");
        }
    }

    private void runHttpsRequest(JSONObject step, String target, int delay) {
        final long generation = runGeneration;
        final String variable = step.optString("var_name", "http_response");
        final String urlText = TaskStore.expandVariables(this, target);
        final String method = step.optString("http_method", "GET").trim().toUpperCase(Locale.ROOT);
        final String requestBody = TaskStore.expandVariables(this, step.optString("value", ""));
        final String headersText = TaskStore.expandVariables(this, step.optString("http_headers", "{}"));
        final String statusVariable = step.optString("status_var", "http_status").trim();
        if (urlText.isEmpty()) { afterCondition(step, false, delay, "HTTPS request URL is empty"); return; }
        if (!("GET".equals(method) || "POST".equals(method) || "PUT".equals(method) || "DELETE".equals(method))) {
            afterCondition(step, false, delay, "Unsupported HTTPS method · " + method); return;
        }
        asyncOperationPending = true;
        try {
        networkExecutor.execute(() -> {
            HttpURLConnection connection = null; String result = null; String error = null; int responseStatus = -1;
            try {
                URL url = new URL(urlText);
                if (!"https".equalsIgnoreCase(url.getProtocol())) throw new IllegalArgumentException("Only HTTPS requests are allowed");
                connection = (HttpURLConnection) url.openConnection();
                connection.setRequestMethod(method); connection.setConnectTimeout(8000); connection.setReadTimeout(10000);
                connection.setInstanceFollowRedirects(false); connection.setUseCaches(false);
                connection.setRequestProperty("Accept", "application/json, text/plain, */*");
                JSONObject headers = new JSONObject(headersText.isEmpty() ? "{}" : headersText);
                java.util.Iterator<String> headerKeys = headers.keys();
                while (headerKeys.hasNext()) {
                    String key = headerKeys.next(); Object rawValue = headers.opt(key);
                    String value = rawValue == null || rawValue == JSONObject.NULL ? "" : String.valueOf(rawValue);
                    if (key.trim().isEmpty() || key.length() > 100 || value.length() > 4000 || key.contains("\r") || key.contains("\n") || value.contains("\r") || value.contains("\n"))
                        throw new IllegalArgumentException("Request header is invalid");
                    connection.setRequestProperty(key, value);
                }
                if (("POST".equals(method) || "PUT".equals(method) || "DELETE".equals(method)) && !requestBody.isEmpty()) {
                    byte[] body = requestBody.getBytes(StandardCharsets.UTF_8);
                    if (body.length > 262144) throw new java.io.IOException("Request body exceeded 256 KB");
                    if (!connection.getRequestProperties().containsKey("Content-Type")) connection.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                    connection.setDoOutput(true);
                    try (OutputStream out = connection.getOutputStream()) { out.write(body); out.flush(); }
                }
                responseStatus = connection.getResponseCode();
                InputStream stream = responseStatus >= 200 && responseStatus < 400 ? connection.getInputStream() : connection.getErrorStream();
                if (stream != null) try (InputStream in = stream; ByteArrayOutputStream out = new ByteArrayOutputStream()) {
                    byte[] buffer = new byte[4096]; int n; int total = 0;
                    while ((n = in.read(buffer)) != -1) { total += n; if (total > 524288) throw new java.io.IOException("Response exceeded 512 KB"); out.write(buffer, 0, n); }
                    result = out.toString("UTF-8");
                } else result = "";
                if (responseStatus < 200 || responseStatus >= 300) throw new java.io.IOException("HTTP status " + responseStatus + ": " + result.substring(0, Math.min(180, result.length())));
            } catch (Exception e) { error = e.getMessage() == null ? "HTTPS request failed" : e.getMessage(); }
            finally { if (connection != null) connection.disconnect(); }
            final String output = result, failure = error; final int status = responseStatus;
            executionHandler.post(() -> {
                if (!isCurrentRun(generation)) return;
                if (!statusVariable.isEmpty() && status >= 0) setStepVariable(step, statusVariable, String.valueOf(status), "number");
                setStepVariable(step, variable, output == null ? "" : output, "string");
                if (failure != null) { afterCondition(step, false, delay, "HTTPS request failed · " + failure); return; }
                completeStep(step, delay);
            });
        });
        } catch (java.util.concurrent.RejectedExecutionException rejected) {
            afterCondition(step, false, delay, "HTTPS request worker is unavailable");
        }
    }

    /** Appends task-level completion actions and a terminal marker. On early failure, pending steps are discarded. */
    private boolean enqueueTaskEndActions(boolean success, String reason, String status) {
        if (taskEndActionsInserted || runningSteps == null) return false;
        JSONArray followups = success ? taskSuccessActions : taskFailureActions;
        if (followups == null || followups.length() == 0) return false;
        int valid = 0;
        for (int i = 0; i < followups.length(); i++) if (followups.optJSONObject(i) != null) valid++;
        if (valid == 0 || runningSteps.length() + valid + 1 > 2000) return false;
        JSONArray expanded = new JSONArray();
        int prefixEnd = Math.max(0, Math.min(stepIndex, runningSteps.length()));
        for (int i = 0; i < prefixEnd; i++) { JSONObject row = runningSteps.optJSONObject(i); if (row != null) expanded.put(row); }
        for (int i = 0; i < followups.length(); i++) {
            JSONObject row = followups.optJSONObject(i);
            if (row != null) try { expanded.put(new JSONObject(row.toString())); } catch (Exception ignored) { }
        }
        try {
            expanded.put(new JSONObject().put("type", "__mila_task_end_finish").put("status", status).put("reason", reason));
        } catch (Exception e) { return false; }
        runningSteps = expanded;
        stepIndex = prefixEnd;
        taskEndActionsInserted = true;
        postRunnerAdvance(0L);
        return true;
    }

    private String runtimeStepId(JSONObject step) {
        if (step == null) return "";
        String id = step.optString("__mila_runtime_step_id", "");
        if (!id.isEmpty()) return id;
        id = "s" + (++runtimeStepIdSequence);
        try { step.put("__mila_runtime_step_id", id); } catch (Exception ignored) { }
        return id;
    }

    private void clearRetryState(JSONObject step) {
        if (step == null) return;
        String id = step.optString("__mila_runtime_step_id", "");
        if (!id.isEmpty()) retryAttemptsByStep.remove(id);
    }

    private void startActionTrace(JSONObject step, int stepIndex, String type) {
        if (step == null || type == null || type.startsWith("__mila_") || executedActionDetails.length() >= 500) return;
        long traceId = ++actionTraceSequence;
        long elapsed = SystemClock.elapsedRealtime();
        try {
            step.put("__mila_trace_id", traceId);
            executedActionDetails.put(new JSONObject()
                    .put("trace_id", traceId)
                    .put("step", stepIndex + 1)
                    .put("type", type)
                    .put("label", MainActivity.actionLabelForType(type))
                    .put("time", System.currentTimeMillis())
                    .put("started_elapsed_ms", elapsed)
                    .put("result", "running"));
            activeActionTraceStep = step;
        } catch (Exception ignored) { }
    }

    private void finishActionTrace(JSONObject step, String result, String message) {
        if (step == null) return;
        long traceId = step.optLong("__mila_trace_id", 0L);
        if (traceId <= 0L) return;
        finishActionTraceById(traceId, result, message);
        step.remove("__mila_trace_id");
    }

    private void finishActionTraceById(long traceId, String result, String message) {
        if (traceId <= 0L) return;
        if (activeActionTraceStep != null && activeActionTraceStep.optLong("__mila_trace_id", -1L) == traceId)
            activeActionTraceStep = null;
        long elapsed = SystemClock.elapsedRealtime();
        for (int i = executedActionDetails.length() - 1; i >= 0; i--) {
            JSONObject detail = executedActionDetails.optJSONObject(i);
            if (detail == null || detail.optLong("trace_id", -1L) != traceId) continue;
            // A trace is terminal after its first result. This prevents Stop or a late
            // async callback from replacing an already recorded success/failure.
            if (!"running".equals(detail.optString("result", "running"))) break;
            try {
                detail.put("result", result == null ? "unknown" : result);
                detail.put("duration_ms", Math.max(0L, elapsed - detail.optLong("started_elapsed_ms", elapsed)));
                detail.remove("started_elapsed_ms");
                if (message != null && !message.trim().isEmpty()) detail.put("message", message.trim());
            } catch (Exception ignored) { }
            break;
        }
        if (activeActionTraceStep != null && activeActionTraceStep.optLong("__mila_trace_id", -1L) == traceId)
            activeActionTraceStep = null;
    }

    /** Close the deferred parent run_subtask trace when its inserted end marker is reached or skipped. */
    private void finishDeferredParentTrace(JSONObject endMarker, String result, String message) {
        if (endMarker == null) return;
        long parentTraceId = endMarker.optLong("__mila_parent_trace_id", 0L);
        if (parentTraceId <= 0L) return;
        finishActionTraceById(parentTraceId, result, message);
        endMarker.remove("__mila_parent_trace_id");
    }

    private void completeStep(JSONObject step, int delay) {
        if (singleActionMode) singleActionSucceeded = true;
        finishActionTrace(step, "success", "");
        asyncOperationPending = false;
        if (step != null) step.remove("__mila_before_delay_done");
        clearRetryState(step);
        if (advanceSuccessfulRepeat(step, delay)) return;
        if (insertConditionActions(step, true)) { postRunnerAdvance(delay); return; }
        postRunnerAdvance(delay);
    }

    /** Repeats a successfully completed action before its success follow-ups are inserted. */
    private boolean advanceSuccessfulRepeat(JSONObject step, int delay) {
        if (step == null || runningSteps == null) return false;
        int total = ActionRepeatPolicy.boundedTotal(step.optInt("repeat_count", 1));
        if (total <= 1) { clearActionRepeatState(step); return false; }
        int completed = ActionRepeatPolicy.completedAfterSuccess(step.optInt("__mila_repeat_completed", 0));
        int originalIndex = step.optInt("__mila_repeat_index", stepIndex - 1);
        if (ActionRepeatPolicy.shouldRepeat(completed, total) && originalIndex >= 0 && originalIndex < runningSteps.length()) {
            try { step.put("__mila_repeat_completed", completed); }
            catch (Exception ignored) { clearActionRepeatState(step); return false; }
            stepIndex = originalIndex;
            postRunnerAdvance(delay);
            return true;
        }
        clearActionRepeatState(step);
        return false;
    }

    private void clearActionRepeatState(JSONObject step) {
        if (step == null) return;
        step.remove("__mila_repeat_index");
        step.remove("__mila_repeat_completed");
    }

    private void afterCondition(JSONObject step, boolean success, int delay, String failMessage) {
        afterCondition(step, success, delay, failMessage, -1);
    }

    private void afterCondition(JSONObject step, boolean success, int delay, String failMessage, int retryIndexOverride) {
        if (singleActionMode) singleActionSucceeded = success;
        finishActionTrace(step, success ? "success" : "failed", success ? "" : failMessage);
        asyncOperationPending = false;
        if (step == null) { postRunnerAdvance(delay); return; }
        if (step != null) step.remove("__mila_before_delay_done");
        String retryKey = runtimeStepId(step);
        if (success) {
            clearRetryState(step);
            if (advanceSuccessfulRepeat(step, delay)) return;
        } else {
            clearActionRepeatState(step);
        }
        if (!success && !step.optBoolean("_failure_followups_consumed", false)
                && insertFailureFollowups(step, failMessage, delay)) return;
        if (success && insertConditionActions(step, true)) { postRunnerAdvance(delay); return; }
        if (!success) {
            String fail = step.optString("on_fail", "continue");
            if ("stop".equals(fail)) { stopTask(failMessage, "failed"); return; }
            if ("jump".equals(fail)) {
                stepIndex = clamp(step.optInt("fail_to_step", stepIndex), 0, runningSteps.length());
                cleanupInjectedSegmentsSkippedBy(stepIndex);
                pruneLoopFrames(stepIndex); pruneSubtaskFrames(stepIndex);
            }
            else if ("retry".equals(fail)) {
                int max = clamp(step.optInt("retry_count", 1), 0, 20);
                int attempts = retryAttemptsByStep.getOrDefault(retryKey, 0);
                if (attempts < max) {
                    retryAttemptsByStep.put(retryKey, attempts + 1);
                    if (!insertRetryActions(step, retryIndexOverride)) stepIndex--;
                    postRunnerAdvance(clamp(step.optInt("retry_delay_ms", 700), 100, 30000)); return;
                }
                retryAttemptsByStep.remove(retryKey);
            } else {
                retryAttemptsByStep.remove(retryKey);
            }
            if (step.optBoolean("log_failure", true)) {
                String screenshot = step.optBoolean("save_failure_screenshot", false) ? saveFailureScreenshot() : "";
                TaskStore.addHistory(this, failMessage, runningId, "warning", screenshot);
            }
        }
        postRunnerAdvance(delay);
    }

    /** Inserts failure follow-ups and a private continuation marker, then resumes normal failure policy. */
    private boolean insertFailureFollowups(JSONObject sourceStep, String message, int delay) {
        JSONArray followups = sourceStep.optJSONArray("on_failure_actions");
        if (followups == null || followups.length() == 0 || runningSteps == null) return false;
        int valid = 0; for (int i = 0; i < followups.length(); i++) if (followups.optJSONObject(i) != null) valid++;
        if (valid == 0 || runningSteps.length() + valid + 1 > 2000) return false;
        int insertion = stepIndex;
        int originalIndex = Math.max(0, insertion - 1);
        JSONArray expanded = new JSONArray();
        for (int i = 0; i < followups.length(); i++) {
            JSONObject row = followups.optJSONObject(i);
            if (row != null) try { expanded.put(new JSONObject(row.toString())); } catch (Exception ignored) { }
        }
        JSONObject consumed;
        try { consumed = new JSONObject(sourceStep.toString()).put("_failure_followups_consumed", true); }
        catch (Exception invalid) { return false; }
        int removeCount = valid + 1;
        JSONArray merged = new JSONArray();
        for (int i = 0; i < insertion; i++) merged.put(runningSteps.opt(i));
        for (int i = 0; i < expanded.length(); i++) merged.put(expanded.opt(i));
        try {
            merged.put(new JSONObject().put("type", "__mila_failure_resume").put("source_step", consumed)
                    .put("failure_message", message == null ? "Action failed" : message)
                    .put("delay_ms", delay).put("original_index", originalIndex)
                    .put("remove_start", insertion).put("remove_count", removeCount));
        } catch (Exception ignored) { return false; }
        for (int i = insertion; i < runningSteps.length(); i++) merged.put(runningSteps.opt(i));
        adjustExistingInjectedSegmentsForInsert(insertion, removeCount);
        shiftExistingControlTargetsForInsert(insertion, removeCount);
        shiftFramesForInsert(insertion, removeCount);
        runningSteps = merged;
        postRunnerAdvance(delay);
        return true;
    }

    /** Inserts user-authored success follow-up steps immediately after the current action. */
    private boolean insertConditionActions(JSONObject sourceStep, boolean success) {
        if (sourceStep == null || runningSteps == null) return false;
        JSONArray followups = sourceStep.optJSONArray(success ? "on_success_actions" : "on_failure_actions");
        if (followups == null || followups.length() == 0) return false;
        int valid = 0;
        for (int i = 0; i < followups.length(); i++) if (followups.optJSONObject(i) != null) valid++;
        if (valid == 0 || runningSteps.length() + valid > 2000) return false;
        int insertion = clamp(stepIndex, 0, runningSteps.length());
        JSONArray additions = new JSONArray();
        for (int i = 0; i < followups.length(); i++) {
            JSONObject item = followups.optJSONObject(i);
            if (item != null) try { additions.put(new JSONObject(item.toString())); } catch (Exception ignored) { }
        }
        return insertTemporarySegment(insertion, additions, success ? "action_success" : "action_failure");
    }

    /** Inserts optional user-authored actions before retrying the failed step. */
    private boolean insertRetryActions(JSONObject failedStep) { return insertRetryActions(failedStep, -1); }
    private boolean insertRetryActions(JSONObject failedStep, int retryIndexOverride) {
        JSONArray retries = failedStep.optJSONArray("retry_actions");
        if (retries == null || retries.length() == 0 || runningSteps == null) return false;
        int failedIndex = retryIndexOverride >= 0 ? clamp(retryIndexOverride, 0, runningSteps.length() - 1) : Math.max(0, stepIndex - 1);
        int valid = 0; for (int i = 0; i < retries.length(); i++) if (retries.optJSONObject(i) != null) valid++;
        if (valid == 0 || runningSteps.length() + valid > 2000) return false;
        JSONArray additions = new JSONArray();
        for (int i = 0; i < retries.length(); i++) {
            JSONObject s = retries.optJSONObject(i);
            if (s != null) try { additions.put(new JSONObject(s.toString())); } catch (Exception ignored) { }
        }
        int priorStepIndex = stepIndex;
        stepIndex = failedIndex;
        boolean inserted = insertTemporarySegment(failedIndex, additions, "retry_actions");
        if (!inserted) stepIndex = priorStepIndex;
        return inserted;
    }

    private void applyBranch(JSONObject step, boolean success) {
        int jump = step.optInt(success ? "success_to_step" : "fail_to_step", -1);
        if (jump >= 0) stepIndex = clamp(jump, 0, runningSteps.length());
        else {
            int skip = step.optInt(success ? "success_skip" : "fail_skip", success ? 0 : step.optInt("skip", 1));
            stepIndex = Math.min(runningSteps.length(), stepIndex + Math.max(0, skip));
        }
        cleanupInjectedSegmentsSkippedBy(stepIndex);
        pruneLoopFrames(stepIndex); pruneSubtaskFrames(stepIndex);
    }

    private void pruneSubtaskFrames(int destination) {
        while (!subtaskEndIndices.isEmpty() && destination > subtaskEndIndices.get(subtaskEndIndices.size() - 1)) {
            int endIndex = subtaskEndIndices.remove(subtaskEndIndices.size() - 1);
            JSONObject marker = runningSteps == null ? null : runningSteps.optJSONObject(endIndex);
            finishDeferredParentTrace(marker, "interrupted", "Control flow left the subtask before its end marker");
        }
    }

    private int findMatchingSubtaskEnd(int from) {
        int depth = 0;
        for (int i = Math.max(0, from); i < runningSteps.length(); i++) {
            JSONObject candidate = runningSteps.optJSONObject(i); if (candidate == null) continue;
            String type = candidate.optString("type");
            if ("subtask_start".equals(type)) depth++;
            else if ("subtask_end".equals(type)) { if (depth == 0) return i; depth--; }
        }
        return -1;
    }

    private int findMatchingLoopEnd(int from) {
        int depth = 0;
        for (int i = Math.max(0, from); i < runningSteps.length(); i++) {
            JSONObject candidate = runningSteps.optJSONObject(i); if (candidate == null) continue;
            String type = candidate.optString("type");
            if ("loop".equals(type)) depth++;
            else if ("loop_end".equals(type)) { if (depth == 0) return i; depth--; }
        }
        return -1;
    }

    private void pruneLoopFrames(int destination) {
        while (!loopFrames.isEmpty()) {
            LoopFrame frame = loopFrames.get(loopFrames.size() - 1);
            if (destination <= frame.startIndex || destination > frame.endIndex) loopFrames.remove(loopFrames.size() - 1);
            else break;
        }
    }

    private int[] recognitionRegion(JSONObject step, Bitmap frame) {
        JSONObject region = step.optJSONObject("recognition_region");
        if (region == null) return new int[]{step.optInt("x", 0), step.optInt("y", 0), step.optInt("width", 0), step.optInt("height", 0)};
        int displayWidth = frame.getWidth(), displayHeight = frame.getHeight();
        try {
            WindowManager wm = (WindowManager) getSystemService(WINDOW_SERVICE);
            if (wm != null) {
                android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
                wm.getDefaultDisplay().getRealMetrics(metrics);
                if (metrics.widthPixels > 0 && metrics.heightPixels > 0) { displayWidth = metrics.widthPixels; displayHeight = metrics.heightPixels; }
            }
        } catch (Exception ignored) { }
        double scaleX = frame.getWidth() / (double) Math.max(1, displayWidth);
        double scaleY = frame.getHeight() / (double) Math.max(1, displayHeight);
        int left = clamp((int) Math.floor(region.optInt("left", 0) * scaleX), 0, frame.getWidth() - 1);
        int top = clamp((int) Math.floor(region.optInt("top", 0) * scaleY), 0, frame.getHeight() - 1);
        int right = clamp((int) Math.ceil(region.optInt("right", displayWidth) * scaleX), left + 1, frame.getWidth());
        int bottom = clamp((int) Math.ceil(region.optInt("bottom", displayHeight) * scaleY), top + 1, frame.getHeight());
        return new int[]{left, top, right - left, bottom - top};
    }

    private void recognizeStep(JSONObject step, String type, int currentIndex, int delay) {
        final long generation = runGeneration;
        Bitmap frame = ScreenRecognition.frameCopy();
        if (frame == null) { afterCondition(step, false, delay, "Screen recognition needs screen-capture permission"); return; }
        asyncOperationPending = true;
        if ("if_ocr_text".equals(type) || "tap_ocr_text".equals(type) || "scan_text".equals(type)) {
            try {
            int[] ocrRegion = recognitionRegion(step, frame);
            ScreenRecognition.containsText(frame, "scan_text".equals(type) ? "" : TaskStore.expandVariables(this, step.optString("target", "")),
                    step.optString("recognition_script", "latin"), ocrRegion[0], ocrRegion[1], ocrRegion[2], ocrRegion[3], (matched, text, bounds, error) -> {
                if (!isCurrentRun(generation)) { if (!frame.isRecycled()) frame.recycle(); return; }
                if ("scan_text".equals(type)) {
                    setStepVariable(step, step.optString("var_name", "screen_text"), text == null ? "" : text, "string");
                    frame.recycle();
                    if (text == null || text.trim().isEmpty()) afterCondition(step, false, delay, "No visible text was detected");
                    else completeStep(step, delay);
                } else {
                    int x = bounds == null ? step.optInt("x", frame.getWidth() / 2) : bounds.centerX();
                    int y = bounds == null ? step.optInt("y", frame.getHeight() / 2) : bounds.centerY();
                    frame.recycle();
                    handleDetectionResult(step, type, currentIndex, matched, x, y, delay, "OCR text was not found" + (error == null ? "" : " · " + error));
                }
            });
            } catch (Exception failure) {
                if (!frame.isRecycled()) frame.recycle();
                afterCondition(step, false, delay, "OCR recognition could not start");
            }
            return;
        }
        try {
            recognitionExecutor.execute(() -> {
                boolean matched = false;
                int x = step.optInt("x", frame.getWidth() / 2), y = step.optInt("y", frame.getHeight() / 2);
                String failure = null;
                try {
                    if ("if_color".equals(type) || "tap_color".equals(type)) {
                        int[] region = recognitionRegion(step, frame);
                        int[] point = ScreenRecognition.findColorPoint(frame, step.optString("color", "#FFFFFF"), region[0], region[1], region[2], region[3], step.optInt("tolerance", 30));
                        matched = point != null;
                        if (point != null) { x = point[0]; y = point[1]; }
                        else { x = frame.getWidth() / 2; y = frame.getHeight() / 2; }
                    } else if ("if_image".equals(type) || "tap_image".equals(type)) {
                        int[] region = recognitionRegion(step, frame);
                        int[] center = ScreenRecognition.findImageCenter(this, frame, step.optString("image_uri", ""), region[0], region[1],
                                region[2], region[3], step.optDouble("threshold", 0.88),
                                step.optString("recognition_precision", TaskStore.recognitionPrecision(this)));
                        matched = center != null;
                        if (center != null) { x = center[0]; y = center[1]; }
                        else if (step.optInt("width", 0) <= 0 && step.optInt("height", 0) <= 0) { x = frame.getWidth() / 2; y = frame.getHeight() / 2; }
                    }
                } catch (Exception error) {
                    failure = error.getMessage() == null ? "Visual recognition raised an error" : error.getMessage();
                } finally {
                    if (!frame.isRecycled()) frame.recycle();
                }
                final boolean found = matched; final int tapX = x, tapY = y; final String errorText = failure;
                executionHandler.post(() -> {
                    if (!isCurrentRun(generation) || runningSteps == null) return;
                    if (errorText != null) { afterCondition(step, false, delay, "Visual recognition failed · " + errorText); return; }
                    handleDetectionResult(step, type, currentIndex, found, tapX, tapY, delay, "Visual recognition failed · " + type);
                });
            });
        } catch (java.util.concurrent.RejectedExecutionException rejected) {
            if (!frame.isRecycled()) frame.recycle();
            afterCondition(step, false, delay, "Recognition worker is unavailable");
        }
    }

    private void handleDetectionResult(JSONObject step, String type, int currentIndex, boolean matched,
                                       int x, int y, int delay, String failMessage) {
        String mode = step.optString("recognition_repeat_mode", "once");
        boolean repeating = "until_success".equals(mode) || "repeat_all_any".equals(mode) || "repeat_all_every".equals(mode);
        boolean finalMatched = matched;
        if (repeating) {
            long now = SystemClock.elapsedRealtime();
            if (recognitionRepeatStep != currentIndex) {
                recognitionRepeatStep = currentIndex; recognitionRepeatAttempts = 0;
                recognitionRepeatAnyMatched = false; recognitionRepeatEveryMatched = true; recognitionRepeatStartedAt = now;
            }
            recognitionRepeatAttempts++;
            recognitionRepeatAnyMatched |= matched;
            recognitionRepeatEveryMatched &= matched;
            if ("until_success".equals(mode) && !matched) {
                int timeout = clamp(step.optInt("timeout_ms", 10000), 250, 600000);
                if (now - recognitionRepeatStartedAt < timeout) {
                    stepIndex = currentIndex;
                    postPollAdvance(clamp(step.optInt("poll_ms", 500), 100, 10000));
                    return;
                }
                finalMatched = false;
            } else if ("repeat_all_any".equals(mode) || "repeat_all_every".equals(mode)) {
                int total = clamp(step.optInt("recognition_repeat_count", 3), 1, 50);
                if (recognitionRepeatAttempts < total) {
                    stepIndex = currentIndex;
                    postPollAdvance(clamp(step.optInt("poll_ms", 500), 100, 10000));
                    return;
                }
                finalMatched = "repeat_all_any".equals(mode) ? recognitionRepeatAnyMatched : recognitionRepeatEveryMatched;
            }
            recognitionRepeatStep = -1; recognitionRepeatAttempts = 0; recognitionRepeatStartedAt = 0L;
            recognitionRepeatAnyMatched = false; recognitionRepeatEveryMatched = true;
        }
        if (type.startsWith("tap_")) {
            if (finalMatched) {
                x += clamp(step.optInt("match_offset_x", 0), -5000, 5000);
                y += clamp(step.optInt("match_offset_y", 0), -5000, 5000);
                dispatchLine(x, y, x, y, 65, delay, step);
            }
            else afterCondition(step, false, delay, failMessage);
        } else if (type.startsWith("if_")) {
            applyBranch(step, finalMatched);
            if (!finalMatched) TaskStore.addHistory(this, failMessage, runningId, "warning");
            completeStep(step, delay);
        } else afterCondition(step, finalMatched, delay, failMessage);
    }

    private int actionCoordinate(JSONObject step, String ratioKey, String pixelKey, boolean horizontal, int fallback) {
        if (!step.has(ratioKey) || step.isNull(ratioKey)) return step.optInt(pixelKey, fallback);
        float ratio = (float) Math.max(0.0, Math.min(1.0, step.optDouble(ratioKey, 0.5)));
        try {
            android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
            android.view.WindowManager wm = (android.view.WindowManager) getSystemService(WINDOW_SERVICE);
            if (wm == null) return step.optInt(pixelKey, fallback);
            wm.getDefaultDisplay().getRealMetrics(metrics);
            int extent = horizontal ? metrics.widthPixels : metrics.heightPixels;
            return Math.max(0, Math.min(Math.max(0, extent - 1), Math.round(ratio * Math.max(1, extent - 1))));
        } catch (Exception ignored) {
            return step.optInt(pixelKey, fallback);
        }
    }

    private void dispatchAreaTaps(JSONObject step, int afterDelay) {
        int x1 = actionCoordinate(step, "x_ratio", "x", true, 0);
        int x2 = actionCoordinate(step, "x2_ratio", "x2", true, 1);
        int y1 = actionCoordinate(step, "y_ratio", "y", false, 0);
        int y2 = actionCoordinate(step, "y2_ratio", "y2", false, 1);
        int minX = Math.min(x1, x2);
        int maxX = Math.max(x1, x2);
        int minY = Math.min(y1, y2);
        int maxY = Math.max(y1, y2);
        if (maxX <= minX || maxY <= minY) { afterCondition(step, false, afterDelay, "Area click needs a non-empty screen rectangle"); return; }
        int configuredIntervalMs = clamp(step.optInt("interval_ms", 90), 20, 5000);
        int tapDurationMs = clamp(step.optInt("duration_ms", 45), 40, 60000);
        int intervalDelayMs = Math.max(0, configuredIntervalMs - tapDurationMs);
        dispatchAreaTapNext(step, minX, minY, maxX, maxY, clamp(step.optInt("count", 1), 1, 100),
                intervalDelayMs, afterDelay);
    }

    private void dispatchAreaTapNext(JSONObject step, int minX, int minY, int maxX, int maxY, int remaining, int interval, int afterDelay) {
        if (stopped || runningSteps == null || remaining <= 0) return;
        asyncOperationPending = true;
        int jitter = clamp(step.optInt("random_offset", 0), 0, 300);
        int x = Math.max(minX, Math.min(maxX,
                minX + random.nextInt(Math.max(1, maxX - minX + 1))
                        + (jitter == 0 ? 0 : random.nextInt(jitter * 2 + 1) - jitter)));
        int y = Math.max(minY, Math.min(maxY,
                minY + random.nextInt(Math.max(1, maxY - minY + 1))
                        + (jitter == 0 ? 0 : random.nextInt(jitter * 2 + 1) - jitter)));
        x = clampScreenCoordinate(x, true);
        y = clampScreenCoordinate(y, false);
        showGestureTrail(x, y, x, y, remaining == step.optInt("count", 1));
        Path path = new Path(); path.moveTo(x, y); path.lineTo(x, y);
        int tapDurationMs = clamp(step.optInt("duration_ms", 45), 40, 60000);
        GestureDescription gesture = new GestureDescription.Builder()
                .addStroke(new GestureDescription.StrokeDescription(path, 0, tapDurationMs)).build();
        final long generation = runGeneration;
        try {
            boolean accepted = dispatchGesture(gesture, new GestureResultCallback() {
                @Override public void onCompleted(GestureDescription g) {
                    if (!isCurrentRun(generation)) return;
                    if (remaining > 1) postTimedCompletion(interval, () -> dispatchAreaTapNext(step, minX, minY, maxX, maxY, remaining - 1, interval, afterDelay));
                    else completeStep(step, afterDelay);
                }
                @Override public void onCancelled(GestureDescription g) {
                    if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android cancelled an area-click tap");
                }
            }, executionHandler);
            if (!accepted && isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android rejected an area-click tap");
        } catch (Exception failure) {
            if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Could not dispatch area-click tap");
        }
    }

    private void dispatchRepeatedTaps(JSONObject step, int afterDelay) {
        int count = "double_tap".equals(step.optString("type")) ? 2 : clamp(step.optInt("count", 3), 1, 100);
        int x = actionCoordinate(step, "x_ratio", "x", true, 540), y = actionCoordinate(step, "y_ratio", "y", false, 960);
        int randomOffset = clamp(step.optInt("random_offset", 0), 0, 300);
        int configuredIntervalMs = clamp(step.optInt("interval_ms", 90), 20, 5000);
        int tapDurationMs = clamp(step.optInt("duration_ms", 45), 40, 60000);
        int interval = Math.max(0, configuredIntervalMs - tapDurationMs);
        if ("random_tap".equals(step.optString("type"))) {
            int x2 = step.optInt("x2", x + 1), y2 = step.optInt("y2", y + 1);
            x = x + (x2 <= x ? 0 : random.nextInt(x2 - x + 1));
            y = y + (y2 <= y ? 0 : random.nextInt(y2 - y + 1));
            count = 1;
        }
        dispatchTapAt(step, x, y, count, randomOffset, interval, afterDelay);
    }

    private void dispatchTapAt(JSONObject step, int x, int y, int count, int randomOffset, int interval, int afterDelay) {
        if (stopped || count <= 0) return;
        asyncOperationPending = true;
        int px = clampScreenCoordinate(x + (randomOffset == 0 ? 0 : random.nextInt(randomOffset * 2 + 1) - randomOffset), true);
        int py = clampScreenCoordinate(y + (randomOffset == 0 ? 0 : random.nextInt(randomOffset * 2 + 1) - randomOffset), false);
        showGestureTrail(px, py, px, py, true);
        Path path = new Path(); path.moveTo(px, py); path.lineTo(px, py);
        int tapDurationMs = clamp(step.optInt("duration_ms", 45), 40, 60000);
        GestureDescription gesture = new GestureDescription.Builder()
                .addStroke(new GestureDescription.StrokeDescription(path, 0, tapDurationMs)).build();
        final long generation = runGeneration;
        try {
            boolean accepted = dispatchGesture(gesture, new GestureResultCallback() {
                @Override public void onCompleted(GestureDescription g) {
                    if (!isCurrentRun(generation)) return;
                    if (count > 1) postTimedCompletion(interval, () -> dispatchTapAt(step, x, y, count - 1, randomOffset, interval, afterDelay));
                    else completeStep(step, afterDelay);
                }
                @Override public void onCancelled(GestureDescription g) {
                    if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android cancelled the tap gesture");
                }
            }, executionHandler);
            if (!accepted && isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android rejected the tap gesture");
        } catch (Exception failure) {
            if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Could not dispatch the tap gesture");
        }
    }


    private void dispatchMultiTap(JSONObject step, int afterDelay) {
        asyncOperationPending = true;
        JSONArray recordedFingers = step.optJSONArray("fingers");
        JSONArray points = step.optJSONArray("points");
        GestureDescription.Builder builder = new GestureDescription.Builder();
        int strokeCount = 0;
        if (recordedFingers != null && recordedFingers.length() > 0) {
            android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
            try { windowManager.getDefaultDisplay().getRealMetrics(metrics); } catch (Exception ignored) { }
            int targetWidth = Math.max(1, metrics.widthPixels);
            int targetHeight = Math.max(1, metrics.heightPixels);
            int sourceWidth = Math.max(1, step.optInt("screen_width_px", targetWidth));
            int sourceHeight = Math.max(1, step.optInt("screen_height_px", targetHeight));
            for (int i = 0; i < Math.min(10, recordedFingers.length()); i++) {
                JSONObject finger = recordedFingers.optJSONObject(i);
                JSONArray fingerPoints = finger == null ? null : finger.optJSONArray("points");
                JSONObject point = fingerPoints == null ? null : fingerPoints.optJSONObject(0);
                if (point == null) continue;
                int px = Math.max(0, Math.min(targetWidth - 1,
                        Math.round(point.optInt("x", 0) * (targetWidth / (float) sourceWidth))));
                int py = Math.max(0, Math.min(targetHeight - 1,
                        Math.round(point.optInt("y", 0) * (targetHeight / (float) sourceHeight))));
                int down = clamp(finger.optInt("down_ms", 0), 0, 59950);
                int duration = clamp(finger.optInt("duration_ms", 55), 45, 60000 - down);
                showGestureTrail(px, py, px, py, strokeCount == 0);
                Path path = new Path(); path.moveTo(px, py); path.lineTo(px, py);
                try {
                    builder.addStroke(new GestureDescription.StrokeDescription(path, down, duration));
                    strokeCount++;
                } catch (Exception invalidStroke) { }
            }
        } else if (points != null && points.length() > 0) {
            for (int i = 0; i < Math.min(points.length(), 10); i++) {
                JSONObject point = points.optJSONObject(i);
                if (point == null) continue;
                int px = clampScreenCoordinate(point.optInt("x", 0), true);
                int py = clampScreenCoordinate(point.optInt("y", 0), false);
                showGestureTrail(px, py, px, py, strokeCount == 0);
                Path path = new Path(); path.moveTo(px, py); path.lineTo(px, py);
                builder.addStroke(new GestureDescription.StrokeDescription(path, 0, 55));
                strokeCount++;
            }
        } else {
            int x = clampScreenCoordinate(step.optInt("x", 500), true);
            int y = clampScreenCoordinate(step.optInt("y", 800), false);
            int x3 = clampScreenCoordinate(step.optInt("x3", 650), true);
            int y3 = clampScreenCoordinate(step.optInt("y3", 800), false);
            showGestureTrail(x, y, x, y, true); showGestureTrail(x3, y3, x3, y3, false);
            Path first = new Path(); first.moveTo(x, y); first.lineTo(x, y);
            builder.addStroke(new GestureDescription.StrokeDescription(first, 0, 55));
            Path second = new Path(); second.moveTo(x3, y3); second.lineTo(x3, y3);
            builder.addStroke(new GestureDescription.StrokeDescription(second, 0, 55));
            strokeCount = 2;
        }
        if (strokeCount == 0) { afterCondition(step, false, afterDelay, "Multi-tap has no valid touch points"); return; }
        final long generation = runGeneration;
        try {
            boolean accepted = dispatchGesture(builder.build(), new GestureResultCallback() {
                @Override public void onCompleted(GestureDescription g) { if (isCurrentRun(generation)) completeStep(step, afterDelay); }
                @Override public void onCancelled(GestureDescription g) { if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android cancelled the multi-touch tap"); }
            }, executionHandler);
            if (!accepted && isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android rejected the multi-touch tap");
        } catch (Exception e) { if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Could not dispatch the multi-touch tap"); }
    }

    private void dispatchMultiSwipe(JSONObject step, int afterDelay) {
        asyncOperationPending = true;
        JSONArray fingers = step.optJSONArray("fingers");
        if (fingers == null || fingers.length() == 0) {
            dispatchLine(step.optInt("x", 0), step.optInt("y", 0), step.optInt("x2", 0), step.optInt("y2", 0),
                    clamp(step.optInt("duration_ms", 400), 100, 60000), afterDelay, step);
            return;
        }
        GestureDescription gesture = buildMultiSwipeGesture(step);
        if (gesture == null) { afterCondition(step, false, afterDelay, "Multi-finger swipe has no valid touch paths"); return; }
        final long generation = runGeneration;
        try {
            boolean accepted = dispatchGesture(gesture, new GestureResultCallback() {
                @Override public void onCompleted(GestureDescription g) { if (isCurrentRun(generation)) completeStep(step, afterDelay); }
                @Override public void onCancelled(GestureDescription g) { if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android cancelled the multi-finger swipe"); }
            }, executionHandler);
            if (!accepted && isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Android rejected the multi-finger swipe");
        } catch (Exception e) { if (isCurrentRun(generation)) afterCondition(step, false, afterDelay, "Could not dispatch the multi-finger swipe"); }
    }

    private void dispatchLine(int sx, int sy, int ex, int ey, int duration, int afterDelay) { dispatchLine(sx, sy, ex, ey, duration, afterDelay, null); }

    private int clampScreenCoordinate(int coordinate, boolean horizontal) {
        try {
            android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
            android.view.WindowManager wm = (android.view.WindowManager) getSystemService(WINDOW_SERVICE);
            if (wm != null) {
                wm.getDefaultDisplay().getRealMetrics(metrics);
                int extent = horizontal ? metrics.widthPixels : metrics.heightPixels;
                if (extent > 0) return clamp(coordinate, 0, extent - 1);
            }
        } catch (Exception ignored) { }
        return Math.max(0, coordinate);
    }

    private void dispatchLine(int sx, int sy, int ex, int ey, int duration, int afterDelay, JSONObject sourceStep) {
        if (stopped) return;
        asyncOperationPending = true;
        sx = clampScreenCoordinate(sx, true); ex = clampScreenCoordinate(ex, true);
        sy = clampScreenCoordinate(sy, false); ey = clampScreenCoordinate(ey, false);
        showGestureTrail(sx, sy, ex, ey, true);
        Path path = new Path(); path.moveTo(sx, sy); path.lineTo(ex, ey);
        int safeDuration = clamp(duration, 1, 60000);
        GestureDescription gesture = new GestureDescription.Builder().addStroke(new GestureDescription.StrokeDescription(path, 0, safeDuration)).build();
        final long generation = runGeneration;
        try {
            boolean accepted = dispatchGesture(gesture, new GestureResultCallback() {
                @Override public void onCompleted(GestureDescription g) {
                    if (!isCurrentRun(generation)) return;
                    if (sourceStep != null) completeStep(sourceStep, afterDelay);
                    else { asyncOperationPending = false; postRunnerAdvance(afterDelay); }
                }
                @Override public void onCancelled(GestureDescription g) {
                    if (!isCurrentRun(generation)) return;
                    if (sourceStep != null) afterCondition(sourceStep, false, afterDelay, "Android cancelled the touch gesture");
                    else stopTask("Android cancelled a recorded touch gesture", "failed");
                }
            }, executionHandler);
            if (!accepted && isCurrentRun(generation)) {
                if (sourceStep != null) afterCondition(sourceStep, false, afterDelay, "Android rejected the touch gesture");
                else stopTask("Android rejected a recorded touch gesture", "failed");
            }
        } catch (Exception failure) {
            if (!isCurrentRun(generation)) return;
            if (sourceStep != null) afterCondition(sourceStep, false, afterDelay, "Could not dispatch the touch gesture");
            else stopTask("Could not dispatch a recorded touch gesture", "failed");
        }
    }

    private void recycleNode(AccessibilityNodeInfo node) {
        if (node == null) return;
        try { node.recycle(); } catch (Exception ignored) { }
    }

    private boolean hasMatchingNode(JSONObject step, String target) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        boolean found = node != null;
        recycleNode(node);
        return found;
    }

    /** Returns an owned copy; every node created while traversing the accessibility tree is released. */
    private AccessibilityNodeInfo findMatchingNode(JSONObject step, String target) {
        JSONArray referenceButtons = step == null ? null : step.optJSONArray("reference_or_button_criteria");
        if (referenceButtons != null) return findReferenceButtonNode(step, referenceButtons);
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return null;
        AccessibilityNodeInfo selected = null;
        ArrayList<AccessibilityNodeInfo> nodes = new ArrayList<>();
        nodes.add(root);
        try {
            String viewId = step.optString("view_id", "");
            String description = step.optString("description", target);
            String wantedPackage = TaskStore.expandVariables(this, step.optString("target_package", "")).trim();
            String wantedClass = TaskStore.expandVariables(this, step.optString("target_class", "")).trim();
            String activePackage = root.getPackageName() == null ? "" : root.getPackageName().toString();
            if (!wantedPackage.isEmpty() && !wantedPackage.equals(activePackage)) return null;
            String exact = step.optString("match_mode", "contains");
            int wantedIndex = clamp(step.optInt("match_index", 0), 0, 500);
            int matchCount = 0;
            for (int i = 0; i < nodes.size() && i < 600; i++) {
                AccessibilityNodeInfo node = nodes.get(i);
                if (node == null) continue;
                try {
                    boolean visible = node.isVisibleToUser();
                    CharSequence nodeText = node.getText();
                    CharSequence nodeDesc = node.getContentDescription();
                    String text = nodeText == null ? "" : nodeText.toString();
                    String desc = nodeDesc == null ? "" : nodeDesc.toString();
                    String id = safeViewId(node);
                    CharSequence classValue = node.getClassName();
                    String className = classValue == null ? "" : classValue.toString();
                    boolean classMatches = wantedClass.isEmpty() || wantedClass.equals(className);
                    boolean idMatches = !viewId.isEmpty() && id.equals(viewId);
                    boolean textMatches = !target.isEmpty() && matches(text, target, exact);
                    boolean descMatches = !description.isEmpty() && matches(desc, description, exact);
                    if (visible && classMatches && (idMatches || textMatches || descMatches)) {
                        if (matchCount++ == wantedIndex) {
                            selected = AccessibilityNodeInfo.obtain(node);
                            break;
                        }
                    }
                    for (int childIndex = 0; childIndex < node.getChildCount() && nodes.size() < 600; childIndex++) {
                        AccessibilityNodeInfo child = node.getChild(childIndex);
                        if (child != null) nodes.add(child);
                    }
                } catch (Exception ignored) { }
            }
            if (selected == null && !target.isEmpty()) {
                List<AccessibilityNodeInfo> matches = null;
                try {
                    matches = root.findAccessibilityNodeInfosByText(target);
                    if (matches != null && wantedIndex >= 0 && wantedIndex < matches.size())
                        selected = AccessibilityNodeInfo.obtain(matches.get(wantedIndex));
                } catch (Exception ignored) { }
                finally {
                    if (matches != null) for (AccessibilityNodeInfo match : matches) recycleNode(match);
                }
            }
        } catch (Exception ignored) {
            recycleNode(selected);
            selected = null;
        } finally {
            for (AccessibilityNodeInfo node : nodes) recycleNode(node);
        }
        return selected;
    }


    /**
     * Reproduces the data-backed part of AutoClicker+'s button matcher: package, class,
     * text/description/resource-id, selected rectangle and ordered result index. The
     * matcher never falls back to a text-only click when a reference criteria list exists.
     */
    private AccessibilityNodeInfo findReferenceButtonNode(JSONObject step, JSONArray criteriaList) {
        if (criteriaList == null || criteriaList.length() == 0) return null;
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return null;
        ArrayList<AccessibilityNodeInfo> nodes = new ArrayList<>();
        nodes.add(AccessibilityNodeInfo.obtain(root));
        AccessibilityNodeInfo selected = null;
        String activePackage = root.getPackageName() == null ? "" : root.getPackageName().toString();
        android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
        int screenWidth = getResources().getDisplayMetrics().widthPixels;
        int screenHeight = getResources().getDisplayMetrics().heightPixels;
        try {
            WindowManager wm = (WindowManager) getSystemService(WINDOW_SERVICE);
            if (wm != null && wm.getDefaultDisplay() != null) {
                wm.getDefaultDisplay().getRealMetrics(metrics);
                if (metrics.widthPixels > 0 && metrics.heightPixels > 0) {
                    screenWidth = metrics.widthPixels;
                    screenHeight = metrics.heightPixels;
                }
            }
        } catch (Exception ignored) { }

        JSONObject deviceInfo = step.optJSONObject("reference_device_info");
        int sourceWidth = deviceInfo == null ? screenWidth : deviceInfo.optInt("width", screenWidth);
        int sourceHeight = deviceInfo == null ? screenHeight : deviceInfo.optInt("height", screenHeight);
        if (deviceInfo != null && deviceInfo.optBoolean("isLandscape", false) && screenWidth < screenHeight) {
            int swap = sourceWidth; sourceWidth = sourceHeight; sourceHeight = swap;
        }

        try {
            for (int criteriaIndex = 0; criteriaIndex < criteriaList.length() && selected == null; criteriaIndex++) {
                if (criteriaIndex > 0) {
                    for (AccessibilityNodeInfo previous : nodes) recycleNode(previous);
                    nodes.clear();
                    nodes.add(AccessibilityNodeInfo.obtain(root));
                }
                JSONObject criterion = criteriaList.optJSONObject(criteriaIndex);
                if (criterion == null) continue;
                String wantedPackage = TaskStore.expandVariables(this, criterion.optString("packageName", "")).trim();
                if (!wantedPackage.isEmpty() && !wantedPackage.equals(activePackage)) continue;
                String wantedClass = TaskStore.expandVariables(this, criterion.optString("className", "")).trim();
                String wantedText = TaskStore.expandVariables(this, criterion.optString("text", ""));
                String wantedDescription = TaskStore.expandVariables(this, criterion.optString("desc", ""));
                String wantedId = TaskStore.expandVariables(this, criterion.optString("id", ""));
                if (wantedText.isEmpty() && wantedDescription.isEmpty() && wantedId.isEmpty()
                        && wantedClass.isEmpty() && criterion.optString("rectFlatten", "").trim().isEmpty()) continue;
                boolean fullMatch = criterion.optBoolean("isFullMatch", true);
                int sourceIndex = ReferenceButtonMatcher.resultIndex(criterion.optInt("clickIndex", 1));
                int[] expectedRect = null;
                String rectRaw = criterion.optString("rectFlatten", "").trim();
                if (!rectRaw.isEmpty()) {
                    expectedRect = ReferenceButtonMatcher.parseRect(rectRaw);
                    if (expectedRect == null) continue;
                    expectedRect = ReferenceButtonMatcher.scaleRect(expectedRect, sourceWidth, sourceHeight, screenWidth, screenHeight);
                }
                int[] searchRect = null;
                String searchRaw = criterion.optString("recognizeRectFlatten", "").trim();
                if (!searchRaw.isEmpty()) {
                    searchRect = ReferenceButtonMatcher.parseRect(searchRaw);
                    if (searchRect == null) continue;
                    searchRect = ReferenceButtonMatcher.scaleRect(searchRect, sourceWidth, sourceHeight, screenWidth, screenHeight);
                }
                int matchedIndex = 0;
                for (int i = 0; i < nodes.size() && i < 600; i++) {
                    AccessibilityNodeInfo node = nodes.get(i);
                    if (node == null) continue;
                    try {
                        if (node.isVisibleToUser()) {
                            CharSequence nodeTextValue = node.getText();
                            CharSequence nodeDescriptionValue = node.getContentDescription();
                            String nodeText = nodeTextValue == null ? "" : nodeTextValue.toString();
                            String nodeDescription = nodeDescriptionValue == null ? "" : nodeDescriptionValue.toString();
                            String nodeId = safeViewId(node);
                            CharSequence nodeClassValue = node.getClassName();
                            String nodeClass = nodeClassValue == null ? "" : nodeClassValue.toString();
                            boolean labelOk = ReferenceButtonMatcher.matchesCriterion(nodeText, nodeDescription, nodeId, nodeClass,
                                    wantedText, wantedDescription, wantedId, wantedClass, fullMatch);
                            Rect bounds = new Rect();
                            node.getBoundsInScreen(bounds);
                            int centerX = bounds.centerX(), centerY = bounds.centerY();
                            boolean rectOk = expectedRect == null || ReferenceButtonMatcher.pointInside(centerX, centerY, expectedRect, dp(10));
                            boolean searchOk = searchRect == null || ReferenceButtonMatcher.pointInside(centerX, centerY, searchRect, 0);
                            if (labelOk && rectOk && searchOk
                                    && bounds.width() > 0 && bounds.height() > 0) {
                                if (matchedIndex++ == sourceIndex) {
                                    selected = AccessibilityNodeInfo.obtain(node);
                                    break;
                                }
                            }
                        }
                        for (int childIndex = 0; childIndex < node.getChildCount() && nodes.size() < 600; childIndex++) {
                            AccessibilityNodeInfo child = node.getChild(childIndex);
                            if (child != null) nodes.add(child);
                        }
                    } catch (Exception ignored) { }
                }
            }
        } catch (Exception ignored) {
            recycleNode(selected);
            selected = null;
        } finally {
            for (AccessibilityNodeInfo node : nodes) recycleNode(node);
            recycleNode(root);
        }
        return selected;
    }

    private int dp(float value) {
        return Math.max(1, Math.round(value * getResources().getDisplayMetrics().density));
    }

    private boolean longClickMatchingNode(JSONObject step, String target) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        AccessibilityNodeInfo current = node;
        boolean success = false;
        try {
            for (int depth = 0; current != null && depth < 6; depth++) {
                if (current.isLongClickable() && current.performAction(AccessibilityNodeInfo.ACTION_LONG_CLICK)) {
                    success = true;
                    break;
                }
                AccessibilityNodeInfo parent = current.getParent();
                if (current != node) recycleNode(current);
                current = parent;
            }
            return success;
        } catch (Exception ignored) { return false; }
        finally { if (current != null && current != node) recycleNode(current); recycleNode(node); }
    }

    private boolean setMatchingNodeText(JSONObject step, String target, String value) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        if (node == null) return false;
        try {
            Bundle args = new Bundle();
            args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, value);
            if (node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args)) return true;
            AccessibilityNodeInfo parent = node.getParent();
            try { return parent != null && parent.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args); }
            finally { recycleNode(parent); }
        } catch (Exception ignored) { return false; }
        finally { recycleNode(node); }
    }

    private boolean setMatchingNodeChecked(JSONObject step, String target, boolean desired) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        if (node == null) return false;
        try {
            if (!node.isCheckable()) return false;
            if (node.isChecked() == desired) return true;
            return node.performAction(AccessibilityNodeInfo.ACTION_CLICK);
        } catch (Exception ignored) { return false; }
        finally { recycleNode(node); }
    }

    private boolean performMatchingNodeAction(JSONObject step, String target, int action, Bundle args) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        if (node == null) return false;
        try {
            if (node.performAction(action, args)) return true;
            AccessibilityNodeInfo parent = node.getParent();
            try { return parent != null && parent.performAction(action, args); }
            finally { recycleNode(parent); }
        } catch (Exception ignored) { return false; }
        finally { recycleNode(node); }
    }

    private boolean copyMatchingNodeText(JSONObject step, String target) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        if (node == null) return false;
        try {
            CharSequence content = node.getText();
            if (content == null || content.length() == 0) content = node.getContentDescription();
            if (content == null || content.length() == 0) return false;
            ClipboardManager manager = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
            if (manager == null) return false;
            manager.setPrimaryClip(ClipData.newPlainText("Mila matched text", content));
            return true;
        } catch (Exception ignored) { return false; }
        finally { recycleNode(node); }
    }

    private void dispatchClickMatchingNode(JSONObject step, String target, int delay) {
        AccessibilityNodeInfo node = findMatchingNode(step, target);
        if (node == null) {
            afterCondition(step, false, delay, "Could not find matching button or text");
            return;
        }
        AccessibilityNodeInfo current = node;
        boolean clicked = false;
        Rect bounds = new Rect();
        try {
            for (int depth = 0; current != null && depth < 6; depth++) {
                if (current.isClickable() && current.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                    clicked = true;
                    break;
                }
                AccessibilityNodeInfo parent = current.getParent();
                if (current != node) recycleNode(current);
                current = parent;
            }
            if (!clicked) node.getBoundsInScreen(bounds);
        } catch (Exception ignored) { }
        finally {
            if (current != null && current != node) recycleNode(current);
            recycleNode(node);
        }
        if (clicked) { completeStep(step, delay); return; }
        if (bounds.width() > 0 && bounds.height() > 0) {
            dispatchLine(bounds.centerX(), bounds.centerY(), bounds.centerX(), bounds.centerY(), 55, delay, step);
            return;
        }
        if (step.optBoolean("record_fallback", false)) {
            int x = actionCoordinate(step, "x_ratio", "x", true, -1);
            int y = actionCoordinate(step, "y_ratio", "y", false, -1);
            if (x >= 0 && y >= 0) { dispatchLine(x, y, x, y, 55, delay, step); return; }
        }
        afterCondition(step, false, delay, "The matched element has no clickable action or usable screen bounds");
    }

    private boolean setFocusedText(String value, boolean paste) {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return false;
        AccessibilityNodeInfo field = null;
        try {
            field = root.findFocus(AccessibilityNodeInfo.FOCUS_INPUT);
            if (field == null || !field.isEditable()) return false;
            if (paste) {
                ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
                if (cm == null) return false;
                try { cm.setPrimaryClip(ClipData.newPlainText("Mila", value)); }
                catch (Exception failure) { return false; }
                try { return field.performAction(AccessibilityNodeInfo.ACTION_PASTE); }
                catch (Exception failure) { return false; }
            }
            Bundle args = new Bundle();
            args.putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, value);
            try { return field.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, args); }
            catch (Exception failure) { return false; }
        } finally {
            recycleNode(field);
            recycleNode(root);
        }
    }

    /** Focuses and pastes into the zero-based editable-field index supplied by a CMmBK text group. */
    private boolean pasteTextAtEditableIndex(String value, int wantedIndex) {
        AccessibilityNodeInfo field = findEditableNode(clamp(wantedIndex, 0, 500));
        if (field == null) return false;
        try {
            field.performAction(AccessibilityNodeInfo.ACTION_FOCUS);
            ClipboardManager cm = (ClipboardManager) getSystemService(CLIPBOARD_SERVICE);
            if (cm == null) return false;
            cm.setPrimaryClip(ClipData.newPlainText("Mila", value));
            return field.performAction(AccessibilityNodeInfo.ACTION_PASTE);
        } catch (Exception failure) {
            return false;
        } finally {
            recycleNode(field);
        }
    }

    private void attachSubtaskSuccessActions(JSONObject parentStep) {
        if (parentStep == null || runningSteps == null) return;
        JSONArray actions = parentStep.optJSONArray("on_success_actions");
        long parentTraceId = parentStep.optLong("__mila_trace_id", 0L);
        int depth = 0;
        for (int i = stepIndex; i < runningSteps.length(); i++) {
            JSONObject row = runningSteps.optJSONObject(i); if (row == null) continue;
            String type = row.optString("type");
            if ("subtask_start".equals(type)) depth++;
            else if ("subtask_end".equals(type)) {
                if (depth == 0) continue;
                depth--;
                if (depth == 0) {
                    try {
                        if (actions != null && actions.length() > 0) row.put("on_success_actions", new JSONArray(actions.toString()));
                        if (parentTraceId > 0L) row.put("__mila_parent_trace_id", parentTraceId);
                    } catch (Exception ignored) { }
                    return;
                }
            }
        }
    }

    private boolean insertSubtask(JSONObject child) {
        JSONArray childSteps = child.optJSONArray("steps"); if (childSteps == null || subtaskInsertions >= 40) return false;
        int repeats = clamp(child.optInt("repeat", 1), 1, 20);
        int contentCount = 0; for (int i = 0; i < childSteps.length(); i++) if (childSteps.optJSONObject(i) != null) contentCount++;
        int addedCount = 2 + contentCount * repeats;
        if (runningSteps.length() + addedCount + 1 > 2000) return false;
        int insertionAt = stepIndex;
        JSONArray additions = new JSONArray();
        try { additions.put(new JSONObject().put("type", "subtask_start").put("subtask_name", child.optString("name", "Subtask"))); }
        catch (Exception ignored) { return false; }
        for (int r = 0; r < repeats; r++) for (int i = 0; i < childSteps.length(); i++) {
            JSONObject action = childSteps.optJSONObject(i);
            if (action != null) try { additions.put(new JSONObject(action.toString())); } catch (Exception ignored) { }
        }
        try { additions.put(new JSONObject().put("type", "subtask_end")); } catch (Exception ignored) { return false; }
        boolean inserted = insertTemporarySegment(insertionAt, additions, "subtask:" + child.optString("id", ""));
        if (inserted) subtaskInsertions++;
        return inserted;
    }

    private boolean sendUserNotification(JSONObject step, String text) {
        try {
            if (Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) {
                TaskStore.addHistory(this, "Notification skipped · notification permission is not granted", runningId, "warning");
                return false;
            }
            boolean sound = step != null && step.optBoolean("sound", false);
            boolean vibrate = step != null && step.optBoolean("vibrate", false);
            String channel = "mila_user_actions_" + (sound ? "s" : "") + (vibrate ? "v" : "");
            android.app.NotificationManager manager = (android.app.NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (manager == null) return false;
            if (Build.VERSION.SDK_INT >= 26) {
                android.app.NotificationChannel c = new android.app.NotificationChannel(channel, "Mila action notifications", android.app.NotificationManager.IMPORTANCE_DEFAULT);
                if (sound) c.setSound(android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_NOTIFICATION), new android.media.AudioAttributes.Builder().setUsage(android.media.AudioAttributes.USAGE_NOTIFICATION).build());
                else c.setSound(null, null);
                c.enableVibration(vibrate); if (vibrate) c.setVibrationPattern(new long[]{0, 150, 100, 150});
                manager.createNotificationChannel(c);
            }
            android.app.Notification.Builder builder = Build.VERSION.SDK_INT >= 26 ? new android.app.Notification.Builder(this, channel) : new android.app.Notification.Builder(this);
            builder.setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(step.optString("title", "Mila automation")).setContentText(text).setAutoCancel(true);
            if (Build.VERSION.SDK_INT < 26) {
                if (sound) builder.setSound(android.media.RingtoneManager.getDefaultUri(android.media.RingtoneManager.TYPE_NOTIFICATION));
                if (vibrate) builder.setVibrate(new long[]{0, 150, 100, 150});
            }
            manager.notify((int) (System.currentTimeMillis() & 0x7fffffff), builder.build());
            return true;
        } catch (Exception ignored) { return false; }
    }


    private String saveFailureScreenshot() {
        Bitmap frame = ScreenRecognition.frameCopy(); if (frame == null) return "";
        File dir = new File(getFilesDir(), "failure_screenshots");
        if (!dir.exists() && !dir.mkdirs()) { frame.recycle(); return ""; }
        File file = new File(dir, "mila-failure-" + System.currentTimeMillis() + ".jpg");
        try (FileOutputStream out = new FileOutputStream(file)) {
            frame.compress(Bitmap.CompressFormat.JPEG, 78, out); out.flush(); return file.getAbsolutePath();
        } catch (Exception ignored) { return ""; }
        finally { frame.recycle(); }
    }

    /** Store the final frame locally for an opted-in run-history entry. */
    private String saveRunScreenshot() {
        Bitmap frame = ScreenRecognition.frameCopy();
        if (frame == null) return "";
        File dir = new File(getFilesDir(), "run_screenshots");
        if (!dir.exists() && !dir.mkdirs()) { frame.recycle(); return ""; }
        File file = new File(dir, "mila-run-result-" + System.currentTimeMillis() + ".jpg");
        try (FileOutputStream out = new FileOutputStream(file)) {
            if (!frame.compress(Bitmap.CompressFormat.JPEG, 78, out)) { file.delete(); return ""; }
            out.flush();
            pruneRunScreenshots(dir, 40);
            return file.getAbsolutePath();
        } catch (Exception ignored) {
            if (file.exists()) file.delete();
            return "";
        } finally { frame.recycle(); }
    }

    private void pruneRunScreenshots(File dir, int keep) {
        File[] files = dir.listFiles((parent, name) -> name.startsWith("mila-run-result-") && name.endsWith(".jpg"));
        if (files == null || files.length <= keep) return;
        java.util.Arrays.sort(files, java.util.Comparator.comparingLong(File::lastModified).reversed());
        for (int i = keep; i < files.length; i++) {
            try { files[i].delete(); } catch (Exception ignored) { }
        }
    }

    private void startRecording() {
        if (!TaskStore.recordActionsEnabled(this)) { toast("Action recording is disabled in Settings"); return; }
        recording = true; recordingStartedElapsedAtMs = SystemClock.elapsedRealtime(); recordedSteps = new JSONArray();
        rawTouchRecording = TaskStore.rawTouchRecordingEnabled(this);
        rawRecordingPaused = false; rawRecordingHasEditableFocus = false;
        recordedInputCounter = 0; lastRecordedInputKey = ""; lastRecordedPackage = ""; inputRecordedForFocus = false;
        String currentPackage = lastForegroundPackage;
        try {
            if (currentPackage != null && !currentPackage.isEmpty() && !currentPackage.equals(getPackageName())) {
                recordedSteps.put(new JSONObject().put("type", "launch_app").put("target", currentPackage).put("delay_ms", 500));
                lastRecordedPackage = currentPackage;
            }
        } catch (Exception ignored) { }
        TaskStore.addHistory(this, "Recording started", runningId, "recording");
        if (rawTouchRecording) {
            // Keep the mini controller above the capture surface so the user can still
            // expand Mila, pause/stop, open pickers or access settings while recording.
            removeOverlay();
            showRawTouchCaptureOverlay();
            showOverlay();
            toast("Touch recording is active · gestures replay into the app · text and password contents are not stored");
        } else {
            if (!isFloatingOverlayShown()) showOverlay();
            toast("Recording accessible clicks, long presses, scrolls and safe text prompts · no password values");
        }
    }

    private void stopRecording() {
        if (!recording) return;
        boolean usedRawTouchRecording = rawTouchRecording;
        recording = false; recordingStartedElapsedAtMs = 0L;
        rawTouchRecording = false; rawRecordingPaused = false; rawRecordingHasEditableFocus = false;
        if (rawTouchOverlay != null) { rawTouchOverlay.dismiss(); rawTouchOverlay = null; }
        if (flutterRecordingOverlayHost != null) { flutterRecordingOverlayHost.destroy(); flutterRecordingOverlayHost = null; }
        try {
            if (recordedSteps.length() > 0) {
                JSONObject task = new JSONObject(); task.put("id", "recorded-" + System.currentTimeMillis());
                task.put("name", "Recorded automation"); task.put("repeat", 1); task.put("steps", recordedSteps);
                task.put("recording_mode", usedRawTouchRecording ? "raw_touch_and_accessibility_events" : "accessibility_events");
                task.put("created_at", System.currentTimeMillis()); task.put("updated_at", System.currentTimeMillis());
                TaskStore.saveTask(this, task); TaskStore.addHistory(this, "Recording saved · " + recordedSteps.length() + " actions", task.optString("id"), "success");
                toast("Saved " + recordedSteps.length() + " recorded actions");
            } else toast("No accessible actions were captured");
        } catch (Exception ignored) { toast("Could not save recording"); }
        if (!isFloatingOverlayShown() && windowManager != null) showOverlay();
    }

    private void ensureFlutterRecordingOverlayHost() {
        if (flutterRecordingOverlayHost != null) return;
        flutterRecordingOverlayHost = new MilaFlutterOverlayHost(this,
                (action, arguments) -> handleFlutterRecordingAction(action));
    }

    private Map<String, Object> rawRecordingOverlayState() {
        Map<String, Object> state = new HashMap<>();
        state.put("paused", rawRecordingPaused);
        state.put("captureEnabled", !rawRecordingPaused && !rawRecordingHasEditableFocus);
        state.put("count", countRecordedTouchGestures());
        long elapsed = recordingStartedElapsedAtMs > 0L
                ? Math.max(0L, SystemClock.elapsedRealtime() - recordingStartedElapsedAtMs) : 0L;
        state.put("elapsedSeconds", elapsed / 1000L);
        MilaTheme.Palette palette = MilaTheme.load(this);
        state.put("accent", palette.accent);
        state.put("panel", palette.panel);
        state.put("panelInk", palette.panelInk);
        return state;
    }

    private void showRawTouchCaptureOverlay() {
        if (!recording || !rawTouchRecording || windowManager == null) return;
        if (rawTouchOverlay != null) rawTouchOverlay.dismiss();
        rawTouchOverlay = new RawTouchCaptureOverlay(this, windowManager, new RawTouchCaptureOverlay.Listener() {
            @Override public void onGestureCaptured(JSONObject gesture) { replayCapturedTouchGesture(gesture); }
        });
        rawTouchOverlay.showCaptureOnly();
        ensureFlutterRecordingOverlayHost();
        try {
            int screenWidthDp = Math.max(280, Math.round(getResources().getDisplayMetrics().widthPixels
                    / getResources().getDisplayMetrics().density) - 12);
            flutterRecordingOverlayHost.show("recording", rawRecordingOverlayState(),
                    Math.min(420, screenWidthDp), 68, 0, 18);
        } catch (Exception failure) {
            if (rawTouchOverlay != null) { rawTouchOverlay.dismiss(); rawTouchOverlay = null; }
            if (flutterRecordingOverlayHost != null) { flutterRecordingOverlayHost.destroy(); flutterRecordingOverlayHost = null; }
            stopRecording();
            toast("Could not open the Flutter recording controls");
            return;
        }
        refreshRawTouchCaptureAvailability();
    }

    private void handleFlutterRecordingAction(String action) {
        if ("rawUndo".equals(action)) {
            undoLastRecordedTouchGesture();
        } else if ("rawPause".equals(action)) {
            rawRecordingPaused = !rawRecordingPaused;
            if (rawTouchOverlay != null) rawTouchOverlay.setPaused(rawRecordingPaused);
            refreshRawTouchCaptureAvailability();
        } else if ("rawStop".equals(action)) {
            stopRecording();
        }
    }

    private int countRecordedTouchGestures() {
        int count = 0;
        for (int i = 0; i < recordedSteps.length(); i++) {
            JSONObject step = recordedSteps.optJSONObject(i);
            if (step != null && step.optBoolean("raw_touch_recording", false)) count++;
        }
        return count;
    }

    private void refreshRawTouchCaptureAvailability() {
        boolean captureEnabled = !rawRecordingPaused && !rawRecordingHasEditableFocus;
        if (rawTouchOverlay != null) {
            rawTouchOverlay.setPaused(rawRecordingPaused);
            rawTouchOverlay.setCaptureEnabled(captureEnabled);
        }
        if (flutterRecordingOverlayHost != null && flutterRecordingOverlayHost.isShown()) {
            flutterRecordingOverlayHost.update(rawRecordingOverlayState());
        }
    }

    private void undoLastRecordedTouchGesture() {
        for (int i = recordedSteps.length() - 1; i >= 0; i--) {
            JSONObject step = recordedSteps.optJSONObject(i);
            if (step != null && step.optBoolean("raw_touch_recording", false)) {
                recordedSteps.remove(i);
                refreshRawTouchCaptureAvailability();
                toast("Removed the last recorded touch gesture");
                return;
            }
        }
        toast("There is no recorded touch gesture to undo");
    }

    private void replayCapturedTouchGesture(JSONObject step) {
        if (!recording || step == null) return;
        try { step.put("source_package", lastForegroundPackage == null ? "" : lastForegroundPackage); }
        catch (Exception ignored) { }
        GestureDescription gesture = buildMultiSwipeGesture(step);
        if (gesture == null) { toast("Could not replay that touch gesture · repeat it"); showRawTouchCaptureOverlay(); return; }
        if (rawTouchOverlay != null) { rawTouchOverlay.dismiss(); rawTouchOverlay = null; }
        if (flutterRecordingOverlayHost != null) flutterRecordingOverlayHost.hide();
        final boolean[] finished = {false};
        GestureResultCallback callback = new GestureResultCallback() {
            private void finish(boolean success) {
                if (finished[0]) return;
                finished[0] = true;
                if (!recording) return;
                if (success) {
                    recordedSteps.put(step);
                    lastRecordedPackage = step.optString("source_package", lastRecordedPackage);
                } else toast("Android did not accept the recorded gesture · repeat it");
                showRawTouchCaptureOverlay();
            }
            @Override public void onCompleted(GestureDescription description) { finish(true); }
            @Override public void onCancelled(GestureDescription description) { finish(false); }
        };
        try {
            if (!dispatchGesture(gesture, callback, handler)) {
                if (recording) { toast("Android rejected the recorded gesture · repeat it"); showRawTouchCaptureOverlay(); }
            }
        } catch (Exception rejected) {
            if (recording) { toast("Could not replay the recorded gesture · repeat it"); showRawTouchCaptureOverlay(); }
        }
    }

    private GestureDescription buildMultiSwipeGesture(JSONObject step) {
        JSONArray fingers = step == null ? null : step.optJSONArray("fingers");
        if (fingers == null || fingers.length() == 0) return null;
        android.util.DisplayMetrics metrics = new android.util.DisplayMetrics();
        try { windowManager.getDefaultDisplay().getRealMetrics(metrics); } catch (Exception ignored) { }
        int targetWidth = Math.max(1, metrics.widthPixels);
        int targetHeight = Math.max(1, metrics.heightPixels);
        // Older editor-created multi-swipe actions store absolute current-screen coordinates.
        // Raw recordings carry their original dimensions so they can be scaled to another device.
        int sourceWidth = Math.max(1, step.optInt("screen_width_px", targetWidth));
        int sourceHeight = Math.max(1, step.optInt("screen_height_px", targetHeight));
        GestureDescription.Builder builder = new GestureDescription.Builder();
        int strokes = 0;
        for (int i = 0; i < Math.min(10, fingers.length()); i++) {
            JSONObject finger = fingers.optJSONObject(i);
            if (finger == null) continue;
            JSONArray points = finger.optJSONArray("points");
            Path path = new Path();
            boolean started = false;
            if (points != null && points.length() > 0) {
                for (int p = 0; p < Math.min(180, points.length()); p++) {
                    JSONObject point = points.optJSONObject(p);
                    if (point == null) continue;
                    float x = Math.max(0, Math.min(targetWidth - 1, Math.round(point.optInt("x", 0) * (targetWidth / (float)sourceWidth))));
                    float y = Math.max(0, Math.min(targetHeight - 1, Math.round(point.optInt("y", 0) * (targetHeight / (float)sourceHeight))));
                    if (!started) { path.moveTo(x, y); started = true; } else path.lineTo(x, y);
                }
                if (started && points.length() == 1) {
                    JSONObject point = points.optJSONObject(0);
                    if (point != null) {
                        float x = Math.max(0, Math.min(targetWidth - 1, Math.round(point.optInt("x", 0) * (targetWidth / (float)sourceWidth))));
                        float y = Math.max(0, Math.min(targetHeight - 1, Math.round(point.optInt("y", 0) * (targetHeight / (float)sourceHeight))));
                        path.lineTo(x, y);
                    }
                }
            } else {
                int sx = Math.max(0, Math.min(targetWidth - 1, Math.round(finger.optInt("x", 0) * (targetWidth / (float)sourceWidth))));
                int sy = Math.max(0, Math.min(targetHeight - 1, Math.round(finger.optInt("y", 0) * (targetHeight / (float)sourceHeight))));
                int ex = Math.max(0, Math.min(targetWidth - 1, Math.round(finger.optInt("x2", sx) * (targetWidth / (float)sourceWidth))));
                int ey = Math.max(0, Math.min(targetHeight - 1, Math.round(finger.optInt("y2", sy) * (targetHeight / (float)sourceHeight))));
                path.moveTo(sx, sy); path.lineTo(ex, ey); started = true;
            }
            if (!started) continue;
            int down = clamp(finger.optInt("down_ms", 0), 0, 59950);
            int duration = clamp(finger.optInt("duration_ms", step.optInt("duration_ms", 400)), 45, 60000 - down);
            try { builder.addStroke(new GestureDescription.StrokeDescription(path, down, duration)); strokes++; }
            catch (Exception invalidStroke) { }
        }
        if (strokes == 0) return null;
        try { return builder.build(); } catch (Exception invalid) { return null; }
    }

    private boolean evaluateTaskSuccessCondition() {
        if (successCheckVariable.isEmpty() && ("variable".equals(successCheckType) || successCheckType.isEmpty())) return true;
        if (successCheckValue == null || successCheckValue.trim().isEmpty()) return false;
        if ("page_text".equals(successCheckType)) return compare(collectPageText(), successCheckOperator, TaskStore.expandVariables(this, successCheckValue));
        if ("foreground_app".equals(successCheckType)) {
            AccessibilityNodeInfo root = getRootInActiveWindow();
            String pkg = root == null || root.getPackageName() == null ? "" : root.getPackageName().toString();
            recycleNode(root);
            return compare(pkg, successCheckOperator, TaskStore.expandVariables(this, successCheckValue));
        }
        return compare(TaskStore.variable(this, successCheckVariable, ""), successCheckOperator, TaskStore.expandVariables(this, successCheckValue));
    }

    private JSONArray getChoiceOptions(JSONObject step) throws Exception {
        if (step != null && step.optBoolean("use_variable_options", false)) {
            String sourceName = step.optString("choice_source_variable", "").trim();
            if (sourceName.isEmpty()) sourceName = step.optString("var_name", "");
            JSONObject variable = TaskStore.variableObject(this, sourceName);
            if (variable == null) return null;
            JSONArray declaredOptions = variable.optJSONArray("options");
            if (declaredOptions != null) return declaredOptions;
            try {
                String encodedOptions = TaskStore.expandVariables(this, variable.optString("value", "[]"));
                return new JSONArray(encodedOptions);
            } catch (Exception invalidOptions) {
                return null;
            }
        }
        return new JSONArray(TaskStore.expandVariables(this, step == null ? "[]" : step.optString("value", "[]")));
    }

    private AccessibilityNodeInfo findEditableNode(int wantedIndex) {
        AccessibilityNodeInfo root = getRootInActiveWindow();
        if (root == null) return null;
        ArrayList<AccessibilityNodeInfo> queue = new ArrayList<>();
        queue.add(root);
        AccessibilityNodeInfo selected = null;
        int editableIndex = 0;
        try {
            for (int i = 0; i < queue.size() && i < 800; i++) {
                AccessibilityNodeInfo node = queue.get(i);
                if (node == null) continue;
                try {
                    if (node.isVisibleToUser() && node.isEditable()) {
                        if (editableIndex++ == wantedIndex) { selected = AccessibilityNodeInfo.obtain(node); break; }
                    }
                    for (int j = 0; j < node.getChildCount() && queue.size() < 800; j++) {
                        AccessibilityNodeInfo child = node.getChild(j);
                        if (child != null) queue.add(child);
                    }
                } catch (Exception ignored) { }
            }
        } finally {
            for (AccessibilityNodeInfo node : queue) recycleNode(node);
        }
        return selected;
    }

    private String collectPageText() {
        AccessibilityNodeInfo root = getRootInActiveWindow(); if (root == null) return "";
        StringBuilder out = new StringBuilder(); ArrayList<AccessibilityNodeInfo> queue = new ArrayList<>(); queue.add(root);
        java.util.HashSet<String> seen = new java.util.HashSet<>();
        try {
            for (int i = 0; i < queue.size() && i < 1000 && out.length() < 50000; i++) {
                AccessibilityNodeInfo node = queue.get(i); if (node == null) continue;
                try {
                    if (node.isVisibleToUser()) {
                        CharSequence text = node.getText(); CharSequence desc = node.getContentDescription();
                        String a = text == null ? "" : text.toString().trim(); String b = desc == null ? "" : desc.toString().trim();
                        if (!a.isEmpty() && seen.add(a)) { if (out.length() > 0) out.append('\n'); out.append(a); }
                        if (!b.isEmpty() && seen.add(b)) { if (out.length() > 0) out.append('\n'); out.append(b); }
                    }
                    for (int j = 0; j < node.getChildCount() && queue.size() < 1000; j++) { AccessibilityNodeInfo child = node.getChild(j); if (child != null) queue.add(child); }
                } catch (Exception ignored) { }
            }
        } finally { for (AccessibilityNodeInfo node : queue) recycleNode(node); }
        return out.toString();
    }

    private void setStepVariable(JSONObject step, String name, String value, String type) {
        boolean persistent = step == null || step.optBoolean("variable_persistent", true);
        TaskStore.setVariable(this, name, value, type, persistent);
    }

    private void notifyTaskResult(String title, String message, boolean failed) {
        if (!notifyResult || Build.VERSION.SDK_INT >= 33 && checkSelfPermission(android.Manifest.permission.POST_NOTIFICATIONS) != android.content.pm.PackageManager.PERMISSION_GRANTED) return;
        try {
            android.app.NotificationManager manager = (android.app.NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (manager == null) return;
            String channel = "mila_task_results";
            if (Build.VERSION.SDK_INT >= 26) {
                android.app.NotificationChannel c = new android.app.NotificationChannel(channel, "Mila task results", android.app.NotificationManager.IMPORTANCE_DEFAULT);
                c.setDescription("Completion and failure results from Mila automations");
                c.enableVibration(true); c.setVibrationPattern(new long[]{0, 120, 80, 120});
                manager.createNotificationChannel(c);
            }
            android.app.PendingIntent pending = android.app.PendingIntent.getActivity(this, 23,
                    new Intent(this, MainActivity.class).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TOP),
                    android.app.PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? android.app.PendingIntent.FLAG_IMMUTABLE : 0));
            android.app.Notification.Builder builder = Build.VERSION.SDK_INT >= 26
                    ? new android.app.Notification.Builder(this, channel) : new android.app.Notification.Builder(this);
            builder.setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle(title).setContentText(message)
                    .setStyle(new android.app.Notification.BigTextStyle().bigText(message)).setContentIntent(pending).setAutoCancel(true);
            if (failed) builder.setCategory(android.app.Notification.CATEGORY_ERROR);
            manager.notify((runningId + statusId(title)).hashCode(), builder.build());
        } catch (Exception ignored) { }
    }

    private String statusId(String value) { return value == null ? "" : value; }

    private void stopTask(String reason, String status) {
        String traceStopResult = "stopped".equals(status) || "interrupted".equals(status) ? status : ("failed".equals(status) ? "failed" : "stopped");
        if (activeActionTraceStep != null) finishActionTrace(activeActionTraceStep, traceStopResult, reason);
        if (runningSteps != null) for (int i = 0; i < runningSteps.length(); i++) {
            JSONObject marker = runningSteps.optJSONObject(i);
            if (marker != null && marker.optLong("__mila_parent_trace_id", 0L) > 0L)
                finishDeferredParentTrace(marker, traceStopResult, reason == null ? "Task ended before nested action sequence completion" : reason);
        }
        runGeneration++;
        if (maxRuntimeStopRunnable != null) handler.removeCallbacks(maxRuntimeStopRunnable);
        maxRuntimeStopRunnable = null;
        // Flush only this automation's work before arranging an optional task-level failure sequence.
        executionHandler.removeCallbacksAndMessages(null);
        scheduledRunnerAdvance = null;
        asyncOperationPending = false;
        pausedActionContinuation = null;
        if (!singleActionMode && "failed".equals(status) && !taskEndActionsInserted && runningSteps != null
                && enqueueTaskEndActions(false, reason == null ? "Automation failed" : reason, "failed")) return;
        stopped = true; paused = false; executionHandler.removeCallbacksAndMessages(null);
        if (!singleActionMode && reason != null) {
            if ("success".equals(status) || "failed".equals(status) || "stopped".equals(status) || "interrupted".equals(status)) {
                long duration = taskStartedElapsedAtMs > 0L ? Math.max(0L, SystemClock.elapsedRealtime() - taskStartedElapsedAtMs) : 0L;
                String resultScreenshot = "";
                JSONObject savedRunTask = runningId.isEmpty() ? null : TaskStore.task(this, runningId);
                if (savedRunTask != null && savedRunTask.optBoolean("save_result_screenshot", false)) {
                    resultScreenshot = saveRunScreenshot();
                }
                TaskStore.addRunHistory(this, reason, runningId, status, taskStartedAt, executionSteps,
                        executedActionDetails, duration, resultScreenshot);
            } else TaskStore.addHistory(this, reason, runningId, status);
        }
        if (!singleActionMode && !retainVariables && variablesBeforeRun != null) TaskStore.restoreTemporaryVariables(this, variablesBeforeRun);
        if (!singleActionMode && resetTemporaryVariables) TaskStore.clearTemporaryVariables(this);
        if (!singleActionMode && "success".equals(status)) {
            String today = new java.text.SimpleDateFormat("yyyy-MM-dd", Locale.ROOT).format(new java.util.Date());
            JSONObject stored = runningId.isEmpty() ? null : TaskStore.task(this, runningId);
            if (stored != null && stored.optBoolean("daily_required", false)) {
                try { stored.put("last_run_date", today); TaskStore.saveTask(this, stored); }
                catch (Exception ignored) { }
            }
            for (int i = 0; i < dailyTaskMembers.length(); i++) {
                JSONObject member = TaskStore.task(this, dailyTaskMembers.optString(i, ""));
                if (member != null && member.optBoolean("daily_required", false)) try { member.put("last_run_date", today); TaskStore.saveTask(this, member); } catch (Exception ignored) { }
            }
        }
        dailyTaskMembers = new JSONArray();
        if (!singleActionMode) {
            if (reason != null && ("success".equals(status) || "failed".equals(status))) notifyTaskResult("success".equals(status) ? "Mila automation completed" : "Mila automation failed", reason, "failed".equals(status));
            TaskStore.performAutoBackup(this);
        }
        variablesBeforeRun = null; taskSuccessActions = new JSONArray(); taskFailureActions = new JSONArray(); taskEndActionsInserted = false; stopAfterSuccess = false;
        taskStartedAt = 0L;
        taskStartedElapsedAtMs = 0L;
        activeRunStartedElapsedAtMs = 0L;
        waitTextStep = -1; waitTextStartedAt = 0L; waitAppStep = -1; waitAppStartedAt = 0L; waitUnlockStep = -1; waitUnlockStartedAt = 0L;
        waitNotificationStep = -1; waitNotificationStartedAt = 0L; waitNotificationStartedElapsedAt = 0L; pendingUserStep = null; pendingUserDelay = 0;
        recognitionRepeatStep = -1; recognitionRepeatAttempts = 0; recognitionRepeatAnyMatched = false; recognitionRepeatEveryMatched = true; recognitionRepeatStartedAt = 0L;
        runningSteps = null; retryAttemptsByStep.clear(); runtimeStepIdSequence = 0L; loopFrames.clear(); subtaskEndIndices.clear();
        executedActionDetails = new JSONArray(); actionTraceSequence = 0L; activeActionTraceStep = null;
        resetTemporaryVariables = false;
        maxRuntimeMs = 0L; maxActionExecutions = 0; actionExecutions = 0;
        if (singleActionMode) {
            String requestId = singleActionRequestId;
            boolean succeeded = "success".equals(status) && singleActionSucceeded;
            String message = reason == null ? (succeeded ? "Action completed" : "Action failed") : reason;
            singleActionMode = false;
            singleActionSucceeded = false;
            singleActionRequestId = "";
            sendSingleStepResult(requestId, succeeded, message);
        }
    }

    private void showGestureTrail(float sx, float sy, float ex, float ey, boolean reset) {
        if (!TaskStore.gestureTrailsEnabled(this) || windowManager == null) return;
        try {
            if (reset) gestureTrailLines.clear();
            Map<String, Object> line = new HashMap<>();
            line.put("sx", sx);
            line.put("sy", sy);
            line.put("ex", ex);
            line.put("ey", ey);
            gestureTrailLines.add(line);
            if (gestureTrailLines.size() > 80) gestureTrailLines.remove(0);
            if (flutterGestureTrailOverlayHost == null) {
                flutterGestureTrailOverlayHost = new MilaFlutterOverlayHost(this,
                        (action, arguments) -> { });
            }
            Map<String, Object> state = new HashMap<>();
            state.put("lines", new ArrayList<>(gestureTrailLines));
            state.put("opacity", TaskStore.gestureTrailOpacity(this));
            state.put("pointSize", TaskStore.pointSizeDp(this));
            flutterGestureTrailOverlayHost.show("gestureTrail", state, -1, -1, 0, 0);
            if (hideTrailRunnable != null) handler.removeCallbacks(hideTrailRunnable);
            hideTrailRunnable = () -> {
                if (flutterGestureTrailOverlayHost != null) {
                    flutterGestureTrailOverlayHost.destroy();
                    flutterGestureTrailOverlayHost = null;
                }
                gestureTrailLines.clear();
                hideTrailRunnable = null;
            };
            handler.postDelayed(hideTrailRunnable, 420L);
        } catch (Exception ignored) {
            if (flutterGestureTrailOverlayHost != null) {
                flutterGestureTrailOverlayHost.destroy();
                flutterGestureTrailOverlayHost = null;
            }
            gestureTrailLines.clear();
        }
    }

    private void toggleOverlay() {
        if (!isFloatingOverlayShown()) showOverlay();
        else if (overlayExpanded) removeOverlay();
        else expandOverlay();
    }

    private boolean isFloatingOverlayShown() {
        return flutterOverlayHost != null && flutterOverlayHost.isShown();
    }

    private void ensureFloatingOverlayHost() {
        if (flutterOverlayHost != null) return;
        flutterOverlayHost = new MilaFlutterOverlayHost(this,
                (action, arguments) -> handleFlutterOverlayAction(action, arguments, false));
    }

    private void ensureClockOverlayHost() {
        if (flutterClockOverlayHost != null) return;
        flutterClockOverlayHost = new MilaFlutterOverlayHost(this,
                (action, arguments) -> handleFlutterOverlayAction(action, arguments, true));
    }

    private void showOverlayMode(String mode, int widthDp, int heightDp) {
        showOverlayModeWithState(mode, widthDp, heightDp, floatingOverlayState());
    }

    private void showOverlayModeWithState(String mode, int widthDp, int heightDp, Map<String, Object> state) {
        if (windowManager == null) return;
        ensureFloatingOverlayHost();
        overlayExpanded = !"bubble".equals(mode);
        try {
            flutterOverlayHost.show(mode, state, widthDp, heightDp,
                    MilaTheme.panelX(this), MilaTheme.panelY(this));
            overlay = flutterOverlayHost.getView();
            overlayParams = flutterOverlayHost.getLayoutParams();
        } catch (Exception error) {
            overlay = null;
            overlayParams = null;
            overlayExpanded = false;
            toast("Could not open the Flutter floating controls");
            return;
        }
        startOverlayStateTicker();
    }

    private void showOverlay() {
        if (windowManager == null || isFloatingOverlayShown()) return;
        overlayDragLocked = MilaTheme.panelDragLocked(this);
        showOverlayMode("bubble", 60, 64);
    }

    private void expandOverlay() {
        if (isFloatingOverlayShown()) removeOverlay();
        overlayDragLocked = MilaTheme.panelDragLocked(this);
        boolean vertical = "vertical".equals(MilaTheme.panelOrientation(this));
        String size = MilaTheme.panelSize(this);
        int width = vertical ? 190 : ("large".equals(size) ? 390 : ("medium".equals(size) ? 360 : 330));
        int height = vertical ? 430 : ("large".equals(size) ? 214 : 198);
        showOverlayMode("panel", width, height);
    }

    private void startOverlayStateTicker() {
        if (overlayStatusUpdater != null) handler.removeCallbacks(overlayStatusUpdater);
        overlayStatusUpdater = new Runnable() {
            @Override public void run() {
                if (!isFloatingOverlayShown()) return;
                if (flutterOverlayHost != null) flutterOverlayHost.update(floatingOverlayState());
                handler.postDelayed(this, 1000L);
            }
        };
        handler.postDelayed(overlayStatusUpdater, 1000L);
    }

    private int countConfiguredActions(JSONArray steps) {
        return countConfiguredActions(steps, 0);
    }

    private int countConfiguredActions(JSONArray steps, int depth) {
        if (steps == null || depth > 8) return 0;
        int total = 0;
        String[] nestedArrays = new String[]{
                "microtask_steps", "retry_actions", "on_success_actions",
                "on_failure_actions", "else_actions"
        };
        for (int i = 0; i < steps.length(); i++) {
            JSONObject step = steps.optJSONObject(i);
            if (step == null) continue;
            total++;
            for (String key : nestedArrays) {
                total += countConfiguredActions(step.optJSONArray(key), depth + 1);
            }
            JSONArray branches = step.optJSONArray("branches");
            if (branches != null && depth < 8) {
                for (int j = 0; j < branches.length(); j++) {
                    JSONObject branch = branches.optJSONObject(j);
                    if (branch == null) continue;
                    total += countConfiguredActions(branch.optJSONArray("steps"), depth + 1);
                    total += countConfiguredActions(branch.optJSONArray("actions"), depth + 1);
                }
            }
        }
        return total;
    }

    private Map<String, Object> floatingOverlayState() {
        Map<String, Object> state = new HashMap<>();
        state.put("recording", recording);
        state.put("paused", dartRunInProgress ? dartRunPaused : paused);
        state.put("running", dartRunInProgress || (!stopped && !recording));
        state.put("taskName", dartRunInProgress ? dartTaskName : (runningName == null ? "" : runningName));
        state.put("status", recording ? "RECORDING" : (dartRunInProgress
                ? (dartRunPaused ? "PAUSED" : "RUNNING")
                : (paused ? "PAUSED" : (stopped ? "READY" : runningName.toUpperCase(Locale.ROOT)))));
        state.put("currentAction", dartRunInProgress
                ? (dartCurrentStep.isEmpty() ? "Preparing next action" : dartCurrentStep)
                : currentFloatingActionText());
        state.put("orientation", MilaTheme.panelOrientation(this));
        state.put("panelSize", MilaTheme.panelSize(this));
        state.put("dragLocked", overlayDragLocked);
        state.put("showPerformance", TaskStore.showPerformance(this));
        state.put("count", String.valueOf(recording ? recordedSteps.length()
                : (dartRunInProgress ? dartCompletedActions + dartFailedActions : actionExecutions)));
        int total = countConfiguredActions(runningSteps);
        state.put("progress", recording ? "REC" : (dartRunInProgress
                ? (dartCompletedActions + " done · " + dartFailedActions + " failed")
                : (total > 0 ? actionExecutions + "/" + total : "")));
        long elapsed = recording && recordingStartedElapsedAtMs > 0L
                ? Math.max(0L, SystemClock.elapsedRealtime() - recordingStartedElapsedAtMs)
                : (dartRunInProgress ? dartElapsedMs : activeRunElapsedMs());
        long totalSeconds = elapsed / 1000L;
        state.put("elapsed", String.format(Locale.ROOT, "%02d:%02d:%02d",
                totalSeconds / 3600L, (totalSeconds / 60L) % 60L, totalSeconds % 60L));
        long remaining = maxRuntimeMs > 0L && taskStartedElapsedAtMs > 0L
                ? Math.max(0L, maxRuntimeMs - (SystemClock.elapsedRealtime() - taskStartedElapsedAtMs)) : 0L;
        state.put("stopCountdown", maxRuntimeMs > 0L && taskStartedElapsedAtMs > 0L && !stopped && !recording
                ? String.format(Locale.ROOT, "STOP %02d:%02d", (remaining + 999L) / 60000L, ((remaining + 999L) / 1000L) % 60L)
                : "");
        MilaTheme.Palette palette = MilaTheme.load(this);
        state.put("accent", palette.accent);
        state.put("panel", palette.panel);
        state.put("panelInk", palette.panelInk);
        java.util.ArrayList<Map<String, Object>> controls = new java.util.ArrayList<>();
        if (recording) {
            if (rawTouchRecording) controls.add(overlayControl("undo", "Undo", "undo", false));
            controls.add(overlayControl("save", "Save", "save", true));
            controls.add(overlayControl("more", "More", "more", false));
            controls.add(overlayControl("mini", "Mini", "mini", false));
            controls.add(overlayControl("close", "Close", "close", false));
        } else if (dartRunInProgress || !stopped) {
            boolean currentlyPaused = dartRunInProgress ? dartRunPaused : paused;
            controls.add(overlayControl("pauseResume", currentlyPaused ? "Resume" : "Pause", currentlyPaused ? "play" : "pause", true));
            controls.add(overlayControl("stop", "Stop", "stop", false));
            controls.add(overlayControl("more", "More", "more", false));
            controls.add(overlayControl("mini", "Mini", "mini", false));
            controls.add(overlayControl("close", "Close", "close", false));
        } else {
            controls.add(overlayControl("close", "Close", "close", false));
            controls.add(overlayControl("mini", "Mini", "mini", false));
            controls.add(overlayControl("runLast", "Run", "play", true));
            controls.add(overlayControl("record", "Record", "record", false));
            controls.add(overlayControl("settings", "Settings", "settings", false));
        }
        state.put("controls", controls);
        return state;
    }

    private Map<String, Object> overlayControl(String action, String label, String icon, boolean primary) {
        Map<String, Object> item = new HashMap<>();
        item.put("action", action);
        item.put("label", label);
        item.put("icon", icon);
        item.put("primary", primary);
        return item;
    }

    private String currentFloatingActionText() {
        if (recording) return rawTouchRecording
                ? (rawRecordingPaused ? "Touch recording paused" : (rawRecordingHasEditableFocus ? "Text input · capture paused" : "Capturing touch paths"))
                : "Recording accessibility actions";
        JSONObject current = activeActionTraceStep;
        if (current == null && !stopped && runningSteps != null && stepIndex < runningSteps.length())
            current = runningSteps.optJSONObject(Math.max(0, stepIndex));
        if (current == null) return paused ? "Paused · waiting to resume" : (stopped ? "Mila is ready" : "Preparing next action");
        String type = current.optString("type", "action");
        String label = current.optString("label", MainActivity.actionLabelForType(type));
        String target = current.optString("target", current.optString("desc", ""));
        if (target.trim().isEmpty()) return label;
        return label + " · " + target.trim();
    }

    private void sendFloatingControl(String control, String taskId) {
        Intent event = new Intent(ACTION_FLOATING_CONTROL).setPackage(getPackageName())
                .putExtra("control", control);
        if (taskId != null) event.putExtra("task_id", taskId);
        sendBroadcast(event);
    }

    private void updateExpandedOverlayControls() {
        if (flutterOverlayHost != null && flutterOverlayHost.isShown())
            flutterOverlayHost.update(floatingOverlayState());
    }

    private void saveOverlayPosition() {
        if (overlayParams == null) return;
        float density = getResources().getDisplayMetrics().density;
        MilaTheme.savePanelPosition(this,
                Math.max(0, Math.round(overlayParams.x / density)),
                Math.max(0, Math.round(overlayParams.y / density)));
    }

    private void toggleFloatingClock() {
        if (flutterClockOverlayHost != null && flutterClockOverlayHost.isShown()) {
            flutterClockOverlayHost.destroy();
            flutterClockOverlayHost = null;
            return;
        }
        ensureClockOverlayHost();
        try {
            flutterClockOverlayHost.show("clock", floatingOverlayState(), 192, 58,
                    MilaTheme.clockPanelX(this), MilaTheme.clockPanelY(this));
        } catch (Exception error) {
            flutterClockOverlayHost.destroy();
            flutterClockOverlayHost = null;
            toast("Could not open the Flutter clock");
        }
    }

    private void showFloatingMoreMenu() {
        showOverlayMode("more", 320, 430);
    }

    private void showFloatingTaskPicker() {
        JSONArray tasks = TaskStore.tasks(this);
        java.util.ArrayList<Map<String, Object>> choices = new java.util.ArrayList<>();
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.optJSONObject(i);
            if (task == null || !task.optBoolean("enabled", true)) continue;
            Map<String, Object> item = new HashMap<>();
            item.put("id", task.optString("id", ""));
            item.put("name", task.optString("name", "Untitled automation"));
            JSONArray steps = task.optJSONArray("steps");
            item.put("actions", steps == null ? 0 : countConfiguredActions(steps));
            choices.add(item);
        }
        Map<String, Object> state = floatingOverlayState();
        state.put("tasks", choices);
        showOverlayModeWithState("tasks", 320, 430, state);
    }

    private void showLaunchAppPicker() {
        Intent query = new Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER);
        java.util.List<android.content.pm.ResolveInfo> apps;
        try { apps = getPackageManager().queryIntentActivities(query, 0); }
        catch (Exception ignored) { apps = new java.util.ArrayList<>(); }
        java.util.Collections.sort(apps, (a, b) -> String.CASE_INSENSITIVE_ORDER.compare(
                String.valueOf(a.loadLabel(getPackageManager())), String.valueOf(b.loadLabel(getPackageManager()))));
        java.util.ArrayList<Map<String, Object>> launchable = new java.util.ArrayList<>();
        java.util.HashSet<String> seenPackages = new java.util.HashSet<>();
        for (android.content.pm.ResolveInfo info : apps) {
            if (info == null || info.activityInfo == null) continue;
            String packageName = info.activityInfo.packageName;
            if (packageName == null || packageName.isEmpty() || packageName.equals(getPackageName()) || !seenPackages.add(packageName)) continue;
            Map<String, Object> item = new HashMap<>();
            item.put("package", packageName);
            item.put("label", String.valueOf(info.loadLabel(getPackageManager())));
            launchable.add(item);
        }
        Map<String, Object> state = floatingOverlayState();
        state.put("apps", launchable);
        showOverlayModeWithState("apps", 320, 430, state);
    }

    private void handleFlutterOverlayAction(String action, Map<String, Object> arguments, boolean clock) {
        if ("move".equals(action)) {
            float dx = numberArgument(arguments, "dx", 0f);
            float dy = numberArgument(arguments, "dy", 0f);
            MilaFlutterOverlayHost host = clock ? flutterClockOverlayHost : flutterOverlayHost;
            if (host != null) host.moveBy(dx, dy);
            if (!clock && host != null) overlayParams = host.getLayoutParams();
            return;
        }
        if ("moveEnd".equals(action)) {
            WindowManager.LayoutParams position = clock && flutterClockOverlayHost != null
                    ? flutterClockOverlayHost.getLayoutParams() : overlayParams;
            if (position != null) {
                float density = getResources().getDisplayMetrics().density;
                int x = Math.max(0, Math.round(position.x / density));
                int y = Math.max(0, Math.round(position.y / density));
                if (clock) MilaTheme.saveClockPanelPosition(this, x, y);
                else MilaTheme.savePanelPosition(this, x, y);
            }
            return;
        }
        if (clock) {
            if ("clockClose".equals(action) || "closeMenu".equals(action)) {
                if (flutterClockOverlayHost != null) {
                    flutterClockOverlayHost.destroy();
                    flutterClockOverlayHost = null;
                }
            }
            return;
        }
        switch (action) {
            case "expand": expandOverlay(); break;
            case "mini": removeOverlay(); showOverlay(); break;
            case "close":
            case "closeMenu": removeOverlay(); break;
            case "stop":
                if (dartRunInProgress) sendFloatingControl("stop", dartTaskId);
                else if (!stopped) stopTask("Stopped from floating control", "stopped");
                if (recording) stopRecording();
                updateExpandedOverlayControls();
                break;
            case "pauseResume":
                if (dartRunInProgress) {
                    sendFloatingControl(dartRunPaused ? "resume" : "pause", dartTaskId);
                } else if (paused) resumeTask();
                else if (!stopped) { paused = true; toast(TaskStore.pauseMessage(this)); }
                updateExpandedOverlayControls();
                break;
            case "record": startRecording(); updateExpandedOverlayControls(); break;
            case "save": stopRecording(); updateExpandedOverlayControls(); break;
            case "undo": undoLastRecordedTouchGesture(); updateExpandedOverlayControls(); break;
            case "more": showFloatingMoreMenu(); break;
            case "tasks": showFloatingTaskPicker(); break;
            case "selectTask": {
                String id = String.valueOf(arguments.getOrDefault("id", ""));
                JSONObject selected = TaskStore.task(this, id);
                if (selected == null || !selected.optBoolean("enabled", true)) {
                    toast("That automation is no longer available");
                    showFloatingTaskPicker();
                } else {
                    removeOverlay();
                    sendFloatingControl("run", id);
                }
                break;
            }
            case "runLast": {
                String lastId = dartTaskId;
                if (lastId == null || lastId.trim().isEmpty()) {
                    JSONObject last = TaskStore.lastManuallyRunTask(this);
                    lastId = last == null ? "" : last.optString("id", "");
                }
                if (lastId.trim().isEmpty()) showFloatingTaskPicker();
                else {
                    removeOverlay();
                    sendFloatingControl("run", lastId);
                }
                break;
            }
            case "apps": showLaunchAppPicker(); break;
            case "launchApp":
                removeOverlay();
                launchFloatingApp(String.valueOf(arguments.getOrDefault("package", "")));
                handler.postDelayed(() -> { if (!isFloatingOverlayShown()) showOverlay(); }, 500L);
                break;
            case "home": runFloatingGlobalAction(GLOBAL_ACTION_HOME, "Android did not accept Home"); break;
            case "back": runFloatingGlobalAction(GLOBAL_ACTION_BACK, "Android did not accept Back"); break;
            case "recents": runFloatingGlobalAction(GLOBAL_ACTION_RECENTS, "Android did not accept Recents"); break;
            case "pointPicker": beginScreenPointPickMode(); break;
            case "areaPicker": beginAreaPickMode("Select random click area"); break;
            case "buttonPicker": openFloatingActivity(MainActivity.ACTION_OPEN_BUTTON_PICKER); break;
            case "imagePicker": openFloatingActivity(MainActivity.ACTION_OPEN_IMAGE_RECOGNITION); break;
            case "textPicker": openFloatingActivity(MainActivity.ACTION_OPEN_TEXT_RECOGNITION); break;
            case "colorPicker": openFloatingActivity(MainActivity.ACTION_OPEN_COLOR_RECOGNITION); break;
            case "clock": toggleFloatingClock(); break;
            case "toggleLock":
                overlayDragLocked = !overlayDragLocked;
                MilaTheme.savePanelDragLocked(this, overlayDragLocked);
                updateExpandedOverlayControls();
                break;
            case "settings": openFloatingActivity(MainActivity.ACTION_OPEN_SETTINGS); break;
            case "openMila": openFloatingActivity(MainActivity.ACTION_OPEN_PANEL); break;
            default: break;
        }
    }

    private float numberArgument(Map<String, Object> arguments, String key, float fallback) {
        Object value = arguments.get(key);
        return value instanceof Number ? ((Number) value).floatValue() : fallback;
    }

    private void launchFloatingApp(String packageName) {
        if (packageName == null || packageName.trim().isEmpty()) return;
        try {
            Intent launch = getPackageManager().getLaunchIntentForPackage(packageName);
            if (launch == null) { toast("That app has no launch activity"); return; }
            launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED);
            startActivity(launch);
        } catch (Exception ignored) { toast("Could not launch that app"); }
    }

    private void openFloatingActivity(String action) {
        removeOverlay();
        if (rawTouchRecording) {
            rawRecordingHasEditableFocus = true;
            refreshRawTouchCaptureAvailability();
        }
        String route = "home";
        if (MainActivity.ACTION_OPEN_SETTINGS.equals(action)) route = "settings";
        else if (MainActivity.ACTION_OPEN_BUTTON_PICKER.equals(action)) route = "buttonPicker";
        else if (MainActivity.ACTION_OPEN_IMAGE_RECOGNITION.equals(action)) route = "imageRecognition";
        else if (MainActivity.ACTION_OPEN_TEXT_RECOGNITION.equals(action)) route = "textRecognition";
        else if (MainActivity.ACTION_OPEN_COLOR_RECOGNITION.equals(action)) route = "colorRecognition";
        try {
            Intent open = new Intent(this, MilaFlutterActivity.class)
                    .putExtra("mila_flutter_route", route)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP);
            startActivity(open);
        } catch (Exception ignored) { toast("Could not open Mila"); }
    }

    private void runFloatingGlobalAction(int action, String failureMessage) {
        boolean ok = false;
        try { ok = performGlobalAction(action); } catch (Exception ignored) { }
        if (!ok) toast(failureMessage);
    }

    private void removeOverlay() {
        if (overlayStatusUpdater != null) {
            handler.removeCallbacks(overlayStatusUpdater);
            overlayStatusUpdater = null;
        }
        if (flutterOverlayHost != null) flutterOverlayHost.hide();
        overlay = null;
        overlayParams = null;
        overlayExpanded = false;
    }

    private boolean matches(String value, String target, String mode) {
        if (target == null || target.isEmpty()) return false;
        if ("equals".equals(mode)) return value.equalsIgnoreCase(target);
        if ("starts_with".equals(mode)) return value.toLowerCase(Locale.ROOT).startsWith(target.toLowerCase(Locale.ROOT));
        if ("ends_with".equals(mode)) return value.toLowerCase(Locale.ROOT).endsWith(target.toLowerCase(Locale.ROOT));
        return value.toLowerCase(Locale.ROOT).contains(target.toLowerCase(Locale.ROOT));
    }

    private boolean compare(String left, String operator, String right) {
        if ("not_equals".equals(operator)) return !left.equals(right);
        if ("contains".equals(operator)) return left.contains(right);
        if ("not_contains".equals(operator)) return !left.contains(right);
        if ("greater".equals(operator) || "less".equals(operator) || "greater_equal".equals(operator) || "less_equal".equals(operator)) {
            double a = parseDouble(left, Double.NaN), b = parseDouble(right, Double.NaN); if (Double.isNaN(a) || Double.isNaN(b)) return false;
            if ("greater".equals(operator)) return a > b; if ("less".equals(operator)) return a < b;
            if ("greater_equal".equals(operator)) return a >= b; return a <= b;
        }
        return left.equals(right);
    }

    private String nodeLabel(AccessibilityNodeInfo node) {
        if (node == null) return "";
        CharSequence c = node.getText(); if (c != null && c.length() > 0) return c.toString();
        c = node.getContentDescription(); return c == null ? "" : c.toString();
    }
    private String safeViewId(AccessibilityNodeInfo node) { try { return Build.VERSION.SDK_INT >= 18 ? node.getViewIdResourceName() : ""; } catch (Exception e) { return ""; } }
    private double parseDouble(String s, double fallback) { try { return Double.parseDouble(s); } catch (Exception ignored) { return fallback; } }
    private String trimNumber(double d) { if (d == Math.rint(d)) return String.valueOf((long)d); return String.valueOf(d); }
    private int clamp(int v, int min, int max) { return Math.max(min, Math.min(max, v)); }
    private int dp(int v) { return (int)(v * getResources().getDisplayMetrics().density + 0.5f); }
    private void toast(String message) {
        if (message == null || message.trim().isEmpty()) return;
        handler.post(() -> {
            try {
                if (flutterNoticeOverlayHost == null) {
                    flutterNoticeOverlayHost = new MilaFlutterOverlayHost(this, (action, arguments) -> { });
                }
                Map<String, Object> state = new HashMap<>();
                state.put("message", message);
                MilaTheme.Palette palette = MilaTheme.load(this);
                state.put("accent", palette.accent);
                state.put("panel", palette.panel);
                state.put("panelInk", palette.panelInk);
                flutterNoticeOverlayHost.show("notice", state, 320, 62, 0, 24);
                if (hideNoticeRunnable != null) handler.removeCallbacks(hideNoticeRunnable);
                long sequence = ++noticeSequence;
                hideNoticeRunnable = () -> {
                    if (sequence != noticeSequence) return;
                    if (flutterNoticeOverlayHost != null) {
                        flutterNoticeOverlayHost.destroy();
                        flutterNoticeOverlayHost = null;
                    }
                    hideNoticeRunnable = null;
                };
                handler.postDelayed(hideNoticeRunnable, 2600L);
            } catch (Exception ignored) {
                // A transient app notice must never fall back to Android-rendered UI.
            }
        });
    }

    @Override public void onDestroy() {
        serviceConnected = false;
        clearPendingSelectionFrame();
        if (hideTrailRunnable != null) handler.removeCallbacks(hideTrailRunnable);
        if (flutterGestureTrailOverlayHost != null) {
            flutterGestureTrailOverlayHost.destroy();
            flutterGestureTrailOverlayHost = null;
        }
        gestureTrailLines.clear();

        if (hideNoticeRunnable != null) handler.removeCallbacks(hideNoticeRunnable);
        if (flutterNoticeOverlayHost != null) {
            flutterNoticeOverlayHost.destroy();
            flutterNoticeOverlayHost = null;
        }
        noticeSequence++;

        if (flutterRecordingOverlayHost != null) {
            flutterRecordingOverlayHost.destroy();
            flutterRecordingOverlayHost = null;
        }
        if (rawTouchOverlay != null) {
            rawTouchOverlay.dismiss();
            rawTouchOverlay = null;
        }
        dismissFlutterSelectionOverlay();
        removeOverlay();
        if (flutterClockOverlayHost != null) {
            flutterClockOverlayHost.destroy();
            flutterClockOverlayHost = null;
        }
        recording = false;
        rawTouchRecording = false;
        if (runningSteps != null && !stopped) stopTask("Automation service stopped", "interrupted");
        else stopTask(null, "info");
        if (commands != null) {
            try { unregisterReceiver(commands); } catch (Exception ignored) { }
            commands = null;
        }
        recognitionExecutor.shutdownNow();
        networkExecutor.shutdownNow();
        super.onDestroy();
    }
}
