package com.mila.agent;

import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.TextView;

import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;

/** Small movable wall-clock panel matching the reference timer_panel role. */
final class FloatingClockOverlay {
    private final Context context;
    private final WindowManager windowManager;
    private final Runnable onClose;
    private final float density;
    private FrameLayout root;
    private TextView clock;
    private WindowManager.LayoutParams params;
    private boolean attached;
    private int savedX;
    private int savedY;
    private long lastTickSecond = -1L;

    FloatingClockOverlay(Context context, WindowManager windowManager, int xDp, int yDp, Runnable onClose) {
        this.context = context;
        this.windowManager = windowManager;
        this.savedX = Math.max(0, xDp);
        this.savedY = Math.max(0, yDp);
        this.onClose = onClose;
        this.density = context.getResources().getDisplayMetrics().density;
    }

    void show() {
        if (attached || windowManager == null) return;
        root = new FrameLayout(context);
        LinearLayout pill = new LinearLayout(context);
        pill.setOrientation(LinearLayout.HORIZONTAL);
        pill.setGravity(Gravity.CENTER_VERTICAL);
        pill.setPadding(dp(10), dp(5), dp(5), dp(5));
        GradientDrawable background = new GradientDrawable();
        background.setColor(0xEE25283D);
        background.setCornerRadius(dp(13));
        pill.setBackground(background);
        pill.setElevation(dp(10));

        clock = new TextView(context);
        clock.setTextColor(Color.WHITE);
        clock.setTextSize(16);
        clock.setTypeface(android.graphics.Typeface.MONOSPACE, android.graphics.Typeface.BOLD);
        clock.setGravity(Gravity.CENTER_VERTICAL);
        clock.setContentDescription("Current device time");
        clock.setMinWidth(dp(112));
        pill.addView(clock, new LinearLayout.LayoutParams(0, dp(38), 1f));

        ImageButton close = new ImageButton(context);
        close.setImageResource(R.drawable.ic_mila_close);
        close.setColorFilter(Color.WHITE);
        close.setScaleType(android.widget.ImageView.ScaleType.CENTER_INSIDE);
        close.setPadding(dp(12), dp(12), dp(12), dp(12));
        close.setContentDescription("Close clock panel");
        close.setBackgroundColor(Color.TRANSPARENT);
        pill.addView(close, new LinearLayout.LayoutParams(dp(44), dp(44)));
        close.setOnClickListener(v -> dismissFromUser());

        root.addView(pill, new FrameLayout.LayoutParams(-1, -2, Gravity.CENTER));
        params = new WindowManager.LayoutParams(
                dp(184), dp(54),
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.START;
        params.x = dp(savedX);
        params.y = dp(savedY);
        attachDrag(pill);
        try {
            windowManager.addView(root, params);
            attached = true;
            tick();
        } catch (Exception failure) {
            root = null; clock = null; params = null; attached = false;
        }
    }

    private void tick() {
        if (!attached || clock == null) return;
        long now = System.currentTimeMillis();
        long second = now / 1000L;
        if (second != lastTickSecond) {
            lastTickSecond = second;
            clock.setText(new SimpleDateFormat("HH:mm:ss", Locale.getDefault()).format(new Date(now)));
        }
        clock.postDelayed(this::tick, Math.max(120L, 1000L - (now % 1000L)));
    }

    private void attachDrag(View handle) {
        handle.setOnTouchListener(new View.OnTouchListener() {
            private float downX, downY;
            private int startX, startY;
            private boolean moved;
            @Override public boolean onTouch(View v, MotionEvent event) {
                if (!attached || params == null) return false;
                if (event.getActionMasked() == MotionEvent.ACTION_DOWN) {
                    downX = event.getRawX(); downY = event.getRawY();
                    startX = params.x; startY = params.y; moved = false;
                    return true;
                }
                if (event.getActionMasked() == MotionEvent.ACTION_MOVE) {
                    int dx = Math.round(event.getRawX() - downX);
                    int dy = Math.round(event.getRawY() - downY);
                    if (Math.abs(dx) + Math.abs(dy) > dp(5)) moved = true;
                    if (moved) {
                        int maxX = Math.max(0, context.getResources().getDisplayMetrics().widthPixels - dp(184));
                        int maxY = Math.max(0, context.getResources().getDisplayMetrics().heightPixels - dp(54));
                        params.x = Math.max(0, Math.min(maxX, startX + dx));
                        params.y = Math.max(0, Math.min(maxY, startY + dy));
                        try { windowManager.updateViewLayout(root, params); } catch (Exception ignored) { }
                    }
                    return true;
                }
                if (event.getActionMasked() == MotionEvent.ACTION_UP) {
                    if (moved) {
                        savedX = Math.round(params.x / density);
                        savedY = Math.round(params.y / density);
                        MilaTheme.saveClockPanelPosition(context, savedX, savedY);
                    }
                    return true;
                }
                return event.getActionMasked() == MotionEvent.ACTION_CANCEL;
            }
        });
    }

    int xDp() { return savedX; }
    int yDp() { return savedY; }
    boolean isShown() { return attached; }

    void dismiss() {
        if (attached && root != null) {
            try { windowManager.removeView(root); } catch (Exception ignored) { }
        }
        attached = false; root = null; clock = null; params = null;
    }

    private void dismissFromUser() {
        dismiss();
        if (onClose != null) onClose.run();
    }

    private int dp(float value) { return Math.round(value * density); }
}
