package com.mila.agent;

import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;
import android.os.Bundle;
import android.text.TextUtils;
import android.content.Intent;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.Locale;

/** Optional notification trigger. Android requires the user to enable this listener manually. */
public class NotificationTriggerService extends NotificationListenerService {
    @Override public void onNotificationPosted(StatusBarNotification sbn) {
        if (sbn == null || sbn.getPackageName() == null || sbn.getPackageName().equals(getPackageName())) return;
        Bundle extras = sbn.getNotification() == null ? null : sbn.getNotification().extras;
        if (extras == null) return;
        String title = String.valueOf(extras.getCharSequence("android.title", ""));
        CharSequence textCs = extras.getCharSequence("android.text");
        String body = textCs == null ? "" : textCs.toString();
        Intent event = new Intent(AutomationAccessibilityService.ACTION_NOTIFICATION_EVENT).setPackage(getPackageName())
                .putExtra(AutomationAccessibilityService.EXTRA_NOTIFICATION_PACKAGE, sbn.getPackageName())
                .putExtra(AutomationAccessibilityService.EXTRA_NOTIFICATION_TITLE, title)
                .putExtra(AutomationAccessibilityService.EXTRA_NOTIFICATION_BODY, body);
        sendBroadcast(event);
        JSONArray tasks = TaskStore.tasks(this);
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.optJSONObject(i);
            if (task == null || !task.optBoolean("enabled", true)) continue;
            JSONArray triggers = task.optJSONArray("triggers");
            if (triggers == null) continue;
            for (int j = 0; j < triggers.length(); j++) {
                JSONObject trigger = triggers.optJSONObject(j);
                if (trigger == null || !"notification".equals(trigger.optString("mode"))) continue;
                String wantedTitle = trigger.optString("title_contains", "").trim();
                String wantedBody = trigger.optString("body_contains", "").trim();
                String wantedPackage = trigger.optString("package", "").trim();
                boolean packageMatch = wantedPackage.isEmpty() || wantedPackage.equals(sbn.getPackageName());
                boolean titleMatch = wantedTitle.isEmpty() || title.toLowerCase(Locale.ROOT).contains(wantedTitle.toLowerCase(Locale.ROOT));
                boolean bodyMatch = wantedBody.isEmpty() || body.toLowerCase(Locale.ROOT).contains(wantedBody.toLowerCase(Locale.ROOT));
                if (packageMatch && titleMatch && bodyMatch && (!TextUtils.isEmpty(wantedTitle) || !TextUtils.isEmpty(wantedBody) || !TextUtils.isEmpty(wantedPackage))) {
                    String key = "notify_" + task.optString("id") + "_" + j;
                    long last = getSharedPreferences("mila_trigger_throttle", MODE_PRIVATE).getLong(key, 0L);
                    long now = System.currentTimeMillis();
                    if (now - last > 5000L) {
                        getSharedPreferences("mila_trigger_throttle", MODE_PRIVATE).edit().putLong(key, now).apply();
                        TaskScheduler.runOrQueue(this, task, true);
                    }
                }
            }
        }
    }
}
