package com.surajairi.alert_me_simple.alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Receives the "Acknowledge" action from the persistent notification.
 * Simply stops the [AlarmForegroundService] — no network call needed at this layer.
 * Backend acknowledgement (if required) should be handled by the Flutter layer
 * once the app returns to the foreground.
 */
class AlarmActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == "ACTION_ACKNOWLEDGE") {
            android.util.Log.d("AlarmReceiver", "Acknowledged — stopping alarm service")
            context.startService(
                Intent(context, AlarmForegroundService::class.java).apply {
                    action = AlarmForegroundService.ACTION_STOP
                }
            )
        }
    }
}