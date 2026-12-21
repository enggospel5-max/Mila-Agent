package com.mila.agent;

import android.content.Context;
import android.graphics.Color;
import android.graphics.PixelFormat;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

/** Floating confirmation sheet for the selected AccessibilityNodeInfo attributes. */
final class PickedNodeDetailOverlay {
    interface Listener {
        void onUse();
        void onReselect();
        void onCancel();
    }

    private final Context context;
    private final WindowManager windowManager;
    private final Listener listener;
    private final boolean inputOnly;
    private final String label, text, resourceId, description, className, packageName;
    private final int left, top, right, bottom;
    private LinearLayout root;
    private boolean attached;

    PickedNodeDetailOverlay(Context context, WindowManager windowManager, boolean inputOnly,
                            String label, String text, String resourceId, String description,
                            String className, String packageName,
                            int left, int top, int right, int bottom, Listener listener) {
        this.context = context;
        this.windowManager = windowManager;
        this.inputOnly = inputOnly;
        this.label = safe(label);
        this.text = safe(text);
        this.resourceId = safe(resourceId);
        this.description = safe(description);
        this.className = safe(className);
        this.packageName = safe(packageName);
        this.left = left; this.top = top; this.right = right; this.bottom = bottom;
        this.listener = listener;
    }

    void show() {
        if (attached || windowManager == null) return;
        root = new LinearLayout(context);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(14), dp(10), dp(14), dp(10));
        GradientDrawable panel = new GradientDrawable();
        panel.setColor(0xF0222438);
        panel.setCornerRadius(dp(18));
        panel.setStroke(dp(1), 0xFF535875);
        root.setBackground(panel);
        root.setElevation(dp(14));

        LinearLayout header = new LinearLayout(context);
        header.setOrientation(LinearLayout.HORIZONTAL);
        header.setGravity(Gravity.CENTER_VERTICAL);
        TextView title = new TextView(context);
        title.setText(inputOnly ? "INPUT FIELD DETAILS" : "BUTTON / CONTROL DETAILS");
        title.setTextColor(Color.WHITE);
        title.setTextSize(10);
        title.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        header.addView(title, new LinearLayout.LayoutParams(0, dp(36), 1f));
        ImageButton close = iconButton(R.drawable.ic_mila_close, "Close selected control details");
        close.setOnClickListener(v -> listener.onCancel());
        header.addView(close, new LinearLayout.LayoutParams(dp(44), dp(44)));
        root.addView(header);

        TextView selected = new TextView(context);
        selected.setText(label.isEmpty() ? "(no visible label)" : label);
        selected.setTextColor(0xFFFFFFFF);
        selected.setTextSize(14);
        selected.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        selected.setMaxLines(2);
        root.addView(selected, new LinearLayout.LayoutParams(-1, -2));

        ScrollView scroll = new ScrollView(context);
        LinearLayout details = new LinearLayout(context);
        details.setOrientation(LinearLayout.VERTICAL);
        details.setPadding(0, dp(7), 0, dp(5));
        row(details, "TEXT", text);
        row(details, "RESOURCE ID", resourceId);
        row(details, "CONTENT DESCRIPTION", description);
        row(details, "CLASS", className);
        row(details, "PACKAGE", packageName);
        row(details, "SCREEN BOUNDS", left + ", " + top + "  →  " + right + ", " + bottom);
        scroll.addView(details);
        root.addView(scroll, new LinearLayout.LayoutParams(-1, dp(166)));

        LinearLayout actions = new LinearLayout(context);
        actions.setOrientation(LinearLayout.HORIZONTAL);
        actions.setGravity(Gravity.CENTER);
        actions.addView(actionCell(R.drawable.ic_mila_refresh, "Reselect", "Choose another control", listener::onReselect),
                new LinearLayout.LayoutParams(0, dp(54), 1f));
        actions.addView(actionCell(R.drawable.ic_mila_close, "Cancel", "Discard this selection", listener::onCancel),
                new LinearLayout.LayoutParams(0, dp(54), 1f));
        actions.addView(actionCell(R.drawable.ic_mila_check, "Use", "Use these matching attributes", listener::onUse),
                new LinearLayout.LayoutParams(0, dp(54), 1f));
        root.addView(actions);

        FrameLayout host = new FrameLayout(context);
        host.setPadding(dp(8), 0, dp(8), 0);
        host.addView(root, new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM));
        WindowManager.LayoutParams params = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.WRAP_CONTENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL;
        params.y = dp(16);
        try {
            windowManager.addView(host, params);
            root.setTag(host);
            attached = true;
        } catch (Exception failure) {
            root = null;
            attached = false;
            listener.onCancel();
        }
    }

    private void row(LinearLayout parent, String label, String value) {
        LinearLayout line = new LinearLayout(context);
        line.setOrientation(LinearLayout.VERTICAL);
        line.setPadding(0, dp(3), 0, dp(3));
        TextView key = new TextView(context);
        key.setText(label);
        key.setTextColor(0xFFB9C0DE);
        key.setTextSize(8);
        key.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        line.addView(key);
        TextView content = new TextView(context);
        content.setText(value.isEmpty() ? "—" : value);
        content.setTextColor(Color.WHITE);
        content.setTextSize(10);
        content.setMaxLines(2);
        content.setEllipsize(android.text.TextUtils.TruncateAt.END);
        line.addView(content);
        parent.addView(line, new LinearLayout.LayoutParams(-1, -2));
    }

    private ImageButton iconButton(int drawable, String description) {
        ImageButton button = new ImageButton(context);
        button.setImageResource(drawable);
        button.setColorFilter(Color.WHITE);
        button.setScaleType(android.widget.ImageView.ScaleType.CENTER_INSIDE);
        button.setPadding(dp(12), dp(12), dp(12), dp(12));
        button.setContentDescription(description);
        button.setBackgroundColor(Color.TRANSPARENT);
        return button;
    }

    private LinearLayout actionCell(int icon, String caption, String description, Runnable action) {
        LinearLayout cell = new LinearLayout(context);
        cell.setOrientation(LinearLayout.VERTICAL);
        cell.setGravity(Gravity.CENTER);
        ImageButton button = iconButton(icon, description);
        button.setOnClickListener(v -> action.run());
        cell.addView(button, new LinearLayout.LayoutParams(dp(46), dp(40)));
        TextView label = new TextView(context);
        label.setText(caption);
        label.setTextColor(Color.WHITE);
        label.setTextSize(8);
        label.setGravity(Gravity.CENTER);
        cell.addView(label, new LinearLayout.LayoutParams(-1, dp(12)));
        return cell;
    }

    void dismiss() {
        if (!attached || root == null) return;
        Object host = root.getTag();
        if (host instanceof android.view.View) {
            try { windowManager.removeView((android.view.View) host); } catch (Exception ignored) { }
        }
        attached = false;
        root = null;
    }

    private static String safe(String value) { return value == null ? "" : value.trim(); }
    private int dp(float value) { return Math.round(value * context.getResources().getDisplayMetrics().density); }
}
