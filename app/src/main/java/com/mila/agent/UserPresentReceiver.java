package com.mila.agent;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;

/** Runs scheduled automations queued while the device was locked, after the owner unlocks it. */
public class UserPresentReceiver extends BroadcastReceiver {
    @Override public void onReceive(Context context, Intent intent) {
        if (intent != null && Intent.ACTION_USER_PRESENT.equals(intent.getAction())) {
            new android.os.Handler(android.os.Looper.getMainLooper()).postDelayed(() -> TaskScheduler.runPendingAfterUnlock(context), 700L);
        }
    }
}
