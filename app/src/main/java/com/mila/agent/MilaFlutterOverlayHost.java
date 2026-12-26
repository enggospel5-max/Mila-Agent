package com.mila.agent;

import android.content.Context;
import android.graphics.PixelFormat;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;

import io.flutter.FlutterInjector;
import io.flutter.embedding.android.FlutterSurfaceView;
import io.flutter.embedding.android.FlutterView;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.embedding.engine.dart.DartExecutor;
import io.flutter.embedding.engine.loader.FlutterLoader;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

import java.util.HashMap;
import java.util.Map;

/** Hosts Flutter-rendered Mila controls in an accessibility overlay window. */
final class MilaFlutterOverlayHost {
    interface Listener {
        void onAction(String action, Map<String, Object> arguments);
    }

    private static final String CHANNEL = "mila.agent/overlay";
    private final Context context;
    private final WindowManager windowManager;
    private final Listener listener;
    private FlutterEngine engine;
    private FlutterView flutterView;
    private FlutterSurfaceView surfaceView;
    private MethodChannel channel;
    private WindowManager.LayoutParams params;
    private Map<String, Object> state = new HashMap<>();
    private boolean shown;

    MilaFlutterOverlayHost(Context context, Listener listener) {
        this.context = context;
        this.listener = listener;
        this.windowManager = (WindowManager) context.getSystemService(Context.WINDOW_SERVICE);
    }

    boolean isShown() { return shown && flutterView != null; }
    View getView() { return flutterView; }
    WindowManager.LayoutParams getLayoutParams() { return params; }

    void show(String mode, Map<String, Object> values, int widthDp, int heightDp, int xDp, int yDp) {
        ensureFlutter();
        state = new HashMap<>();
        if (values != null) state.putAll(values);
        state.put("mode", mode);
        int width = widthDp == -1 ? WindowManager.LayoutParams.MATCH_PARENT
                : (widthDp == -2 ? WindowManager.LayoutParams.WRAP_CONTENT : dp(widthDp));
        int height = heightDp == -1 ? WindowManager.LayoutParams.MATCH_PARENT
                : (heightDp == -2 ? WindowManager.LayoutParams.WRAP_CONTENT : dp(heightDp));
        if (params == null) {
            params = new WindowManager.LayoutParams(
                    width, height,
                    WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                    WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                            | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                            | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                    PixelFormat.TRANSLUCENT);
            params.gravity = gravityForMode(mode);
            params.x = ("areaPicker".equals(mode) || "pointPicker".equals(mode))
                    || "nodePicker".equals(mode) || "nodeDetails".equals(mode) || "recording".equals(mode)
                    ? 0 : dp(Math.max(0, xDp));
            params.y = "nodeDetails".equals(mode) ? dp(14)
                    : ("nodePicker".equals(mode) || "recording".equals(mode) ? dp(18)
                    : ("notice".equals(mode) ? dp(24)
                    : (("areaPicker".equals(mode) || "pointPicker".equals(mode)) ? 0 : dp(Math.max(0, yDp)))));
        } else {
            params.width = width;
            params.height = height;
            params.gravity = gravityForMode(mode);
            if (("areaPicker".equals(mode) || "pointPicker".equals(mode))
                    || "nodePicker".equals(mode) || "nodeDetails".equals(mode) || "recording".equals(mode)) {
                params.x = 0;
                params.y = "nodeDetails".equals(mode) ? dp(14)
                        : ("nodePicker".equals(mode) || "recording".equals(mode) ? dp(18) : 0);
            }
        }
        if (("areaPicker".equals(mode) || "pointPicker".equals(mode))) {
            params.flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                    | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                    | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS;
        } else if ("gestureTrail".equals(mode) || "notice".equals(mode)) {
            params.flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                    | WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
                    | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                    | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS;
        } else {
            params.flags = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                    | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                    | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN;
        }
        try {
            if (!shown) {
                windowManager.addView(flutterView, params);
                shown = true;
            } else {
                windowManager.updateViewLayout(flutterView, params);
            }
        } catch (Exception error) {
            shown = false;
            throw new IllegalStateException("Could not attach Flutter overlay", error);
        }
        sendState();
        android.util.Log.i("MilaOverlay", "MILA_OVERLAY_WINDOW_SHOWN mode=" + mode);
    }

    void update(Map<String, Object> values) {
        if (values != null) {
            String currentMode = String.valueOf(state.getOrDefault("mode", "bubble"));
            state = new HashMap<>(values);
            state.put("mode", currentMode);
        }
        sendState();
    }

    void moveBy(float dxDp, float dyDp) {
        if (!isShown() || params == null) return;
        params.x = Math.max(0, params.x - dp(Math.round(dxDp)));
        params.y = Math.max(0, params.y + dp(Math.round(dyDp)));
        try { windowManager.updateViewLayout(flutterView, params); } catch (Exception ignored) { }
    }

    void hide() {
        if (shown && flutterView != null && windowManager != null) {
            try { windowManager.removeView(flutterView); } catch (Exception ignored) { }
        }
        shown = false;
    }

    void destroy() {
        hide();
        if (flutterView != null) {
            try { flutterView.detachFromFlutterEngine(); } catch (Exception ignored) { }
            flutterView = null;
            surfaceView = null;
        }
        if (engine != null) {
            try { engine.destroy(); } catch (Exception ignored) { }
            engine = null;
        }
        channel = null;
        params = null;
    }

    private void ensureFlutter() {
        if (engine != null && flutterView != null) return;
        Context appContext = context.getApplicationContext();
        FlutterLoader loader = FlutterInjector.instance().flutterLoader();
        loader.startInitialization(appContext);
        loader.ensureInitializationComplete(appContext, null);
        engine = new FlutterEngine(appContext);
        channel = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), CHANNEL);
        channel.setMethodCallHandler(this::handleMethodCall);
        surfaceView = new FlutterSurfaceView(context, true);
        flutterView = new FlutterView(context, surfaceView);
        flutterView.setBackgroundColor(android.graphics.Color.TRANSPARENT);
        flutterView.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_YES);
        flutterView.attachToFlutterEngine(engine);
        engine.getDartExecutor().executeDartEntrypoint(
                new DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "milaOverlayMain"));
    }

    private void handleMethodCall(MethodCall call, MethodChannel.Result result) {
        if ("ready".equals(call.method)) {
            android.util.Log.i("MilaOverlay", "MILA_OVERLAY_DART_READY");
            sendState();
            result.success(true);
            return;
        }
        if ("overlayAction".equals(call.method)) {
            Map<String, Object> arguments = new HashMap<>();
            if (call.arguments instanceof Map) {
                for (Map.Entry<?, ?> entry : ((Map<?, ?>) call.arguments).entrySet()) {
                    if (entry.getKey() != null) arguments.put(String.valueOf(entry.getKey()), entry.getValue());
                }
            }
            Object requested = arguments.remove("action");
            String action = requested == null ? "" : String.valueOf(requested);
            if (listener != null && !action.isEmpty()) listener.onAction(action, arguments);
            result.success(null);
            return;
        }
        result.notImplemented();
    }

    private int gravityForMode(String mode) {
        if ("areaPicker".equals(mode) || "pointPicker".equals(mode)) return Gravity.TOP | Gravity.START;
        if ("nodeDetails".equals(mode) || "notice".equals(mode)) return Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        if ("nodePicker".equals(mode) || "recording".equals(mode)) return Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        return Gravity.TOP | Gravity.END;
    }

    private void sendState() {
        if (channel == null) return;
        try { channel.invokeMethod("updateState", new HashMap<>(state)); } catch (Exception ignored) { }
    }

    private int dp(int value) {
        return Math.round(value * context.getResources().getDisplayMetrics().density);
    }
}
