package com.mila.agent;

import android.service.wallpaper.WallpaperService;
import android.view.SurfaceHolder;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.RectF;

import java.io.File;

/**
 * Optional static-image live wallpaper. Android owns its lifecycle while selected;
 * the user must explicitly confirm it in the system wallpaper preview.
 */
public final class MilaKeepAliveWallpaperService extends WallpaperService {
    static final String PREFS = "mila_keepalive_wallpaper";
    static final String IMAGE_PATH = "image_path";

    static File imageFile(android.content.Context context) {
        String path = context.getSharedPreferences(PREFS, MODE_PRIVATE).getString(IMAGE_PATH, "");
        return path.isEmpty() ? null : new File(path);
    }

    @Override public Engine onCreateEngine() { return new ImageEngine(); }

    private final class ImageEngine extends Engine {
        private Bitmap bitmap;
        private long loadedModified = -1L;
        private boolean visible;
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG | Paint.DITHER_FLAG);

        @Override public void onSurfaceChanged(SurfaceHolder holder, int format, int width, int height) {
            super.onSurfaceChanged(holder, format, width, height);
            drawFrame();
        }

        @Override public void onVisibilityChanged(boolean isVisible) {
            visible = isVisible;
            if (visible) drawFrame();
        }

        @Override public void onSurfaceDestroyed(SurfaceHolder holder) {
            visible = false;
            super.onSurfaceDestroyed(holder);
        }

        @Override public void onDestroy() {
            visible = false;
            releaseBitmap();
            super.onDestroy();
        }

        private void drawFrame() {
            if (!visible) return;
            SurfaceHolder holder = getSurfaceHolder();
            Canvas canvas = null;
            try {
                canvas = holder.lockCanvas();
                if (canvas == null) return;
                canvas.drawColor(Color.rgb(18, 20, 30));
                File file = imageFile(MilaKeepAliveWallpaperService.this);
                if (file != null && file.isFile() && file.length() > 0) {
                    if (bitmap == null || loadedModified != file.lastModified()) loadBitmap(file, canvas.getWidth(), canvas.getHeight());
                    if (bitmap != null && !bitmap.isRecycled()) drawCover(canvas, bitmap);
                }
            } catch (Exception ignored) {
            } finally {
                if (canvas != null) try { holder.unlockCanvasAndPost(canvas); } catch (Exception ignored) { }
            }
        }

        private void loadBitmap(File file, int targetWidth, int targetHeight) {
            releaseBitmap();
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            BitmapFactory.decodeFile(file.getAbsolutePath(), bounds);
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return;
            int sample = 1;
            int safeWidth = Math.max(1, targetWidth * 2);
            int safeHeight = Math.max(1, targetHeight * 2);
            while ((bounds.outWidth / sample > safeWidth || bounds.outHeight / sample > safeHeight) && sample < 64) sample *= 2;
            BitmapFactory.Options options = new BitmapFactory.Options();
            options.inSampleSize = sample;
            options.inPreferredConfig = Bitmap.Config.RGB_565;
            try { bitmap = BitmapFactory.decodeFile(file.getAbsolutePath(), options); }
            catch (OutOfMemoryError ignored) { bitmap = null; }
            loadedModified = file.lastModified();
        }

        private void drawCover(Canvas canvas, Bitmap source) {
            float width = canvas.getWidth();
            float height = canvas.getHeight();
            float scale = Math.max(width / source.getWidth(), height / source.getHeight());
            float drawnWidth = source.getWidth() * scale;
            float drawnHeight = source.getHeight() * scale;
            float left = (width - drawnWidth) / 2f;
            float top = (height - drawnHeight) / 2f;
            canvas.drawBitmap(source, null, new RectF(left, top, left + drawnWidth, top + drawnHeight), paint);
        }

        private void releaseBitmap() {
            if (bitmap != null && !bitmap.isRecycled()) bitmap.recycle();
            bitmap = null;
            loadedModified = -1L;
        }
    }
}
