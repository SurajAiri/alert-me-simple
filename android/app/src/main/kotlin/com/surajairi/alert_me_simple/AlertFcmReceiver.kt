package com.surajairi.alert_me_simple

import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.RemoteMessage
import com.surajairi.alert_me_simple.alarm.AlarmForegroundService
import io.flutter.plugins.firebase.messaging.FlutterFirebaseMessagingReceiver

/**
 * Overrides the firebase_messaging plugin's BroadcastReceiver.
 *
 * The REAL FCM message delivery path (for all app states) is:
 *   FCM push
 *     → FlutterFirebaseMessagingReceiver.onReceive()  ← we override THIS
 *     → [if background/killed] FlutterFirebaseMessagingBackgroundService
 *     → Dart onBackgroundMessage handler
 *
 * The FlutterFirebaseMessagingService (registered for MESSAGING_EVENT) only
 * handles token refresh — NOT message delivery. That's why our old
 * MyFirebaseMessagingService extending FirebaseMessagingService never fired.
 *
 * By subclassing FlutterFirebaseMessagingReceiver we:
 *  1. Start AlarmForegroundService BEFORE calling super (so alarm fires even if
 *     the Dart isolate takes time to spin up).
 *  2. Still call super.onReceive() so the Flutter plugin's background handler
 *     runs normally for non-alarm messages.
 *
 * ──────────────────────────────────────────────────────────────────────────────
 * FCM Message format your backend MUST send for this to work:
 * {
 *   "to": "<device_token>",
 *   "android": { "priority": "high" },        ← REQUIRED: wakes device
 *   "data": {
 *     "action":      "RING | FORCE_RING_START | FORCE_RING_END | NONE",
 *     "message":     "Credit threshold exceeded",
 *     "incident_id": "inc-001"
 *   }
 *   // NO "notification" field – pure data message so onReceive is always called
 * }
 * ──────────────────────────────────────────────────────────────────────────────
 */
class AlertFcmReceiver : FlutterFirebaseMessagingReceiver() {

    companion object {
        private const val TAG = "AlertFcmReceiver"
    }

    override fun onReceive(context: Context, intent: Intent) {
        Log.d(TAG, "FCM broadcast received")

        // ─── RELAY WAKE LOCK ──────────────────────────────────────────────────────
        // FCM uses a high-priority message to wake the device from Doze, but the
        // CPU wakefulness window is very short — just long enough for the system to
        // dispatch this BroadcastReceiver.  Without holding a wake lock HERE, the CPU
        // can go back to sleep before startForegroundService() dispatches the intent
        // to AlarmForegroundService, silently dropping the service start.
        //
        // Pattern: receiver acquires a short-lived "relay" lock → passes control to
        // the service → service acquires its own long-lived lock → relay lock released.
        //
        // 30 seconds is deliberately generous: if the service hasn't started within
        // 30 s something is seriously wrong and we should not drain the battery.
        // ─────────────────────────────────────────────────────────────────────────
        val pm = context.getSystemService(Context.POWER_SERVICE) as PowerManager
        val relayWakeLock = pm.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "AlertMe::ReceiverRelayWakeLock"
        ).apply { acquire(30_000L) }  // 30-second relay cap

        // goAsync() extends the BroadcastReceiver execution window beyond the default
        // 10-second ANR threshold.  The PendingResult MUST be finished before returning
        // from the thread that called goAsync().  We finish it synchronously after our
        // work is done because all operations here are non-blocking Intent dispatches.
        val pendingResult = goAsync()

        try {
            // Decode the RemoteMessage from the intent extras the same way the plugin does
            val extras = intent.extras
            if (extras != null) {
                try {
                    val remoteMessage = RemoteMessage(extras)
                    val data   = remoteMessage.data
                    val action = data["action"]

                    Log.d(TAG, "action=$action priority=${remoteMessage.originalPriority} data=$data")

                    when (action) {
                        "RING", "FORCE_RING_START" -> {
                            val mode = if (action == "RING")
                                AlarmForegroundService.MODE_RING
                            else
                                AlarmForegroundService.MODE_FORCE_RING

                            val message  = data["message"]
                                ?: remoteMessage.notification?.body
                                ?: "Critical Alert"
                            val incident = data["incident_id"] ?: ""

                            Log.d(TAG, "Starting AlarmForegroundService: mode=$mode")
                            startAlarmService(context, mode, message, incident)
                        }

                        "FORCE_RING_END", "STOP_ALARM" -> {
                            Log.d(TAG, "Stopping AlarmForegroundService")
                            stopAlarmService(context)
                        }

                        else -> Log.d(TAG, "No alarm action for: $action")
                    }
                } catch (e: Exception) {
                    Log.e(TAG, "Error parsing RemoteMessage: ${e.message}", e)
                }
            }

            // Always call super so Flutter plugin still handles the Dart background handler
            // (onBackgroundMessage in Dart) for non-alarm messages and token refresh
            super.onReceive(context, intent)
        } finally {
            // Signal the BroadcastReceiver that async work is done.
            pendingResult.finish()
            // Release the relay wake lock — AlarmForegroundService.acquireWakeLock()
            // was called before startForeground(), so the CPU will remain awake.
            if (relayWakeLock.isHeld) relayWakeLock.release()
            Log.d(TAG, "Relay wake lock released")
        }
    }

    private fun startAlarmService(
        context: Context,
        mode: String,
        message: String,
        incident: String,
    ) {
        try {
            val intent = Intent(context, AlarmForegroundService::class.java).apply {
                action = AlarmForegroundService.ACTION_PLAY
                putExtra(AlarmForegroundService.EXTRA_MODE, mode)
                putExtra(AlarmForegroundService.EXTRA_MESSAGE, message)
                putExtra(AlarmForegroundService.EXTRA_INCIDENT, incident)
                putExtra(AlarmForegroundService.EXTRA_VOLUME, 1.0f)
            }
            ContextCompat.startForegroundService(context, intent)
            Log.d(TAG, "AlarmForegroundService started successfully")
        } catch (e: Exception) {
            Log.e(TAG, "Failed to start AlarmForegroundService: ${e.message}", e)
        }
    }

    private fun stopAlarmService(context: Context) {
        try {
            context.startService(
                Intent(context, AlarmForegroundService::class.java).apply {
                    action = AlarmForegroundService.ACTION_STOP
                }
            )
        } catch (e: Exception) {
            Log.e(TAG, "Failed to stop AlarmForegroundService: ${e.message}", e)
        }
    }
}
