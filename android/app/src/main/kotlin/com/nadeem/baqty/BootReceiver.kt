package com.nadeem.baqty

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        try {
            if (QuotaCore.prefs(context).getBoolean(QuotaCore.KEY_COUNTING, true)) {
                QuotaCore.startService(context)
            }
        } catch (e: Exception) {
        }
    }
}
