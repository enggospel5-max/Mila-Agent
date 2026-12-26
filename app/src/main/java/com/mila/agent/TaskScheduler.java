package com.mila.agent;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.os.Build;
import android.app.KeyguardManager;
import android.content.SharedPreferences;
import org.json.JSONArray;
import org.json.JSONObject;
import java.util.Calendar;

/** Schedules local task triggers without requiring an account or server. */
final class TaskScheduler {
    private TaskScheduler() {}

    static void refresh(Context context, JSONObject task) {
        if (task == null) return;
        // Cancel prior trigger indexes first so editing/removing a trigger cannot leave stale alarms.
        cancelTask(context, task.optString("id"));
        if (!task.optBoolean("enabled", true)) return;
        JSONArray triggers = task.optJSONArray("triggers");
        if (triggers == null) return;
        for (int i = 0; i < triggers.length(); i++) {
            JSONObject trigger = triggers.optJSONObject(i);
            if (trigger == null || !trigger.optBoolean("enabled", true)) continue;
            String mode = trigger.optString("mode", "manual");
            if ("once".equals(mode) || "daily".equals(mode) || "weekly".equals(mode) || "interval".equals(mode)) {
                schedule(context, task.optString("id"), i, trigger, nextTime(trigger, System.currentTimeMillis()));
            }
        }
    }

    static void refreshAll(Context context) {
        JSONArray tasks = TaskStore.tasks(context);
        for (int i = 0; i < tasks.length(); i++) {
            JSONObject task = tasks.optJSONObject(i);
            if (task != null) refresh(context, task);
        }
    }


    static void cancelTask(Context context, String taskId) {
        if (taskId == null || taskId.isEmpty()) return;
        AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarms == null) return;
        for (int i = 0; i < 100; i++) {
            int request = (taskId + ":" + i).hashCode() & 0x7fffffff;
            Intent intent = new Intent(context, ScheduleReceiver.class).setAction(ScheduleReceiver.ACTION_FIRE)
                    .putExtra(ScheduleReceiver.EXTRA_TASK_ID, taskId).putExtra(ScheduleReceiver.EXTRA_TRIGGER_INDEX, i);
            PendingIntent pi = PendingIntent.getBroadcast(context, request, intent,
                    PendingIntent.FLAG_NO_CREATE | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0));
            if (pi != null) { alarms.cancel(pi); pi.cancel(); }
        }
    }

    static void schedule(Context context, String taskId, int triggerIndex, JSONObject trigger, long atMillis) {
        if (taskId == null || taskId.isEmpty() || atMillis <= 0) return;
        int request = (taskId + ":" + triggerIndex).hashCode() & 0x7fffffff;
        Intent intent = new Intent(context, ScheduleReceiver.class)
                .setAction(ScheduleReceiver.ACTION_FIRE)
                .putExtra(ScheduleReceiver.EXTRA_TASK_ID, taskId)
                .putExtra(ScheduleReceiver.EXTRA_TRIGGER_INDEX, triggerIndex);
        PendingIntent pi = PendingIntent.getBroadcast(context, request, intent,
                PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0));
        AlarmManager alarms = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        if (alarms == null) return;
        try {
            if (Build.VERSION.SDK_INT >= 23) alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, atMillis, pi);
            else alarms.set(AlarmManager.RTC_WAKEUP, atMillis, pi);
        } catch (Exception e) { TaskStore.addHistory(context, "Could not schedule task trigger: " + e.getMessage()); }
    }

    static long nextTime(JSONObject trigger, long now) {
        String mode = trigger.optString("mode", "manual");
        if ("once".equals(mode)) {
            long at = trigger.optLong("at", 0L);
            return at > now ? at : -1L;
        }
        if ("interval".equals(mode)) {
            long interval = Math.max(60_000L, trigger.optLong("interval_ms", 3_600_000L));
            long start = trigger.optLong("start_at", now);
            if (start > now) return start;
            return start + ((now - start) / interval + 1) * interval;
        }
        Calendar c = Calendar.getInstance(); c.setTimeInMillis(now);
        c.set(Calendar.SECOND, 0); c.set(Calendar.MILLISECOND, 0);
        c.set(Calendar.HOUR_OF_DAY, Math.max(0, Math.min(23, trigger.optInt("hour", 9))));
        c.set(Calendar.MINUTE, Math.max(0, Math.min(59, trigger.optInt("minute", 0))));
        JSONArray days = trigger.optJSONArray("days");
        if ("daily".equals(mode)) {
            if (c.getTimeInMillis() <= now) c.add(Calendar.DAY_OF_YEAR, 1);
            return c.getTimeInMillis();
        }
        if ("weekly".equals(mode)) {
            for (int offset = 0; offset < 8; offset++) {
                int day = c.get(Calendar.DAY_OF_WEEK);
                if (c.getTimeInMillis() > now && isDaySelected(days, day)) return c.getTimeInMillis();
                c.add(Calendar.DAY_OF_YEAR, 1);
            }
        }
        return -1L;
    }

    private static final String PENDING_PREFS = "mila_pending_scheduled_runs";
    private static final String PENDING_KEY = "pending_task_ids";

    /** Executes now when unlocked, otherwise queues for the next manual unlock when allowed. */
    static boolean runOrQueue(Context context, JSONObject task, boolean queueWhenLocked) {
        if (task == null || !task.optBoolean("enabled", true)) return false;
        KeyguardManager keyguard = (KeyguardManager) context.getSystemService(Context.KEYGUARD_SERVICE);
        boolean locked = keyguard != null && keyguard.isKeyguardLocked();
        if (locked) {
            if (queueWhenLocked) {
                queueUntilUnlocked(context, task.optString("id", ""));
                addHistorySafe(context, "Queued until you unlock · " + task.optString("name", "Automation"), task, "queued");
            } else addHistorySafe(context, "Skipped because the device is locked · " + task.optString("name", "Automation"), task, "skipped");
            return false;
        }
        if (!isAccessibilityServiceEnabled(context)) {
            queueUntilUnlocked(context, task.optString("id", ""));
            addHistorySafe(context, "Queued until Mila's Accessibility service is enabled · " + task.optString("name", "Automation"), task, "queued");
            return false;
        }
        Intent run = new Intent(AutomationAccessibilityService.ACTION_RUN_TASK).setPackage(context.getPackageName());
        run.putExtra(AutomationAccessibilityService.EXTRA_TASK, task.toString());
        context.sendBroadcast(run);
        return true;
    }

    private static void addHistorySafe(Context context, String message, JSONObject task, String status) {
        try { TaskStore.addHistory(context, message, task.optString("id", ""), status); } catch (Exception ignored) { }
    }

    private static void queueUntilUnlocked(Context context, String taskId) {
        if (taskId == null || taskId.trim().isEmpty()) return;
        SharedPreferences prefs = context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE);
        JSONArray old;
        try { old = new JSONArray(prefs.getString(PENDING_KEY, "[]")); } catch (Exception ignored) { old = new JSONArray(); }
        JSONArray next = new JSONArray();
        long now = System.currentTimeMillis();
        boolean present = false;
        for (int i = 0; i < old.length(); i++) {
            JSONObject entry = old.optJSONObject(i); if (entry == null) continue;
            String id = entry.optString("id", "");
            long queuedAt = entry.optLong("queued_at", 0L);
            if (now - queuedAt > 24L * 60L * 60L * 1000L) continue;
            if (taskId.equals(id)) present = true;
            next.put(entry);
        }
        if (!present && next.length() < 100) {
            try { next.put(new JSONObject().put("id", taskId).put("queued_at", now)); } catch (Exception ignored) { }
        }
        prefs.edit().putString(PENDING_KEY, next.toString()).apply();
    }

    static int pendingCount(Context context) {
        try { return new JSONArray(context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE).getString(PENDING_KEY, "[]")).length(); }
        catch (Exception ignored) { return 0; }
    }

    private static boolean isAccessibilityServiceEnabled(Context context) {
        try {
            String enabled = android.provider.Settings.Secure.getString(context.getContentResolver(), android.provider.Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES);
            return enabled != null && enabled.toLowerCase(java.util.Locale.ROOT).contains(context.getPackageName().toLowerCase(java.util.Locale.ROOT));
        } catch (Exception ignored) { return false; }
    }

    static void runPendingAfterUnlock(Context context) {
        KeyguardManager keyguard = (KeyguardManager) context.getSystemService(Context.KEYGUARD_SERVICE);
        if ((keyguard != null && keyguard.isKeyguardLocked()) || !isAccessibilityServiceEnabled(context)) return;
        SharedPreferences prefs = context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE);
        JSONArray pending;
        try { pending = new JSONArray(prefs.getString(PENDING_KEY, "[]")); } catch (Exception ignored) { pending = new JSONArray(); }
        prefs.edit().remove(PENDING_KEY).apply();
        long now = System.currentTimeMillis();
        for (int i = 0; i < pending.length(); i++) {
            JSONObject entry = pending.optJSONObject(i); if (entry == null) continue;
            if (now - entry.optLong("queued_at", 0L) > 24L * 60L * 60L * 1000L) continue;
            JSONObject task = TaskStore.task(context, entry.optString("id", ""));
            if (task != null && task.optBoolean("enabled", true)) runOrQueue(context, task, false);
        }
    }

    static void fired(Context context, String taskId, int triggerIndex) {
        JSONObject task = TaskStore.task(context, taskId);
        if (task == null || !task.optBoolean("enabled", true)) return;
        JSONArray triggers = task.optJSONArray("triggers");
        JSONObject trigger = triggers == null ? null : triggers.optJSONObject(triggerIndex);
        if (trigger == null || !trigger.optBoolean("enabled", true)) return;
        runOrQueue(context, task, trigger.optBoolean("run_after_unlock", true));
        long next = nextTime(trigger, System.currentTimeMillis());
        if (next > 0) schedule(context, taskId, triggerIndex, trigger, next);
        else if ("once".equals(trigger.optString("mode"))) {
            try { trigger.put("enabled", false); task.put("triggers", triggers); TaskStore.saveTask(context, task); }
            catch (Exception ignored) { }
        }
    }

    private static boolean isDaySelected(JSONArray days, int calendarDay) {
        if (days == null || days.length() == 0) return true;
        for (int i = 0; i < days.length(); i++) if (days.optInt(i, -1) == calendarDay) return true;
        return false;
    }
}
