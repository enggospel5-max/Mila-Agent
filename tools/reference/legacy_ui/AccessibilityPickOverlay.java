package com.mila.agent;

import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Small, non-modal floating guide for the accessibility button/input selector. */
final class AccessibilityPickOverlay {
    interface Listener {
        void onCancelled();
        void onExpired();
    }

    private final Context context;
    private final WindowManager windowManager;
    private final Listener listener;
    private final boolean inputOnly;
    private final long timeoutMs;
    private final long startedAt = android.os.SystemClock.elapsedRealtime();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private LinearLayout root;
    private TextView instruction;
    private WindowManager.LayoutParams params;
    private Runnable ticker;
    private boolean attached;
    private boolean finished;

    AccessibilityPickOverlay(Context context, WindowManager windowManager,
                             boolean inputOnly, long timeoutMs, Listener listener) {
        this.context = context;
        this.windowManager = windowManager;
        this.inputOnly = inputOnly;
        this.timeoutMs = Math.max(1000L, timeoutMs);
        this.listener = listener;
    }

    void show() {
        if (attached || windowManager == null) return;
        root = new LinearLayout(context);
        root.setOrientation(LinearLayout.HORIZONTAL);
        root.setGravity(Gravity.CENTER_VERTICAL);
        root.setPadding(dp(12), dp(6), dp(8), dp(6));
        GradientDrawable background = new GradientDrawable();
        background.setColor(0xEE22243A);
        background.setCornerRadius(dp(13));
        root.setBackground(background);
        root.setElevation(dp(12));

        instruction = new TextView(context);
        instruction.setTextColor(Color.WHITE);
        instruction.setTextSize(11);
        instruction.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        instruction.setMaxLines(2);
        instruction.setText(inputOnly ? "PICK INPUT FIELD · tap a field below" : "PICK BUTTON · tap a control below");
        root.addView(instruction, new LinearLayout.LayoutParams(0, dp(42), 1f));

        Button cancel = new Button(context);
        cancel.setText("Cancel");
        cancel.setTextSize(11);
        cancel.setAllCaps(false);
        cancel.setTextColor(Color.WHITE);
        cancel.setMinWidth(dp(64));
        cancel.setMinHeight(dp(38));
        cancel.setPadding(dp(6), 0, dp(6), 0);
        GradientDrawable buttonBg = new GradientDrawable();
        buttonBg.setColor(0xFF4A4D69);
        buttonBg.setCornerRadius(dp(9));
        cancel.setBackground(buttonBg);
        cancel.setOnClickListener(v -> {
            if (finished) return;
            finished = true;
            dismiss();
            listener.onCancelled();
        });
        root.addView(cancel, new LinearLayout.LayoutParams(-2, dp(40)));

        params = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, dp(58),
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        params.y = dp(22);
        try {
            windowManager.addView(root, params);
            attached = true;
            updateCountdown();
            ticker = new Runnable() {
                @Override public void run() {
                    if (!attached || finished) return;
                    long remaining = timeoutMs - (android.os.SystemClock.elapsedRealtime() - startedAt);
                    if (remaining <= 0L) {
                        finished = true;
                        dismiss();
                        listener.onExpired();
                        return;
                    }
                    updateCountdown();
                    handler.postDelayed(this, 250L);
                }
            };
            handler.postDelayed(ticker, 250L);
        } catch (Exception failure) {
            dismiss();
            listener.onExpired();
        }
    }

    private void updateCountdown() {
        if (instruction == null) return;
        long remaining = Math.max(0L, timeoutMs - (android.os.SystemClock.elapsedRealtime() - startedAt));
        long seconds = (remaining + 999L) / 1000L;
        instruction.setText((inputOnly ? "PICK INPUT FIELD" : "PICK BUTTON / CONTROL")
                + "  ·  tap the target below  ·  " + seconds + "s");
    }

    void dismiss() {
        if (ticker != null) handler.removeCallbacks(ticker);
        ticker = null;
        if (attached && root != null && windowManager != null) {
            try { windowManager.removeView(root); } catch (Exception ignored) { }
        }
        attached = false;
        root = null;
        instruction = null;
        params = null;
    }

    private int dp(float value) {
        return Math.round(value * context.getResources().getDisplayMetrics().density);
    }
}
