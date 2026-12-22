package com.mila.agent;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.PorterDuff;
import android.graphics.PorterDuffXfermode;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Interactive screen-area picker with adjustable edge/corner handles and move support. */
final class AreaSelectionOverlay {
    interface Listener { void selected(int left, int top, int right, int bottom); void cancelled(); }
    private final Context context;
    private final WindowManager windowManager;
    private final Listener listener;
    private final String title;
    private FrameLayout root;
    private SelectionView selection;
    private boolean attached;

    AreaSelectionOverlay(Context context, WindowManager windowManager, String title, Listener listener) {
        this.context = context; this.windowManager = windowManager; this.title = title; this.listener = listener;
    }

    void show() {
        if (attached || windowManager == null) return;
        root = new FrameLayout(context);
        selection = new SelectionView(context);
        selection.setLayerType(View.LAYER_TYPE_SOFTWARE, null);
        root.addView(selection, new FrameLayout.LayoutParams(-1, -1));
        TextView heading = new TextView(context);
        heading.setText((title == null || title.trim().isEmpty() ? "Select screen area" : title)
                + "\nDrag to draw · move inside · resize with handles");
        heading.setTextColor(Color.WHITE); heading.setTextSize(14); heading.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        heading.setGravity(Gravity.CENTER); heading.setPadding(16, 12, 16, 12); heading.setBackgroundColor(0xDD25263A);
        FrameLayout.LayoutParams hp = new FrameLayout.LayoutParams(-1, -2, Gravity.TOP);
        hp.setMargins(16, 24, 16, 0); root.addView(heading, hp);

        LinearLayout actions = new LinearLayout(context); actions.setOrientation(LinearLayout.HORIZONTAL);
        actions.setPadding(8, 6, 8, 6); actions.setBackgroundColor(0xE6222335);
        Button cancel = new Button(context); cancel.setText("Cancel");
        Button clear = new Button(context); clear.setText("Clear");
        Button use = new Button(context); use.setText("Use area"); use.setEnabled(false);
        actions.addView(cancel, new LinearLayout.LayoutParams(0, -2, 1));
        actions.addView(clear, new LinearLayout.LayoutParams(0, -2, 1));
        actions.addView(use, new LinearLayout.LayoutParams(0, -2, 1));
        FrameLayout.LayoutParams ap = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        ap.setMargins(16, 0, 16, 28); root.addView(actions, ap);
        cancel.setOnClickListener(v -> close(false));
        clear.setOnClickListener(v -> { selection.clearSelection(); use.setEnabled(false); });
        use.setOnClickListener(v -> {
            int[] bounds = selection.bounds();
            if (bounds == null) return;
            close(true, bounds);
        });
        selection.setSelectionChangedListener(() -> use.setEnabled(selection.bounds() != null));

        WindowManager.LayoutParams params = new WindowManager.LayoutParams(
                WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.START;
        try { windowManager.addView(root, params); attached = true; }
        catch (Exception failure) { root = null; selection = null; listener.cancelled(); }
    }

    private void close(boolean chosen) { close(chosen, null); }
    private void close(boolean chosen, int[] bounds) {
        dismiss();
        if (chosen && bounds != null) listener.selected(bounds[0], bounds[1], bounds[2], bounds[3]);
        else listener.cancelled();
    }
    void dismiss() {
        if (attached && root != null) try { windowManager.removeView(root); } catch (Exception ignored) { }
        attached = false; root = null; selection = null;
    }

    private static final class SelectionView extends View {
        private static final int MODE_NONE = 0;
        private static final int MODE_NEW = 1;
        private static final int MODE_MOVE = 2;
        private static final int MODE_RESIZE = 3;
        private static final int MIN_SIZE_PX = 8;

        private final Paint shade = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint clear = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint outline = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint handleFill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint handleStroke = new Paint(Paint.ANTI_ALIAS_FLAG);
        private ScreenAreaPolicy.Bounds selected;
        private ScreenAreaPolicy.Bounds preview;
        private int mode = MODE_NONE;
        private int activeHandle = ScreenAreaPolicy.HANDLE_NONE;
        private float downX, downY;
        private float handleRadius;

        private Runnable selectionChanged;

        SelectionView(Context context) {
            super(context);
            float density = getResources().getDisplayMetrics().density;
            handleRadius = Math.max(10f, 10f * density);
            shade.setColor(0x77000000);
            clear.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.CLEAR));
            outline.setColor(0xFFB7B1FF); outline.setStyle(Paint.Style.STROKE);
            outline.setStrokeWidth(Math.max(2f, 2f * density));
            label.setColor(Color.WHITE); label.setTextSize(13f * density); label.setTypeface(Typeface.DEFAULT_BOLD);
            handleFill.setColor(0xFF2B2850); handleFill.setStyle(Paint.Style.FILL);
            handleStroke.setColor(Color.WHITE); handleStroke.setStyle(Paint.Style.STROKE);
            handleStroke.setStrokeWidth(Math.max(1.5f, 1.5f * density));
            setClickable(true);
        }

        void setSelectionChangedListener(Runnable listener) { selectionChanged = listener; }
        void clearSelection() { selected = null; preview = null; mode = MODE_NONE; invalidate(); notifySelectionChanged(); }

        @Override protected void onDraw(Canvas canvas) {
            super.onDraw(canvas);
            int save = canvas.saveLayer(0, 0, getWidth(), getHeight(), null);
            canvas.drawRect(0, 0, getWidth(), getHeight(), shade);
            ScreenAreaPolicy.Bounds visible = preview != null ? preview : selected;
            if (visible != null) {
                RectF rect = rect(visible);
                canvas.drawRoundRect(rect, 3, 3, clear);
                canvas.drawRoundRect(rect, 3, 3, outline);
                float density = getResources().getDisplayMetrics().density;
                String dimensions = visible.width() + " × " + visible.height();
                canvas.drawText(dimensions, Math.max(10f, rect.left), Math.max(48f, rect.top - 10f * density), label);
                drawHandles(canvas, visible);
            }
            canvas.restoreToCount(save);
        }

        private void drawHandles(Canvas canvas, ScreenAreaPolicy.Bounds bounds) {
            float cx = (bounds.left + bounds.right) / 2f;
            float cy = (bounds.top + bounds.bottom) / 2f;
            float[][] points = {
                    {bounds.left, bounds.top}, {cx, bounds.top}, {bounds.right, bounds.top},
                    {bounds.right, cy}, {bounds.right, bounds.bottom}, {cx, bounds.bottom},
                    {bounds.left, bounds.bottom}, {bounds.left, cy}
            };
            float radius = Math.max(5f, handleRadius * 0.52f);
            for (float[] point : points) {
                canvas.drawCircle(point[0], point[1], radius, handleFill);
                canvas.drawCircle(point[0], point[1], radius, handleStroke);
            }
        }

        @Override public boolean onTouchEvent(MotionEvent event) {
            float x = clamp(event.getX(), 0, getWidth());
            float y = clamp(event.getY(), 0, getHeight());
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    downX = x; downY = y;
                    activeHandle = ScreenAreaPolicy.hitHandle(selected, x, y, handleRadius * 1.7f);
                    if (activeHandle != ScreenAreaPolicy.HANDLE_NONE) mode = MODE_RESIZE;
                    else if (selected != null && selected.contains(x, y)) mode = MODE_MOVE;
                    else mode = MODE_NEW;
                    preview = selected;
                    return true;
                case MotionEvent.ACTION_MOVE:
                    updatePreview(x, y);
                    return true;
                case MotionEvent.ACTION_UP:
                    updatePreview(x, y);
                    if (preview != null && preview.width() >= MIN_SIZE_PX && preview.height() >= MIN_SIZE_PX) {
                        selected = preview;
                    } else if (mode == MODE_NEW) {
                        selected = null;
                    }
                    preview = null; mode = MODE_NONE; activeHandle = ScreenAreaPolicy.HANDLE_NONE;
                    invalidate(); notifySelectionChanged();
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    preview = null; mode = MODE_NONE; activeHandle = ScreenAreaPolicy.HANDLE_NONE;
                    invalidate(); return true;
                default:
                    return true;
            }
        }

        private void updatePreview(float x, float y) {
            if (mode == MODE_NEW) {
                preview = ScreenAreaPolicy.normalize(downX, downY, x, y, getWidth(), getHeight(), MIN_SIZE_PX);
            } else if (mode == MODE_MOVE && selected != null) {
                preview = ScreenAreaPolicy.translate(selected, x - downX, y - downY, getWidth(), getHeight());
            } else if (mode == MODE_RESIZE && selected != null) {
                preview = ScreenAreaPolicy.resize(selected, activeHandle, x, y,
                        getWidth(), getHeight(), MIN_SIZE_PX);
            }
            invalidate();
        }

        int[] bounds() { return selected == null ? null : selected.toArray(); }

        private void notifySelectionChanged() {
            if (selectionChanged != null) selectionChanged.run();
        }

        private static RectF rect(ScreenAreaPolicy.Bounds bounds) {
            return new RectF(bounds.left, bounds.top, bounds.right, bounds.bottom);
        }
        private static float clamp(float value, float minimum, float maximum) {
            return Math.max(minimum, Math.min(maximum, value));
        }
    }
}
