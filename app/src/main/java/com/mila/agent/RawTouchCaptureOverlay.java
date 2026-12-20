package com.mila.agent;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.util.DisplayMetrics;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.ArrayList;
import java.util.LinkedHashMap;

/** Separate top toolbar and touch-capture window so text entry can pass through normally. */
final class RawTouchCaptureOverlay {
    interface Listener {
        void onGestureCaptured(JSONObject gesture);
        void onUndo();
        void onPauseChanged(boolean paused);
        void onStop();
    }

    private static final int MAX_POINTERS = 10;
    private static final int MAX_POINTS_PER_POINTER = 180;
    private final Context context;
    private final WindowManager windowManager;
    private final Listener listener;
    private CaptureSurface captureSurface;
    private LinearLayout toolbar;
    private TextView status;
    private Button undoButton;
    private Button pauseButton;
    private WindowManager.LayoutParams captureParams;
    private WindowManager.LayoutParams toolbarParams;
    private boolean toolbarAttached;
    private boolean captureAttached;
    private boolean paused;
    private boolean captureEnabled = true;
    private int gestureCount;
    private final LinkedHashMap<Integer, PointerTrace> traces = new LinkedHashMap<>();
    private long gestureStartEventTime;

    RawTouchCaptureOverlay(Context context, WindowManager windowManager, Listener listener) {
        this.context = context;
        this.windowManager = windowManager;
        this.listener = listener;
    }

    void show() {
        if (toolbarAttached || windowManager == null) return;
        captureSurface = new CaptureSurface(context);
        toolbar = new LinearLayout(context);
        toolbar.setOrientation(LinearLayout.HORIZONTAL);
        toolbar.setGravity(Gravity.CENTER_VERTICAL);
        toolbar.setPadding(dp(8), dp(5), dp(8), dp(5));
        GradientDrawable background = new GradientDrawable();
        background.setColor(0xEE202238);
        background.setCornerRadius(dp(12));
        toolbar.setBackground(background);
        toolbar.setElevation(dp(10));

        status = new TextView(context);
        status.setTextColor(Color.WHITE);
        status.setTextSize(11);
        status.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        status.setText("● TOUCH RECORDING");
        status.setMaxLines(1);
        toolbar.addView(status, new LinearLayout.LayoutParams(0, dp(40), 1f));

        undoButton = toolbarButton("Undo");
        undoButton.setOnClickListener(v -> listener.onUndo());
        toolbar.addView(undoButton, buttonParams());

        pauseButton = toolbarButton("Pause");
        pauseButton.setOnClickListener(v -> {
            paused = !paused;
            pauseButton.setText(paused ? "Resume" : "Pause");
            updateStatus();
            listener.onPauseChanged(paused);
        });
        toolbar.addView(pauseButton, buttonParams());

        Button stopButton = toolbarButton("Stop");
        stopButton.setOnClickListener(v -> listener.onStop());
        toolbar.addView(stopButton, buttonParams());

        captureParams = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        captureParams.gravity = Gravity.TOP | Gravity.START;

        toolbarParams = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, dp(52),
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        toolbarParams.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        toolbarParams.y = dp(24);

        try {
            // Add the touch window first; the separate toolbar is always above it.
            attachCaptureWindow();
            windowManager.addView(toolbar, toolbarParams);
            toolbarAttached = true;
            updateStatus();
        } catch (Exception failure) {
            dismiss();
            listener.onStop();
        }
    }

    void dismiss() {
        clearGesture();
        detachCaptureWindow();
        if (toolbarAttached && toolbar != null) {
            try { windowManager.removeView(toolbar); } catch (Exception ignored) { }
        }
        toolbarAttached = false;
        toolbar = null;
        captureSurface = null;
        status = null;
        undoButton = null;
        pauseButton = null;
        captureParams = null;
        toolbarParams = null;
    }

    boolean isAttached() { return toolbarAttached; }

    void setGestureCount(int count) {
        gestureCount = Math.max(0, count);
        updateStatus();
    }

    void setCaptureEnabled(boolean enabled) {
        captureEnabled = enabled;
        if (!toolbarAttached) return;
        if (captureEnabled && !paused) attachCaptureWindow();
        else detachCaptureWindow();
        updateStatus();
    }

    private void attachCaptureWindow() {
        if (captureAttached || captureSurface == null || captureParams == null) return;
        try {
            windowManager.addView(captureSurface, captureParams);
            captureAttached = true;
        } catch (Exception ignored) { captureAttached = false; }
    }

    private void detachCaptureWindow() {
        if (!captureAttached || captureSurface == null) return;
        try { windowManager.removeView(captureSurface); } catch (Exception ignored) { }
        captureAttached = false;
        clearGesture();
    }

    private void updateStatus() {
        if (status == null) return;
        String prefix = paused ? "Ⅱ PAUSED" : (captureEnabled ? "● TOUCH RECORDING" : "⌨ TEXT INPUT");
        status.setText(prefix + "  ·  " + gestureCount + " gestures");
        if (pauseButton != null) pauseButton.setText(paused ? "Resume" : "Pause");
    }

    private Button toolbarButton(String label) {
        Button button = new Button(context);
        button.setText(label);
        button.setAllCaps(false);
        button.setTextSize(10);
        button.setTextColor(Color.WHITE);
        button.setMinWidth(dp(48));
        button.setMinHeight(dp(38));
        button.setPadding(dp(5), 0, dp(5), 0);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0xFF41445F);
        bg.setCornerRadius(dp(8));
        button.setBackground(bg);
        return button;
    }

    private LinearLayout.LayoutParams buttonParams() {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-2, dp(40));
        params.leftMargin = dp(4);
        return params;
    }

    private int dp(float value) {
        return Math.round(value * context.getResources().getDisplayMetrics().density);
    }

    private void begin(MotionEvent event) {
        clearGesture();
        gestureStartEventTime = event.getEventTime();
        for (int i = 0; i < event.getPointerCount() && i < MAX_POINTERS; i++) {
            PointerTrace trace = new PointerTrace(event.getPointerId(i), 0L);
            traces.put(trace.pointerId, trace);
            append(trace, event.getX(i), event.getY(i), event.getEventTime());
        }
        if (captureSurface != null) captureSurface.invalidate();
    }

    private void addPointer(MotionEvent event, int pointerIndex) {
        if (pointerIndex < 0 || pointerIndex >= event.getPointerCount() || traces.size() >= MAX_POINTERS) return;
        int pointerId = event.getPointerId(pointerIndex);
        if (traces.containsKey(pointerId)) return;
        long downOffset = Math.max(0L, event.getEventTime() - gestureStartEventTime);
        PointerTrace trace = new PointerTrace(pointerId, downOffset);
        traces.put(pointerId, trace);
        append(trace, event.getX(pointerIndex), event.getY(pointerIndex), event.getEventTime());
    }

    private void sampleHistorical(MotionEvent event) {
        int[] location = new int[2];
        if (captureSurface != null) captureSurface.getLocationOnScreen(location);
        for (int h = 0; h < event.getHistorySize(); h++) {
            long time = event.getHistoricalEventTime(h);
            for (int i = 0; i < event.getPointerCount(); i++) {
                PointerTrace trace = traces.get(event.getPointerId(i));
                if (trace != null && trace.upOffset < 0L) {
                    appendAbsolute(trace, event.getHistoricalX(i, h) + location[0],
                            event.getHistoricalY(i, h) + location[1], time);
                }
            }
        }
    }

    private void sampleCurrent(MotionEvent event) {
        int[] location = new int[2];
        if (captureSurface != null) captureSurface.getLocationOnScreen(location);
        for (int i = 0; i < event.getPointerCount(); i++) {
            PointerTrace trace = traces.get(event.getPointerId(i));
            if (trace != null && trace.upOffset < 0L)
                appendAbsolute(trace, event.getX(i) + location[0], event.getY(i) + location[1], event.getEventTime());
        }
    }

    private void append(PointerTrace trace, float x, float y, long eventTime) {
        int[] location = new int[2];
        if (captureSurface != null) captureSurface.getLocationOnScreen(location);
        appendAbsolute(trace, x + location[0], y + location[1], eventTime);
    }

    private void appendAbsolute(PointerTrace trace, float x, float y, long eventTime) {
        long time = Math.max(trace.downOffset, eventTime - gestureStartEventTime);
        TouchPoint last = trace.points.isEmpty() ? null : trace.points.get(trace.points.size() - 1);
        if (last != null && trace.points.size() >= MAX_POINTS_PER_POINTER) {
            if (Math.abs(last.x - x) < 3f && Math.abs(last.y - y) < 3f) return;
            if (trace.points.size() > MAX_POINTS_PER_POINTER) return;
            trace.points.add(new TouchPoint(x, y, time));
            return;
        }
        if (last != null && last.timeMs == time && Math.abs(last.x - x) < 0.5f && Math.abs(last.y - y) < 0.5f) return;
        if (trace.points.size() < MAX_POINTS_PER_POINTER) trace.points.add(new TouchPoint(x, y, time));
    }

    private void finish(MotionEvent event) {
        sampleHistorical(event);
        sampleCurrent(event);
        long endOffset = Math.max(0L, event.getEventTime() - gestureStartEventTime);
        JSONArray fingers = new JSONArray();
        long maxEnd = endOffset;
        for (PointerTrace trace : traces.values()) {
            if (trace.points.isEmpty()) continue;
            if (trace.upOffset < 0L) trace.upOffset = Math.max(trace.downOffset, endOffset);
            JSONObject finger = new JSONObject();
            JSONArray points = new JSONArray();
            try {
                finger.put("pointer_id", trace.pointerId);
                finger.put("down_ms", trace.downOffset);
                finger.put("duration_ms", Math.max(45L, Math.min(60000L, trace.upOffset - trace.downOffset)));
                for (TouchPoint point : trace.points) {
                    points.put(new JSONObject().put("x", Math.round(point.x))
                            .put("y", Math.round(point.y)).put("t_ms", point.timeMs));
                }
                finger.put("points", points);
                fingers.put(finger);
                maxEnd = Math.max(maxEnd, trace.upOffset);
            } catch (Exception ignored) { }
        }
        JSONObject action = new JSONObject();
        try {
            DisplayMetrics metrics = new DisplayMetrics();
            if (windowManager != null) windowManager.getDefaultDisplay().getRealMetrics(metrics);
            action.put("type", "multi_swipe");
            action.put("fingers", fingers);
            action.put("gesture_duration_ms", Math.max(45L, Math.min(60000L, maxEnd)));
            action.put("screen_width_px", Math.max(1, metrics.widthPixels));
            action.put("screen_height_px", Math.max(1, metrics.heightPixels));
            action.put("raw_touch_recording", true);
            action.put("delay_ms", 180);
        } catch (Exception ignored) { }
        clearGesture();
        if (fingers.length() > 0) listener.onGestureCaptured(action);
    }

    private void clearGesture() {
        traces.clear();
        gestureStartEventTime = 0L;
        if (captureSurface != null) captureSurface.invalidate();
    }

    private final class CaptureSurface extends View {
        private final Paint trail = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint pointPaint = new Paint(Paint.ANTI_ALIAS_FLAG);
        CaptureSurface(Context context) {
            super(context);
            setClickable(true);
            setLayerType(View.LAYER_TYPE_SOFTWARE, null);
            trail.setColor(0xBB8D84FF);
            trail.setStrokeWidth(dp(3));
            trail.setStyle(Paint.Style.STROKE);
            trail.setStrokeCap(Paint.Cap.ROUND);
            trail.setStrokeJoin(Paint.Join.ROUND);
            pointPaint.setColor(0xFFE5DFFF);
            pointPaint.setStyle(Paint.Style.FILL);
        }
        @Override protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            int[] location = new int[2];
            getLocationOnScreen(location);
            for (PointerTrace trace : traces.values()) {
                if (trace.points.isEmpty()) continue;
                Path path = new Path();
                TouchPoint first = trace.points.get(0);
                path.moveTo(first.x - location[0], first.y - location[1]);
                for (int i = 1; i < trace.points.size(); i++) {
                    TouchPoint p = trace.points.get(i);
                    path.lineTo(p.x - location[0], p.y - location[1]);
                }
                canvas.drawPath(path, trail);
                TouchPoint last = trace.points.get(trace.points.size() - 1);
                canvas.drawCircle(last.x - location[0], last.y - location[1], dp(5), pointPaint);
            }
        }
        @Override public boolean onTouchEvent(MotionEvent event) {
            if (!captureEnabled || paused) return false;
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    begin(event);
                    return true;
                case MotionEvent.ACTION_POINTER_DOWN:
                    sampleHistorical(event);
                    sampleCurrent(event);
                    addPointer(event, event.getActionIndex());
                    invalidate();
                    return true;
                case MotionEvent.ACTION_MOVE:
                    sampleHistorical(event);
                    sampleCurrent(event);
                    invalidate();
                    return true;
                case MotionEvent.ACTION_POINTER_UP: {
                    sampleHistorical(event);
                    sampleCurrent(event);
                    PointerTrace trace = traces.get(event.getPointerId(event.getActionIndex()));
                    if (trace != null) trace.upOffset = Math.max(trace.downOffset, event.getEventTime() - gestureStartEventTime);
                    invalidate();
                    return true;
                }
                case MotionEvent.ACTION_UP:
                    finish(event);
                    invalidate();
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    clearGesture();
                    return true;
                default:
                    return true;
            }
        }
    }

    private static final class PointerTrace {
        final int pointerId;
        final long downOffset;
        long upOffset = -1L;
        final ArrayList<TouchPoint> points = new ArrayList<>();
        PointerTrace(int pointerId, long downOffset) { this.pointerId = pointerId; this.downOffset = downOffset; }
    }
    private static final class TouchPoint {
        final float x, y;
        final long timeMs;
        TouchPoint(float x, float y, long timeMs) { this.x=x; this.y=y; this.timeMs=timeMs; }
    }
}
