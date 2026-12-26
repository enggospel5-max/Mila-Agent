package com.mila.agent;

import android.app.PendingIntent;
import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.view.View;
import android.widget.RemoteViews;

import java.io.File;

/** 2x2 contact widget. Contact data is supplied only through Android's system picker. */
public final class MilaImageWidgetProvider extends AppWidgetProvider {
    static final String PREFS = "mila_image_widget";
    static final String KEY_NAME_PREFIX = "name_";
    static final String KEY_NUMBER_PREFIX = "number_";
    static final String KEY_IMAGE_PREFIX = "image_";

    static File imageFile(Context context, int id) {
        return new File(new File(context.getFilesDir(), "image-widgets"), "contact-" + id + ".jpg");
    }

    @Override public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        for (int id : ids) updateOne(context, manager, id);
    }

    @Override public void onDeleted(Context context, int[] ids) {
        android.content.SharedPreferences.Editor edit = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit();
        for (int id : ids) {
            edit.remove(KEY_NAME_PREFIX + id);
            edit.remove(KEY_NUMBER_PREFIX + id);
            edit.remove(KEY_IMAGE_PREFIX + id);
            File image = imageFile(context, id);
            if (image.exists()) image.delete();
        }
        edit.apply();
    }

    static void updateAll(Context context) {
        AppWidgetManager manager = AppWidgetManager.getInstance(context);
        int[] ids = manager.getAppWidgetIds(new ComponentName(context, MilaImageWidgetProvider.class));
        for (int id : ids) updateOne(context, manager, id);
    }

    static void updateOne(Context context, AppWidgetManager manager, int id) {
        android.content.SharedPreferences prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        String name = prefs.getString(KEY_NAME_PREFIX + id, "").trim();
        String number = prefs.getString(KEY_NUMBER_PREFIX + id, "").trim();
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.mila_image_widget);

        views.setTextViewText(R.id.mila_widget_name, name.isEmpty() ? "Choose a contact" : name);
        views.setTextViewText(R.id.mila_widget_number, number.isEmpty() ? "No phone number saved" : number);
        String initials = initials(name);
        views.setTextViewText(R.id.mila_widget_initials, initials);

        File image = imageFile(context, id);
        Bitmap bitmap = image.isFile() ? decodeWidgetImage(image) : null;
        if (bitmap != null) {
            views.setImageViewBitmap(R.id.mila_widget_image, bitmap);
            views.setViewVisibility(R.id.mila_widget_initials, View.GONE);
        } else {
            views.setImageViewResource(R.id.mila_widget_image, android.R.color.transparent);
            views.setViewVisibility(R.id.mila_widget_initials, View.VISIBLE);
        }
        views.setViewVisibility(R.id.mila_widget_call_button, number.isEmpty() ? View.GONE : View.VISIBLE);
        views.setViewVisibility(R.id.mila_widget_choose_hint, name.isEmpty() ? View.VISIBLE : View.GONE);

        Intent dial = new Intent(context, MilaImageWidgetActionReceiver.class)
                .setAction(MilaImageWidgetActionReceiver.ACTION_DIAL)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id);
        PendingIntent dialPending = PendingIntent.getBroadcast(context, id * 2 + 1, dial,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        views.setOnClickPendingIntent(R.id.mila_widget_root, dialPending);
        views.setOnClickPendingIntent(R.id.mila_widget_call_button, dialPending);

        Intent configure = new Intent(context, MilaImageWidgetConfigActivity.class)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        PendingIntent configPending = PendingIntent.getActivity(context, id * 2 + 2, configure,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        views.setOnClickPendingIntent(R.id.mila_widget_configure, configPending);

        manager.updateAppWidget(id, views);
        if (bitmap != null && !bitmap.isRecycled()) bitmap.recycle();
    }

    private static Bitmap decodeWidgetImage(File file) {
        BitmapFactory.Options bounds = new BitmapFactory.Options();
        bounds.inJustDecodeBounds = true;
        BitmapFactory.decodeFile(file.getAbsolutePath(), bounds);
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null;
        BitmapFactory.Options options = new BitmapFactory.Options();
        int largest = Math.max(bounds.outWidth, bounds.outHeight);
        while (largest / options.inSampleSize > 256 && options.inSampleSize < 128) options.inSampleSize *= 2;
        return BitmapFactory.decodeFile(file.getAbsolutePath(), options);
    }

    private static String initials(String name) {
        if (name == null || name.trim().isEmpty()) return "＋";
        String[] words = name.trim().split("\\s+");
        if (words.length == 1) return words[0].substring(0, 1).toUpperCase(java.util.Locale.ROOT);
        return (words[0].substring(0, 1) + words[words.length - 1].substring(0, 1)).toUpperCase(java.util.Locale.ROOT);
    }
}
