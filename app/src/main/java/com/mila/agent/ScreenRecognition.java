package com.mila.agent;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.Rect;
import android.net.Uri;
import android.text.TextUtils;

import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.Text;
import com.google.mlkit.vision.text.TextRecognition;
import com.google.mlkit.vision.text.TextRecognizer;
import com.google.mlkit.vision.text.latin.TextRecognizerOptions;
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions;
import com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions;
import com.google.mlkit.vision.text.japanese.JapaneseTextRecognizerOptions;
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions;

import java.util.concurrent.ConcurrentHashMap;
import java.util.Map;

import java.io.InputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.util.Locale;

/** On-device screenshot recognition. No screenshot is uploaded or sent over the network. */
final class ScreenRecognition {
    interface TextCallback { void done(boolean matched, String fullText, Rect bounds, String error); }
    private static volatile Bitmap latestFrame;
    private static final Map<String, TextRecognizer> recognizers = new ConcurrentHashMap<>();
    private ScreenRecognition() {}

    static void setLatestFrame(Bitmap bitmap) {
        if (bitmap == null) return;
        Bitmap previous = latestFrame; latestFrame = bitmap;
        if (previous != null && previous != bitmap && !previous.isRecycled()) previous.recycle();
    }
    static Bitmap frameCopy() {
        Bitmap b = latestFrame; if (b == null || b.isRecycled()) return null;
        try { return b.copy(Bitmap.Config.ARGB_8888, false); } catch (Exception ignored) { return null; }
    }
    static boolean hasFrame() { Bitmap b = latestFrame; return b != null && !b.isRecycled(); }
    static void clearFrame() {
        Bitmap previous = latestFrame; latestFrame = null;
        if (previous != null && !previous.isRecycled()) previous.recycle();
    }


    /** Save only the user-selected image sample. The full screen frame is never persisted. */
    static String saveImageTemplate(Context context, Bitmap frame, int left, int top,
                                    int right, int bottom, int displayWidth, int displayHeight) {
        if (frame == null || frame.isRecycled() || displayWidth <= 0 || displayHeight <= 0) return "";
        Bitmap selected = null;
        try {
            double sx = frame.getWidth() / (double) displayWidth;
            double sy = frame.getHeight() / (double) displayHeight;
            int l = Math.max(0, Math.min(frame.getWidth() - 1, (int) Math.floor(left * sx)));
            int t = Math.max(0, Math.min(frame.getHeight() - 1, (int) Math.floor(top * sy)));
            int r = Math.max(l + 1, Math.min(frame.getWidth(), (int) Math.ceil(right * sx)));
            int b = Math.max(t + 1, Math.min(frame.getHeight(), (int) Math.ceil(bottom * sy)));
            if (r - l < 6 || b - t < 6) return "";
            selected = Bitmap.createBitmap(frame, l, t, r - l, b - t);
            File directory = new File(context.getFilesDir(), "image_templates");
            if (!directory.isDirectory() && !directory.mkdirs()) return "";
            File output = new File(directory, "template_" + System.currentTimeMillis() + ".png");
            try (FileOutputStream stream = new FileOutputStream(output)) {
                if (!selected.compress(Bitmap.CompressFormat.PNG, 100, stream)) {
                    output.delete();
                    return "";
                }
                stream.flush();
            }
            return Uri.fromFile(output).toString();
        } catch (Exception ignored) {
            return "";
        } finally {
            if (selected != null && !selected.isRecycled()) selected.recycle();
        }
    }

    /** Sample a physical display pixel from an in-memory accessibility screenshot. */
    static String sampleColor(Bitmap frame, int screenX, int screenY,
                              int displayWidth, int displayHeight) {
        if (frame == null || frame.isRecycled() || displayWidth <= 0 || displayHeight <= 0) return "";
        int x = Math.max(0, Math.min(frame.getWidth() - 1,
                (int) Math.round(screenX * frame.getWidth() / (double) displayWidth)));
        int y = Math.max(0, Math.min(frame.getHeight() - 1,
                (int) Math.round(screenY * frame.getHeight() / (double) displayHeight)));
        int color = frame.getPixel(x, y);
        return String.format(Locale.ROOT, "#%02X%02X%02X",
                Color.red(color), Color.green(color), Color.blue(color));
    }

    static void containsText(Bitmap bitmap, String target, TextCallback callback) { containsText(bitmap, target, "latin", callback); }

    static void containsText(Bitmap bitmap, String target, String script, TextCallback callback) {
        containsText(bitmap, target, script, 0, 0,
                bitmap == null ? 0 : bitmap.getWidth(), bitmap == null ? 0 : bitmap.getHeight(), callback);
    }

    /** OCR a selected rectangle while returning match bounds in full-screen frame coordinates. */
    static void containsText(Bitmap bitmap, String target, String script, int x, int y,
                             int width, int height, TextCallback callback) {
        if (bitmap == null || bitmap.isRecycled()) { callback.done(false, "", null, "No screenshot available"); return; }
        Bitmap ownedInput = null;
        try {
            Rect scan = region(bitmap, x, y, width, height);
            Bitmap inputBitmap = bitmap;
            if (scan.left != 0 || scan.top != 0 || scan.right != bitmap.getWidth() || scan.bottom != bitmap.getHeight()) {
                ownedInput = Bitmap.createBitmap(bitmap, scan.left, scan.top, scan.width(), scan.height());
                inputBitmap = ownedInput;
            }
            String mode = script == null ? "latin" : script.toLowerCase(Locale.ROOT);
            TextRecognizer r = recognizers.get(mode);
            if (r == null) synchronized (ScreenRecognition.class) {
                r = recognizers.get(mode);
                if (r == null) {
                    switch (mode) {
                        case "chinese": r = TextRecognition.getClient(new ChineseTextRecognizerOptions.Builder().build()); break;
                        case "devanagari": r = TextRecognition.getClient(new DevanagariTextRecognizerOptions.Builder().build()); break;
                        case "japanese": r = TextRecognition.getClient(new JapaneseTextRecognizerOptions.Builder().build()); break;
                        case "korean": r = TextRecognition.getClient(new KoreanTextRecognizerOptions.Builder().build()); break;
                        default: r = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS); mode = "latin"; break;
                    }
                    recognizers.put(mode, r);
                }
            }
            final String wanted = target == null ? "" : target.toLowerCase(Locale.ROOT);
            final Bitmap cropToRecycle = ownedInput;
            final int offsetX = scan.left, offsetY = scan.top;
            r.process(InputImage.fromBitmap(inputBitmap, 0)).addOnSuccessListener(result -> {
                String full = result.getText() == null ? "" : result.getText();
                Rect found = null;
                for (Text.TextBlock block : result.getTextBlocks()) {
                    if (!wanted.isEmpty() && block.getText() != null && block.getText().toLowerCase(Locale.ROOT).contains(wanted)) {
                        if (block.getBoundingBox() != null) { found = new Rect(block.getBoundingBox()); found.offset(offsetX, offsetY); break; }
                    }
                }
                if (cropToRecycle != null && !cropToRecycle.isRecycled()) cropToRecycle.recycle();
                callback.done(wanted.isEmpty() || full.toLowerCase(Locale.ROOT).contains(wanted), full, found, null);
            }).addOnFailureListener(e -> {
                if (cropToRecycle != null && !cropToRecycle.isRecycled()) cropToRecycle.recycle();
                callback.done(false, "", null, e.getMessage());
            });
        } catch (Exception e) {
            if (ownedInput != null && !ownedInput.isRecycled()) ownedInput.recycle();
            callback.done(false, "", null, e.getMessage());
        }
    }

    static boolean containsColor(Bitmap bitmap, String hex, int x, int y, int width, int height, int tolerance) {
        return findColorPoint(bitmap, hex, x, y, width, height, tolerance) != null;
    }

    static int[] findColorPoint(Bitmap bitmap, String hex, int x, int y, int width, int height, int tolerance) {
        if (bitmap == null || bitmap.isRecycled()) return null;
        final int expected;
        try { expected = Color.parseColor(hex.startsWith("#") ? hex : "#" + hex); } catch (Exception e) { return null; }
        Rect r = region(bitmap, x, y, width, height);
        int limit = Math.max(0, tolerance) * 3;
        int stepX = width <= 0 ? 1 : Math.max(1, r.width() / 120);
        int stepY = height <= 0 ? 1 : Math.max(1, r.height() / 120);
        int best = Integer.MAX_VALUE, bestX = -1, bestY = -1;
        for (int py = r.top; py < r.bottom; py += stepY) {
            for (int px = r.left; px < r.right; px += stepX) {
                int actual = bitmap.getPixel(px, py);
                int diff = Math.abs(Color.red(actual) - Color.red(expected))
                        + Math.abs(Color.green(actual) - Color.green(expected))
                        + Math.abs(Color.blue(actual) - Color.blue(expected));
                if (diff < best) { best = diff; bestX = px; bestY = py; }
                if (diff <= limit) return new int[]{px, py};
            }
        }
        return bestX >= 0 && best <= limit ? new int[]{bestX, bestY} : null;
    }

    static int[] findImageCenter(Context context, Bitmap screen, String uriText, int x, int y,
                                 int width, int height, double threshold, String precision) {
        if (screen == null || screen.isRecycled() || TextUtils.isEmpty(uriText)) return null;
        Bitmap template = null;
        try (InputStream in = context.getContentResolver().openInputStream(Uri.parse(uriText))) {
            if (in == null) return null;
            template = BitmapFactory.decodeStream(in);
            if (template == null) return null;
            Rect area = region(screen, x, y, width, height);
            int tw = template.getWidth(), th = template.getHeight();
            if (tw < 6 || th < 6 || tw > area.width() || th > area.height()) return null;
            String mode = precision == null ? "balanced" : precision;
            int divisor = "fast".equals(mode) ? 12 : ("accurate".equals(mode) ? 40 : 22);
            int sx = Math.max(1, tw / divisor), sy = Math.max(1, th / divisor);
            int sampleCount = ((tw + sx - 1) / sx) * ((th + sy - 1) / sy);
            int[] sample = new int[sampleCount]; int n = 0;
            for (int ty = 0; ty < th; ty += sy) for (int tx = 0; tx < tw; tx += sx) sample[n++] = template.getPixel(tx, ty);
            int positionStep = "fast".equals(mode) ? Math.max(12, Math.min(22, Math.min(tw, th) / 3))
                    : ("accurate".equals(mode) ? Math.max(2, Math.min(5, Math.min(tw, th) / 12))
                    : Math.max(4, Math.min(12, Math.min(tw, th) / 5)));
            double best = -1.0; int bestX = -1, bestY = -1;
            for (int py = area.top; py <= area.bottom - th; py += positionStep) {
                for (int px = area.left; px <= area.right - tw; px += positionStep) {
                    long error = 0; int k = 0;
                    for (int ty = 0; ty < th; ty += sy) for (int tx = 0; tx < tw; tx += sx) {
                        int a = sample[k++], b = screen.getPixel(px + tx, py + ty);
                        error += Math.abs(Color.red(a) - Color.red(b)) + Math.abs(Color.green(a) - Color.green(b)) + Math.abs(Color.blue(a) - Color.blue(b));
                    }
                    double similarity = 1.0 - (error / (sampleCount * 765.0));
                    if (similarity > best) { best = similarity; bestX = px; bestY = py; }
                    if (best >= threshold) return new int[]{bestX + tw / 2, bestY + th / 2};
                }
            }
            return best >= threshold && bestX >= 0 ? new int[]{bestX + tw / 2, bestY + th / 2} : null;
        } catch (Exception ignored) { return null; }
        finally { if (template != null && !template.isRecycled()) template.recycle(); }
    }

    static String describeFrame() {
        Bitmap b = latestFrame; return b == null ? "No screenshot permission active" : b.getWidth() + " × " + b.getHeight();
    }

    private static Rect region(Bitmap b, int x, int y, int width, int height) {
        if (width <= 0 && height <= 0 && x == 0 && y == 0) return new Rect(0, 0, b.getWidth(), b.getHeight());
        int left = Math.max(0, Math.min(b.getWidth() - 1, x));
        int top = Math.max(0, Math.min(b.getHeight() - 1, y));
        int right = width <= 0 ? b.getWidth() : Math.min(b.getWidth(), left + width);
        int bottom = height <= 0 ? b.getHeight() : Math.min(b.getHeight(), top + height);
        return new Rect(left, top, Math.max(left + 1, right), Math.max(top + 1, bottom));
    }
}
