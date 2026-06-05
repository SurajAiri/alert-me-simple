package com.surajairi.alert_me_simple

import android.content.Intent
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.surajairi.alert_me_simple.alarm.AlarmForegroundService

/**
 * Native FCM message handler.
 *
 * This service is invoked by the Firebase SDK on the **native** side in ALL app states:
 *   - App in foreground
 *   - App in background
 *   - App completely killed (terminated)
 *
 * This makes it the most reliable place to start the alarm service, because the
 * Flutter Dart isolate may not be running when the push arrives.
 *
 * FCM data payload expected:
 * ```json
 * {
 *   "action":      "RING" | "FORCE_RING_START" | "FORCE_RING_END" | "NONE",
 *   "message":     "Credit threshold exceeded on prod",
 *   "incident_id": "inc-20240601-001"
 * }
 * ```
 */
class MyFirebaseMessagingService : FirebaseMessagingService() {

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)

        val data     = remoteMessage.data
        val action   = data["action"] ?: return   // no action field → nothing to do
        val message  = data["message"]
            ?: remoteMessage.notification?.body
            ?: "Critical Alert"
        val incident = data["incident_id"] ?: ""

        android.util.Log.d("FCMService", "Received action=$action incident=$incident")

        when (action) {
            "RING", "FORCE_RING_START" -> {
                val mode = if (action == "RING")
                    AlarmForegroundService.MODE_RING
                else
                    AlarmForegroundService.MODE_FORCE_RING

                val intent = Intent(this, AlarmForegroundService::class.java).apply {
                    this.action = AlarmForegroundService.ACTION_PLAY
                    putExtra(AlarmForegroundService.EXTRA_MODE, mode)
                    putExtra(AlarmForegroundService.EXTRA_MESSAGE, message)
                    putExtra(AlarmForegroundService.EXTRA_INCIDENT, incident)
                    putExtra(AlarmForegroundService.EXTRA_VOLUME, 1.0f)
                }
                ContextCompat.startForegroundService(this, intent)
            }

            "FORCE_RING_END", "STOP_ALARM" -> {
                startService(
                    Intent(this, AlarmForegroundService::class.java).apply {
                        this.action = AlarmForegroundService.ACTION_STOP
                    }
                )
            }

            // "NONE" → do nothing here; flutter_local_notifications will show
            // a standard notification via the Dart background handler
            else -> android.util.Log.d("FCMService", "action=$action — no alarm triggered")
        }
    }

    override fun onNewToken(token: String) {
        super.onNewToken(token)
        // Token rotation is handled by flutter's firebase_messaging package.
        // Log here for debugging; in production, send to your backend.
        android.util.Log.d("FCMService", "FCM token refreshed: $token")
    }
}
