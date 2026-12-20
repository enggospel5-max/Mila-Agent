package com.mila.agent;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

public class ScheduleReceiver extends BroadcastReceiver {
    static final String ACTION_FIRE = "com.mila.agent.SCHEDULE_FIRE";
    static final String EXTRA_TASK_ID = "task_id";
    static final String EXTRA_TRIGGER_INDEX = "trigger_index";
    @Override public void onReceive(Context context, Intent intent) {
        if (intent == null || !ACTION_FIRE.equals(intent.getAction())) return;
        TaskScheduler.fired(context, intent.getStringExtra(EXTRA_TASK_ID), intent.getIntExtra(EXTRA_TRIGGER_INDEX, -1));
    }
}
