package com.mila.agent;

import android.appwidget.AppWidgetManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;

/** Handles explicit widget taps without granting arbitrary apps permission to start calls. */
public final class MilaImageWidgetActionReceiver extends BroadcastReceiver {
    static final String ACTION_DIAL = "com.mila.agent.widget.DIAL_SELECTED_CONTACT";

    @Override public void onReceive(Context context, Intent intent) {
        if (intent == null || !ACTION_DIAL.equals(intent.getAction())) return;
        int id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID);
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return;
        String number = context.getSharedPreferences(MilaImageWidgetProvider.PREFS, Context.MODE_PRIVATE)
                .getString(MilaImageWidgetProvider.KEY_NUMBER_PREFIX + id, "").trim();
        if (number.isEmpty()) {
            Intent configure = new Intent(context, MilaImageWidgetConfigActivity.class)
                    .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivity(configure);
            return;
        }
        try {
            Intent dial = new Intent(Intent.ACTION_DIAL, Uri.fromParts("tel", number, null))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            context.startActivity(dial);
        } catch (Exception error) {
            android.widget.Toast.makeText(context, "No phone dialer is available", android.widget.Toast.LENGTH_LONG).show();
        }
    }
}
