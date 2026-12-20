package com.mila.agent;

import android.app.Activity;
import android.appwidget.AppWidgetManager;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.net.Uri;
import android.os.Bundle;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;

/** One-time widget setup. The chosen image is copied into Mila's private files directory. */
public final class MilaImageWidgetConfigActivity extends Activity {
    private static final int REQUEST_IMAGE = 7401;
    private int widgetId = AppWidgetManager.INVALID_APPWIDGET_ID;

    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        setResult(RESULT_CANCELED);
        widgetId = getIntent().getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID);
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) { finish(); return; }
        Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT).setType("image/*")
                .addCategory(Intent.CATEGORY_OPENABLE).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        startActivityForResult(pick, REQUEST_IMAGE);
    }

    @Override protected void onActivityResult(int request, int result, Intent data) {
        super.onActivityResult(request, result, data);
        if (request != REQUEST_IMAGE) return;
        if (result != RESULT_OK || data == null || data.getData() == null) { finish(); return; }
        Uri uri = data.getData();
        Bitmap bitmap = null;
        try (InputStream in = getContentResolver().openInputStream(uri)) {
            if (in == null) throw new java.io.IOException("Image could not be opened");
            BitmapFactory.Options bounds = new BitmapFactory.Options(); bounds.inJustDecodeBounds = true;
            byte[] bytes = readBounded(in, 20 * 1024 * 1024);
            BitmapFactory.decodeByteArray(bytes, 0, bytes.length, bounds);
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0 || (long) bounds.outWidth * bounds.outHeight > 80_000_000L)
                throw new java.io.IOException("Image dimensions are not supported");
            BitmapFactory.Options options = new BitmapFactory.Options();
            int largest = Math.max(bounds.outWidth, bounds.outHeight);
            int sample = 1;
            while (largest / sample > 768 && sample <= (1 << 20)) sample *= 2;
            options.inSampleSize = sample;
            bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.length, options);
            if (bitmap == null) throw new java.io.IOException("Image format is not supported");
            int edge = Math.max(bitmap.getWidth(), bitmap.getHeight());
            if (edge > 512) {
                float scale = 512f / edge;
                Bitmap scaled = Bitmap.createScaledBitmap(bitmap,
                        Math.max(1, Math.round(bitmap.getWidth() * scale)),
                        Math.max(1, Math.round(bitmap.getHeight() * scale)), true);
                if (scaled != bitmap) { bitmap.recycle(); bitmap = scaled; }
            }
            File directory = new File(getFilesDir(), "image-widgets");
            if (!directory.exists() && !directory.mkdirs()) throw new java.io.IOException("Could not create widget storage");
            File destination = MilaImageWidgetProvider.imageFile(this, widgetId);
            try (FileOutputStream out = new FileOutputStream(destination)) {
                if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 88, out)) throw new java.io.IOException("Could not save image");
                out.flush();
            }
            AppWidgetManager manager = AppWidgetManager.getInstance(this);
            MilaImageWidgetProvider.updateOne(this, manager, widgetId);
            Intent resultIntent = new Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId);
            setResult(RESULT_OK, resultIntent);
        } catch (Exception error) {
            android.widget.Toast.makeText(this, "Could not set widget image: " + error.getMessage(), android.widget.Toast.LENGTH_LONG).show();
            File partial = MilaImageWidgetProvider.imageFile(this, widgetId);
            if (partial.exists()) partial.delete();
        } finally {
            if (bitmap != null) bitmap.recycle();
            finish();
        }
    }

    private static byte[] readBounded(InputStream input, int maximum) throws java.io.IOException {
        java.io.ByteArrayOutputStream output = new java.io.ByteArrayOutputStream();
        byte[] buffer = new byte[8192]; int count;
        while ((count = input.read(buffer)) != -1) {
            if (output.size() + count > maximum) throw new java.io.IOException("Image file is larger than 20 MB");
            output.write(buffer, 0, count);
        }
        return output.toByteArray();
    }
}
