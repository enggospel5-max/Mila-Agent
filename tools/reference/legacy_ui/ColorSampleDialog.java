package com.mila.agent;

import android.app.Activity;
import android.app.AlertDialog;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.drawable.GradientDrawable;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

/** Local screenshot color sampler. The caller transfers ownership of the bitmap to this dialog. */
final class ColorSampleDialog {
    interface Listener { void selected(String hex); }

    private ColorSampleDialog() { }

    static void show(Activity activity, Bitmap frame, Listener listener) {
        if (activity == null || activity.isFinishing() || frame == null || frame.isRecycled()) {
            if (frame != null && !frame.isRecycled()) frame.recycle();
            return;
        }

        int pad = dp(activity, 12);
        LinearLayout content = new LinearLayout(activity);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(pad, dp(activity, 4), pad, dp(activity, 4));

        TextView instruction = new TextView(activity);
        instruction.setText("Tap a pixel in the captured screen to sample its color. The screenshot stays on this device.");
        instruction.setTextColor(Color.rgb(80, 82, 102));
        instruction.setTextSize(13);
        instruction.setPadding(0, 0, 0, dp(activity, 8));
        content.addView(instruction, new LinearLayout.LayoutParams(-1, -2));

        ImageView preview = new ImageView(activity);
        preview.setImageBitmap(frame);
        preview.setScaleType(ImageView.ScaleType.FIT_CENTER);
        preview.setBackgroundColor(Color.rgb(24, 25, 38));
        int previewHeight = Math.max(dp(activity, 220),
                Math.round(activity.getResources().getDisplayMetrics().heightPixels * 0.53f));
        content.addView(preview, new LinearLayout.LayoutParams(-1, previewHeight));

        LinearLayout sampleRow = new LinearLayout(activity);
        sampleRow.setOrientation(LinearLayout.HORIZONTAL);
        sampleRow.setGravity(Gravity.CENTER_VERTICAL);
        sampleRow.setPadding(0, dp(activity, 10), 0, dp(activity, 4));
        View swatch = new View(activity);
        GradientDrawable swatchBackground = new GradientDrawable();
        swatchBackground.setColor(Color.WHITE);
        swatchBackground.setCornerRadius(dp(activity, 7));
        swatchBackground.setStroke(dp(activity, 1), Color.rgb(180, 181, 195));
        swatch.setBackground(swatchBackground);
        sampleRow.addView(swatch, new LinearLayout.LayoutParams(dp(activity, 42), dp(activity, 42)));

        TextView hex = new TextView(activity);
        hex.setText("No color selected");
        hex.setTextColor(Color.rgb(35, 36, 54));
        hex.setTextSize(15);
        hex.setTypeface(android.graphics.Typeface.DEFAULT, android.graphics.Typeface.BOLD);
        hex.setPadding(dp(activity, 12), 0, 0, 0);
        sampleRow.addView(hex, new LinearLayout.LayoutParams(0, -2, 1f));
        content.addView(sampleRow, new LinearLayout.LayoutParams(-1, -2));

        final String[] selected = {null};
        AlertDialog dialog = new AlertDialog.Builder(activity)
                .setTitle("Pick a screen color")
                .setView(content)
                .setNegativeButton("Cancel", (d, which) -> { })
                .setPositiveButton("Use color", (d, which) -> {
                    if (selected[0] != null && listener != null) listener.selected(selected[0]);
                })
                .create();

        dialog.setOnShowListener(d -> dialog.getButton(AlertDialog.BUTTON_POSITIVE).setEnabled(false));
        preview.setOnTouchListener((view, event) -> {
            if (event.getActionMasked() != MotionEvent.ACTION_UP) return true;
            int[] point = ScreenColorSampler.mapFitCenterPoint(event.getX(), event.getY(),
                    preview.getWidth(), preview.getHeight(), frame.getWidth(), frame.getHeight());
            if (point == null) {
                selected[0] = null;
                hex.setText("Tap inside the captured image");
                swatchBackground.setColor(Color.WHITE);
                if (dialog.isShowing()) dialog.getButton(AlertDialog.BUTTON_POSITIVE).setEnabled(false);
                return true;
            }
            int sampled = frame.getPixel(point[0], point[1]);
            selected[0] = ScreenColorSampler.toHex(sampled);
            hex.setText(selected[0] + "  ·  " + point[0] + ", " + point[1]);
            swatchBackground.setColor(sampled);
            if (dialog.isShowing()) dialog.getButton(AlertDialog.BUTTON_POSITIVE).setEnabled(true);
            return true;
        });
        dialog.setOnDismissListener(d -> {
            preview.setImageDrawable(null);
            if (!frame.isRecycled()) frame.recycle();
        });
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setEnabled(false);
        if (dialog.getWindow() != null) {
            int width = Math.min(activity.getResources().getDisplayMetrics().widthPixels - dp(activity, 24), dp(activity, 520));
            dialog.getWindow().setLayout(Math.max(dp(activity, 260), width), -2);
        }
    }

    private static int dp(Activity activity, float value) {
        return Math.max(1, Math.round(value * activity.getResources().getDisplayMetrics().density));
    }
}
