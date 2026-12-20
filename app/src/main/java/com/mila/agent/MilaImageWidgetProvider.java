package com.mila.agent;

import android.appwidget.AppWidgetManager;
import android.appwidget.AppWidgetProvider;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.widget.RemoteViews;
import java.io.File;

/** User-selected, locally stored image widget. It does not read contacts or upload images. */
public final class MilaImageWidgetProvider extends AppWidgetProvider {
    static final String PREFS = "mila_image_widget";
    static final String KEY_PREFIX = "image_";

    @Override public void onUpdate(Context context, AppWidgetManager manager, int[] ids) {
        for (int id : ids) updateOne(context, manager, id);
    }

    @Override public void onDeleted(Context context, int[] ids) {
        android.content.SharedPreferences prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        android.content.SharedPreferences.Editor edit = prefs.edit();
        for (int id : ids) {
            edit.remove(KEY_PREFIX + id);
            File image = imageFile(context, id);
            if (image.exists()) image.delete();
        }
        edit.apply();
    }

    static File imageFile(Context context, int id) {
        return new File(new File(context.getFilesDir(), "image-widgets"), "widget-" + id + ".jpg");
    }

    static void updateOne(Context context, AppWidgetManager manager, int id) {
        RemoteViews views = new RemoteViews(context.getPackageName(), R.layout.mila_image_widget);
        File image = imageFile(context, id);
        Bitmap bitmap = image.isFile() ? BitmapFactory.decodeFile(image.getAbsolutePath()) : null;
        if (bitmap != null) {
            views.setImageViewBitmap(R.id.mila_widget_image, bitmap);
            views.setViewVisibility(R.id.mila_widget_empty, android.view.View.GONE);
        } else {
            views.setImageViewResource(R.id.mila_widget_image, android.R.color.transparent);
            views.setViewVisibility(R.id.mila_widget_empty, android.view.View.VISIBLE);
        }
        android.content.Intent open = new android.content.Intent(context, MilaImageWidgetConfigActivity.class)
                .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK);
        android.app.PendingIntent pending = android.app.PendingIntent.getActivity(context, id, open,
                android.app.PendingIntent.FLAG_UPDATE_CURRENT | android.app.PendingIntent.FLAG_IMMUTABLE);
        views.setOnClickPendingIntent(R.id.mila_widget_root, pending);
        manager.updateAppWidget(id, views);
        if (bitmap != null) bitmap.recycle();
    }
}
