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

/** Interactive full-screen area picker, restricted to Mila's enabled accessibility service. */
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
        heading.setText((title == null || title.trim().isEmpty() ? "Select screen area" : title) + "\nDrag to mark the rectangle");
        heading.setTextColor(Color.WHITE); heading.setTextSize(14); heading.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        heading.setGravity(Gravity.CENTER); heading.setPadding(16, 12, 16, 12); heading.setBackgroundColor(0xDD25263A);
        FrameLayout.LayoutParams hp = new FrameLayout.LayoutParams(-1, -2, Gravity.TOP);
        hp.setMargins(16, 24, 16, 0); root.addView(heading, hp);
        LinearLayout actions = new LinearLayout(context); actions.setOrientation(LinearLayout.HORIZONTAL);
        actions.setPadding(8, 6, 8, 6); actions.setBackgroundColor(0xE6222335);
        Button cancel = new Button(context); cancel.setText("Cancel");
        Button use = new Button(context); use.setText("Use area");
        actions.addView(cancel, new LinearLayout.LayoutParams(0, -2, 1));
        actions.addView(use, new LinearLayout.LayoutParams(0, -2, 1));
        FrameLayout.LayoutParams ap = new FrameLayout.LayoutParams(-1, -2, Gravity.BOTTOM);
        ap.setMargins(16, 0, 16, 28); root.addView(actions, ap);
        cancel.setOnClickListener(v -> close(false));
        use.setOnClickListener(v -> { int[] bounds = selection.bounds(); if (bounds == null) return; close(true, bounds); });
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
        private final Paint shade = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint clear = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint outline = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint label = new Paint(Paint.ANTI_ALIAS_FLAG);
        private float sx, sy, ex, ey; private boolean started, valid;
        SelectionView(Context context) {
            super(context); shade.setColor(0x77000000);
            clear.setXfermode(new PorterDuffXfermode(PorterDuff.Mode.CLEAR));
            outline.setColor(0xFFB7B1FF); outline.setStyle(Paint.Style.STROKE); outline.setStrokeWidth(3f);
            label.setColor(Color.WHITE); label.setTextSize(13f); label.setTypeface(Typeface.DEFAULT_BOLD);
            setClickable(true);
        }
        @Override protected void onDraw(Canvas canvas) {
            super.onDraw(canvas); int save = canvas.saveLayer(0, 0, getWidth(), getHeight(), null);
            canvas.drawRect(0, 0, getWidth(), getHeight(), shade);
            if (started) {
                RectF r = rect(); canvas.drawRoundRect(r, 3, 3, clear); canvas.drawRoundRect(r, 3, 3, outline);
                canvas.drawText(Math.round(r.width()) + " × " + Math.round(r.height()), Math.max(10, r.left), Math.max(48, r.top - 10), label);
            }
            canvas.restoreToCount(save);
        }
        @Override public boolean onTouchEvent(MotionEvent event) {
            switch (event.getActionMasked()) {
                case MotionEvent.ACTION_DOWN: sx = clamp(event.getX(), 0, getWidth()); sy = clamp(event.getY(), 0, getHeight()); ex=sx; ey=sy; started=true; valid=false; invalidate(); return true;
                case MotionEvent.ACTION_MOVE: if (!started) return false; ex=clamp(event.getX(),0,getWidth()); ey=clamp(event.getY(),0,getHeight()); invalidate(); return true;
                case MotionEvent.ACTION_UP: if (!started) return false; ex=clamp(event.getX(),0,getWidth()); ey=clamp(event.getY(),0,getHeight()); valid=Math.abs(ex-sx)>=8 && Math.abs(ey-sy)>=8; invalidate(); return true;
                case MotionEvent.ACTION_CANCEL: started=false; valid=false; invalidate(); return true;
                default: return true;
            }
        }
        int[] bounds() {
            if (!valid) return null; RectF r=rect(); int l=Math.max(0,Math.round(r.left)), t=Math.max(0,Math.round(r.top));
            int rr=Math.max(l+1,Math.round(r.right)), bb=Math.max(t+1,Math.round(r.bottom)); return new int[]{l,t,rr,bb};
        }
        private RectF rect() { return new RectF(Math.min(sx,ex),Math.min(sy,ey),Math.max(sx,ex),Math.max(sy,ey)); }
        private static float clamp(float v,float lo,float hi) { return Math.max(lo,Math.min(hi,v)); }
    }
}
