package slayer.accessibility.service.flutter_accessibility_service;

import static slayer.accessibility.service.flutter_accessibility_service.Constants.*;
import static slayer.accessibility.service.flutter_accessibility_service.FlutterAccessibilityServicePlugin.CACHED_TAG;

import android.accessibilityservice.AccessibilityService;
import android.accessibilityservice.GestureDescription;
import android.annotation.TargetApi;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.hardware.HardwareBuffer;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.util.LruCache;
import android.view.Display;
import android.view.Gravity;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityEvent;
import android.view.accessibility.AccessibilityNodeInfo;
import android.view.accessibility.AccessibilityWindowInfo;

import androidx.annotation.RequiresApi;


import com.google.gson.Gson;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.HashSet;
import java.io.ByteArrayOutputStream;
import java.util.Objects;
import java.util.UUID;
import java.util.concurrent.Executor;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.stream.Collectors;

import io.flutter.plugin.common.MethodChannel;

import io.flutter.embedding.android.FlutterTextureView;
import io.flutter.embedding.android.FlutterView;
import io.flutter.embedding.engine.FlutterEngineCache;


public class AccessibilityListener extends AccessibilityService {
    private static AccessibilityListener instance;
    private static WindowManager mWindowManager;
    private static FlutterView mOverlayView;
    static private boolean isOverlayShown = false;
    private static final int CACHE_SIZE = 4 * 1024 * 1024; // 4Mib
    private static final int maxDepth = 20;
    private static LruCache<String, AccessibilityNodeInfo> nodeMap =
            new LruCache<>(CACHE_SIZE);
    private static final int DEFAULT_MAX_TREE_DEPTH = 15;
    private int maximumTreeDepth = DEFAULT_MAX_TREE_DEPTH;

    public static AccessibilityNodeInfo getNodeInfo(String id) {
        return nodeMap.get(id);
    }

    @RequiresApi(api = Build.VERSION_CODES.N)
    @Override
    public void onAccessibilityEvent(AccessibilityEvent accessibilityEvent) {
        try {
            final int eventType = accessibilityEvent.getEventType();
            AccessibilityNodeInfo parentNodeInfo = accessibilityEvent.getSource();
            AccessibilityWindowInfo windowInfo = null;
            List<String> nextTexts = new ArrayList<>();
            List<Integer> actions = new ArrayList<>();
            List<HashMap<String, Object>> subNodeActions = new ArrayList<>();
            HashSet<AccessibilityNodeInfo> traversedNodes = new HashSet<>();
            HashMap<String, Object> data = new HashMap<>();
            if (parentNodeInfo == null) {
                return;
            }
            String nodeId = generateNodeId(parentNodeInfo);
            String packageName = parentNodeInfo.getPackageName().toString();
            storeNode(nodeId, parentNodeInfo);
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
                windowInfo = parentNodeInfo.getWindow();
            }


            Intent intent = new Intent(ACCESSIBILITY_INTENT);

            data.put("mapId", nodeId);
            data.put("packageName", packageName);
            data.put("eventType", eventType);
            data.put("actionType", accessibilityEvent.getAction());
            data.put("eventTime", accessibilityEvent.getEventTime());
            data.put("movementGranularity", accessibilityEvent.getMovementGranularity());
            Rect rect = new Rect();
            parentNodeInfo.getBoundsInScreen(rect);
            data.put("screenBounds", getBoundingPoints(rect));
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.KITKAT) {
                data.put("contentChangeTypes", accessibilityEvent.getContentChangeTypes());
            }
            if (parentNodeInfo.getText() != null) {
                data.put("capturedText", parentNodeInfo.getText().toString());
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR2) {
                data.put("nodeId", parentNodeInfo.getViewIdResourceName());
            }
            getSubNodes(parentNodeInfo, subNodeActions, traversedNodes, 0);
            data.put("nodesText", nextTexts);
            actions.addAll(parentNodeInfo.getActionList().stream().map(AccessibilityNodeInfo.AccessibilityAction::getId).collect(Collectors.toList()));
            data.put("parentActions", actions);
            data.put("subNodesActions", subNodeActions);
            data.put("isClickable", parentNodeInfo.isClickable());
            data.put("isScrollable", parentNodeInfo.isScrollable());
            data.put("isFocusable", parentNodeInfo.isFocusable());
            data.put("isCheckable", parentNodeInfo.isCheckable());
            data.put("isLongClickable", parentNodeInfo.isLongClickable());
            data.put("isEditable", parentNodeInfo.isEditable());
            if (windowInfo != null) {
                data.put("isActive", windowInfo.isActive());
                data.put("isFocused", windowInfo.isFocused());
                data.put("windowType", windowInfo.getType());
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    data.put("isPip", windowInfo.isInPictureInPictureMode());
                }
            }
            storeToSharedPrefs(data);
            intent.putExtra(SEND_BROADCAST, true);
            sendBroadcast(intent);
        } catch (Exception ex) {
            Log.e("EVENT", "onAccessibilityEvent: " + ex.getMessage());
        }
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        boolean globalAction = intent.getBooleanExtra(INTENT_GLOBAL_ACTION, false);
        boolean systemActions = intent.getBooleanExtra(INTENT_SYSTEM_GLOBAL_ACTIONS, false);
        if (systemActions && android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.R) {
            List<Integer> actions = getSystemActions().stream().map(AccessibilityNodeInfo.AccessibilityAction::getId).collect(Collectors.toList());
            Intent broadcastIntent = new Intent(BROD_SYSTEM_GLOBAL_ACTIONS);
            broadcastIntent.putIntegerArrayListExtra("actions", new ArrayList<>(actions));
            sendBroadcast(broadcastIntent);
        }
        if (globalAction) {
            int actionId = intent.getIntExtra(INTENT_GLOBAL_ACTION_ID, 8);
            performGlobalAction(actionId);
        }
        Log.d("CMD_STARTED", "onStartCommand: " + startId);
        return START_STICKY;
    }


    @RequiresApi(api = Build.VERSION_CODES.N)
    @TargetApi(Build.VERSION_CODES.LOLLIPOP)
    void getSubNodes(AccessibilityNodeInfo node, List<HashMap<String, Object>> arr, HashSet<AccessibilityNodeInfo> traversedNodes, int currentDepth) {
        if (currentDepth >= maximumTreeDepth || node == null) {
            if (currentDepth >= maximumTreeDepth) {
                Log.d("TREE_DEPTH", "Maximum tree depth reached: " + currentDepth);
            }
            return;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.JELLY_BEAN_MR2) {
            if (traversedNodes.contains(node)) return;
            traversedNodes.add(node);
            String mapId = generateNodeId(node);
            AccessibilityWindowInfo windowInfo = null;
            HashMap<String, Object> nested = new HashMap<>();
            Rect rect = new Rect();
            node.getBoundsInScreen(rect);
            windowInfo = node.getWindow();
            nested.put("mapId", mapId);
            nested.put("nodeId", node.getViewIdResourceName());
            nested.put("capturedText", node.getText());
            nested.put("screenBounds", getBoundingPoints(rect));
            nested.put("isClickable", node.isClickable());
            nested.put("isScrollable", node.isScrollable());
            nested.put("isFocusable", node.isFocusable());
            nested.put("isCheckable", node.isCheckable());
            nested.put("isLongClickable", node.isLongClickable());
            nested.put("isEditable", node.isEditable());
            nested.put("parentActions", node.getActionList().stream().map(AccessibilityNodeInfo.AccessibilityAction::getId).collect(Collectors.toList()));
            if (windowInfo != null) {
                nested.put("isActive", node.getWindow().isActive());
                nested.put("isFocused", node.getWindow().isFocused());
                nested.put("windowType", node.getWindow().getType());
            }
            arr.add(nested);
            storeNode(mapId, node);
            for (int i = 0; i < node.getChildCount(); i++) {
                AccessibilityNodeInfo child = node.getChild(i);
                if (child == null)
                    continue;
                getSubNodes(child, arr, traversedNodes, currentDepth + 1);
            }
        }
    }


    private static final class HitCandidate {
        final AccessibilityNodeInfo node;
        final Rect bounds;
        final long area;
        final int depth;

        HitCandidate(AccessibilityNodeInfo node, Rect bounds, int depth) {
            this.node = node;
            this.bounds = new Rect(bounds);
            this.area = Math.max(1L, (long) bounds.width() * (long) bounds.height());
            this.depth = depth;
        }
    }

    private AccessibilityWindowInfo activeApplicationWindow() {
        try {
            List<AccessibilityWindowInfo> windows = getWindows();
            AccessibilityWindowInfo active = null;
            AccessibilityWindowInfo focused = null;
            for (AccessibilityWindowInfo window : windows) {
                if (window == null || window.getType() != AccessibilityWindowInfo.TYPE_APPLICATION) continue;
                if (window.isFocused()) focused = window;
                if (window.isActive()) active = window;
            }
            return focused != null ? focused : active;
        } catch (Exception error) {
            Log.w("MilaAccessibility", "Could not enumerate application windows", error);
            return null;
        }
    }

    private static boolean supportsClick(AccessibilityNodeInfo node) {
        if (node.isClickable() || node.isLongClickable() || node.isCheckable()) return true;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            for (AccessibilityNodeInfo.AccessibilityAction action : node.getActionList()) {
                int id = action.getId();
                if (id == AccessibilityNodeInfo.ACTION_CLICK ||
                    id == AccessibilityNodeInfo.ACTION_LONG_CLICK ||
                    id == AccessibilityNodeInfo.ACTION_SELECT) return true;
            }
        }
        return false;
    }

    private static boolean supportsInput(AccessibilityNodeInfo node) {
        if (node.isEditable()) return true;
        CharSequence className = node.getClassName();
        if (node.isFocusable() && className != null &&
            className.toString().toLowerCase().contains("edittext")) return true;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            for (AccessibilityNodeInfo.AccessibilityAction action : node.getActionList()) {
                if (action.getId() == AccessibilityNodeInfo.ACTION_SET_TEXT) return true;
            }
        }
        return false;
    }

    private static HitCandidate findBestNodeAt(
        AccessibilityNodeInfo node, int x, int y, String purpose, int depth, HitCandidate best
    ) {
        if (node == null || depth > 40 || !node.isVisibleToUser()) return best;
        Rect bounds = new Rect();
        node.getBoundsInScreen(bounds);
        if (bounds.isEmpty() || !bounds.contains(x, y)) return best;

        boolean eligible = "input".equals(purpose) ? supportsInput(node)
            : "button".equals(purpose) ? supportsClick(node)
            : (supportsClick(node) || supportsInput(node) || node.isFocusable());

        if (eligible) {
            HitCandidate candidate = new HitCandidate(node, bounds, depth);
            if (best == null || candidate.area < best.area ||
                (candidate.area == best.area && candidate.depth > best.depth)) best = candidate;
        }

        for (int index = 0; index < node.getChildCount(); index++) {
            AccessibilityNodeInfo child = node.getChild(index);
            if (child != null) best = findBestNodeAt(child, x, y, purpose, depth + 1, best);
        }
        return best;
    }

    /** Resolve a physical coordinate to the smallest actionable view underneath it. */
    public static Map<String, Object> pickNodeAt(int x, int y, String purpose) {
        AccessibilityListener service = instance;
        if (service == null) return null;
        try {
            AccessibilityWindowInfo window = service.activeApplicationWindow();
            AccessibilityNodeInfo root = window == null ? service.getRootInActiveWindow() : window.getRoot();
            if (root == null) return null;

            HitCandidate hit = findBestNodeAt(root, x, y, purpose == null ? "node" : purpose, 0, null);
            if (hit == null) return null;

            AccessibilityNodeInfo node = hit.node;
            String mapId = "mila-" + UUID.randomUUID().toString();
            nodeMap.put(mapId, node);
            CharSequence text = node.getText();
            CharSequence description = node.getContentDescription();
            CharSequence className = node.getClassName();
            CharSequence packageName = node.getPackageName();

            HashMap<String, Object> result = new HashMap<>();
            result.put("mapId", mapId);
            result.put("nodeId", node.getViewIdResourceName());
            result.put("nodeText", text == null ? "" : text.toString());
            result.put("nodeDescription", description == null ? "" : description.toString());
            result.put("nodeClass", className == null ? "" : className.toString());
            result.put("packageName", packageName == null ? "" : packageName.toString());
            result.put("left", hit.bounds.left);
            result.put("top", hit.bounds.top);
            result.put("right", hit.bounds.right);
            result.put("bottom", hit.bounds.bottom);
            result.put("width", hit.bounds.width());
            result.put("height", hit.bounds.height());
            result.put("clickable", node.isClickable());
            result.put("longClickable", node.isLongClickable());
            result.put("editable", node.isEditable());
            result.put("focusable", node.isFocusable());
            result.put("checkable", node.isCheckable());
            result.put("scrollable", node.isScrollable());
            result.put("windowId", node.getWindowId());
            return result;
        } catch (Exception error) {
            Log.e("MilaAccessibility", "Live target hit-test failed", error);
            return null;
        }
    }

    private static AccessibilityWindowInfo findActiveApplicationWindow(AccessibilityListener service) {
        return service == null ? null : service.activeApplicationWindow();
    }

    /** Capture the underlying app after the live picker overlay has closed. */
    public static void captureScreen(MethodChannel.Result result) {
        AccessibilityListener service = instance;
        if (service == null) {
            result.error("ACCESSIBILITY_UNAVAILABLE", "Mila Accessibility is not connected.", null);
            return;
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            result.error("SCREENSHOT_UNSUPPORTED", "Accessibility screenshots require Android 11 or newer.", null);
            return;
        }

        AtomicBoolean completed = new AtomicBoolean(false);
        Handler handler = new Handler(Looper.getMainLooper());
        Runnable timeout = () -> {
            if (completed.compareAndSet(false, true)) {
                result.error("SCREENSHOT_TIMEOUT", "Android did not return a screen image.", null);
            }
        };
        handler.postDelayed(timeout, 8000L);
        Executor executor = command -> handler.post(command);

        AccessibilityService.TakeScreenshotCallback callback =
            new AccessibilityService.TakeScreenshotCallback() {
                @Override
                public void onSuccess(AccessibilityService.ScreenshotResult screenshot) {
                    if (!completed.compareAndSet(false, true)) {
                        try { screenshot.getHardwareBuffer().close(); } catch (Exception ignored) {}
                        return;
                    }
                    handler.removeCallbacks(timeout);
                    HardwareBuffer buffer = null;
                    Bitmap bitmap = null;
                    try {
                        buffer = screenshot.getHardwareBuffer();
                        bitmap = Bitmap.wrapHardwareBuffer(buffer, screenshot.getColorSpace());
                        if (bitmap == null) throw new IllegalStateException("Android returned an unreadable image.");
                        ByteArrayOutputStream output = new ByteArrayOutputStream();
                        if (!bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)) {
                            throw new IllegalStateException("Could not encode the screen image.");
                        }
                        result.success(output.toByteArray());
                    } catch (Exception error) {
                        result.error("SCREENSHOT_ENCODING_FAILED",
                            error.getMessage() == null ? "Could not encode the screen image." : error.getMessage(), null);
                    } finally {
                        if (bitmap != null) bitmap.recycle();
                        if (buffer != null) buffer.close();
                    }
                }

                @Override
                public void onFailure(int errorCode) {
                    if (!completed.compareAndSet(false, true)) return;
                    handler.removeCallbacks(timeout);
                    result.error("SCREENSHOT_FAILED",
                        "Android Accessibility screenshot failed (code " + errorCode + ").", errorCode);
                }
            };

        try {
            if (Build.VERSION.SDK_INT >= 34) {
                AccessibilityWindowInfo window = findActiveApplicationWindow(service);
                if (window != null) service.takeScreenshotOfWindow(window.getId(), executor, callback);
                else service.takeScreenshot(Display.DEFAULT_DISPLAY, executor, callback);
            } else {
                service.takeScreenshot(Display.DEFAULT_DISPLAY, executor, callback);
            }
        } catch (Exception error) {
            if (completed.compareAndSet(false, true)) {
                handler.removeCallbacks(timeout);
                result.error("SCREENSHOT_FAILED",
                    error.getMessage() == null ? "Android could not capture the screen." : error.getMessage(), null);
            }
        }
    }

    private HashMap<String, Integer> getBoundingPoints(Rect rect) {
        HashMap<String, Integer> frame = new HashMap<>();
        frame.put("left", rect.left);
        frame.put("right", rect.right);
        frame.put("top", rect.top);
        frame.put("bottom", rect.bottom);
        frame.put("width", rect.width());
        frame.put("height", rect.height());
        return frame;
    }


    @RequiresApi(api = Build.VERSION_CODES.LOLLIPOP_MR1)
    @Override
    protected void onServiceConnected() {
        instance = this;
        mWindowManager = (WindowManager) getSystemService(WINDOW_SERVICE);
        mOverlayView = new FlutterView(getApplicationContext(), new FlutterTextureView(getApplicationContext()));
        mOverlayView.attachToFlutterEngine(Objects.requireNonNull(FlutterEngineCache.getInstance().get(CACHED_TAG)));
        mOverlayView.setFitsSystemWindows(true);
        mOverlayView.setFocusable(true);
        mOverlayView.setFocusableInTouchMode(true);
        mOverlayView.setBackgroundColor(Color.TRANSPARENT);
    }

    @RequiresApi(api = Build.VERSION_CODES.LOLLIPOP_MR1)
    static public void showOverlay(int width, int height, int gravity, boolean clickableThrough) {
        if (!isOverlayShown) {
            WindowManager.LayoutParams lp = new WindowManager.LayoutParams();
            lp.type = WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY;
            lp.format = PixelFormat.TRANSLUCENT;
            lp.width = width;
            lp.height = height;
            if (!clickableThrough) {
                lp.flags |= WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE;
            } else {
                lp.flags |= WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE | WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE |
                        WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN;
            }
            lp.gravity = gravity;
            mWindowManager.addView(mOverlayView, lp);
            isOverlayShown = true;
        }
    }

    static public void removeOverlay() {
        if (isOverlayShown) {
            mWindowManager.removeView(mOverlayView);
            isOverlayShown = false;
        }
    }

    @Override
    public void onDestroy() {
        super.onDestroy();
        instance = null;
        removeOverlay();
        SharedPreferences sharedPreferences = getSharedPreferences(SHARED_PREFS_TAG, MODE_PRIVATE);
        SharedPreferences.Editor editor = sharedPreferences.edit();
        editor.remove(ACCESSIBILITY_NODE).apply();
    }

    @Override
    public void onInterrupt() {
    }

    @SuppressWarnings("unchecked")
    @RequiresApi(api = Build.VERSION_CODES.N)
    public static void performDispatchGesture(List<Object> strokes, MethodChannel.Result result) {
        if (instance == null) {
            result.success(false);
            return;
        }
        try {
            GestureDescription.Builder gestureBuilder = new GestureDescription.Builder();
            for (Object strokeObj : strokes) {
                Map<String, Object> stroke = (Map<String, Object>) strokeObj;
                List<Object> pointObjs = (List<Object>) stroke.get("path");
                int startTime = ((Number) stroke.get("startTime")).intValue();
                int duration = ((Number) stroke.get("duration")).intValue();

                Path path = new Path();
                if (pointObjs != null && !pointObjs.isEmpty()) {
                    Map<String, Object> first = (Map<String, Object>) pointObjs.get(0);
                    path.moveTo(((Number) first.get("x")).floatValue(), ((Number) first.get("y")).floatValue());
                    for (int i = 1; i < pointObjs.size(); i++) {
                        Map<String, Object> pt = (Map<String, Object>) pointObjs.get(i);
                        path.lineTo(((Number) pt.get("x")).floatValue(), ((Number) pt.get("y")).floatValue());
                    }
                }
                gestureBuilder.addStroke(new GestureDescription.StrokeDescription(path, startTime, duration));
            }

            instance.dispatchGesture(gestureBuilder.build(), new AccessibilityService.GestureResultCallback() {
                @Override
                public void onCompleted(GestureDescription gestureDescription) {
                    new Handler(Looper.getMainLooper()).post(() -> result.success(true));
                }

                @Override
                public void onCancelled(GestureDescription gestureDescription) {
                    new Handler(Looper.getMainLooper()).post(() -> result.success(false));
                }
            }, null);
        } catch (Exception e) {
            Log.e("GESTURE", "performDispatchGesture: " + e.getMessage());
            result.success(false);
        }
    }


    private String generateNodeId(AccessibilityNodeInfo node) {
        return node.getWindowId() + "_" + node.getClassName() + "_" + node.getText() + "_" + node.getContentDescription(); //UUID.randomUUID().toString();
    }

    private void storeNode(String uuid, AccessibilityNodeInfo node) {
        if (node == null) {
            return;
        }
        nodeMap.put(uuid, node);
    }

    void storeToSharedPrefs(HashMap<String, Object> data) {
        SharedPreferences sharedPreferences = getSharedPreferences(SHARED_PREFS_TAG, MODE_PRIVATE);
        SharedPreferences.Editor editor = sharedPreferences.edit();
        Gson gson = new Gson();
        String json = gson.toJson(data);
        editor.putString(ACCESSIBILITY_NODE, json);
        editor.apply();
    }

}
