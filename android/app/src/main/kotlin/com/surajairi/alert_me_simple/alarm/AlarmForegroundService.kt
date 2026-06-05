package com.surajairi.alert_me_simple.alarm

import android.app.*
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import com.surajairi.alert_me_simple.MainActivity
import com.surajairi.alert_me_simple.R

class AlarmForegroundService : Service() {

    companion object {
        const val CHANNEL_ID    = "critical_alerts"
        const val NOTIF_ID      = 1001

        // Intent actions (sent from MethodChannel or FirebaseMessagingService)
        const val ACTION_PLAY   = "ACTION_PLAY"
        const val ACTION_STOP   = "ACTION_STOP"
        const val ACTION_VOLUME = "ACTION_VOLUME"

        // Extras
        const val EXTRA_SOUND    = "sound_name"
        const val EXTRA_VOLUME   = "volume"
        const val EXTRA_MESSAGE  = "message"
        const val EXTRA_INCIDENT = "incident_id"
        /**
         * Alert mode:
         *   RING        → play system alarm 3× then auto-stop (vibrate + ring)
         *   FORCE_RING  → loop alarm until developer taps Acknowledge
         */
        const val EXTRA_MODE     = "mode"

        const val MODE_RING       = "RING"
        const val MODE_FORCE_RING = "FORCE_RING"

        private const val RING_TOTAL_PLAYS = 3
        private const val WAKE_LOCK_TAG    = "AlertMe::AlarmWakeLock"
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null

    // Tracks how many times the one-shot alarm has completed for RING mode
    private var ringPlaysCompleted = 0

    // ─────────────────────────────────────────────────────────────────────────
    // Lifecycle
    // ─────────────────────────────────────────────────────────────────────────

    override fun onCreate() {
        super.onCreate()
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {

            ACTION_PLAY -> {
                val volume   = intent.getFloatExtra(EXTRA_VOLUME, 1.0f)
                val message  = intent.getStringExtra(EXTRA_MESSAGE) ?: "Critical Alert"
                val incident = intent.getStringExtra(EXTRA_INCIDENT) ?: ""
                val mode     = intent.getStringExtra(EXTRA_MODE) ?: MODE_FORCE_RING

                startForeground(NOTIF_ID, buildNotification(message, incident, mode))
                acquireWakeLock()
                play(volume, mode)
            }

            ACTION_STOP -> {
                stopAlarm()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }

            ACTION_VOLUME -> {
                val volume = intent.getFloatExtra(EXTRA_VOLUME, 1.0f)
                adjustVolume(volume)
            }
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        stopAlarm()
        super.onDestroy()
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Audio
    // ─────────────────────────────────────────────────────────────────────────

    private fun play(volume: Float, mode: String) {
        mediaPlayer?.release()
        ringPlaysCompleted = 0

        try {
            // Use the device's default alarm sound; falls back to ringtone if unset
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)

            val isForceRing = (mode == MODE_FORCE_RING)

            mediaPlayer = MediaPlayer().apply {
                setDataSource(applicationContext, alarmUri)

                // USAGE_ALARM lets audio bypass DND "priority only" mode on most ROMs
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )

                // FORCE_RING → MediaPlayer loops itself; RING → we count completions
                isLooping = isForceRing
                setVolume(volume, volume)

                if (!isForceRing) {
                    setOnCompletionListener { player -> handleRingCompletion(player, volume) }
                }

                prepare()
                start()
            }

            android.util.Log.d("AlarmService", "Playing [$mode] isPlaying=${mediaPlayer?.isPlaying}")
        } catch (e: Exception) {
            android.util.Log.e("AlarmService", "MediaPlayer failed: ${e.message}", e)
        }
    }

    /**
     * Called each time a non-looping alarm finishes one play.
     * Plays up to [RING_TOTAL_PLAYS] times then stops the service.
     */
    private fun handleRingCompletion(player: MediaPlayer, volume: Float) {
        ringPlaysCompleted++
        if (ringPlaysCompleted < RING_TOTAL_PLAYS) {
            // Play again from the start
            player.seekTo(0)
            player.start()
        } else {
            // All 3 plays done — clean up automatically
            android.util.Log.d("AlarmService", "RING completed $RING_TOTAL_PLAYS times, auto-stopping")
            stopAlarm()
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }

    private fun adjustVolume(volume: Float) {
        mediaPlayer?.setVolume(volume, volume)
    }

    private fun stopAlarm() {
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
        } catch (_: Exception) {}
        mediaPlayer = null

        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = null
    }

    // ─────────────────────────────────────────────────────────────────────────
    // WakeLock — keeps CPU alive so MediaPlayer doesn't get killed
    // ─────────────────────────────────────────────────────────────────────────

    private fun acquireWakeLock() {
        val pm = getSystemService(POWER_SERVICE) as PowerManager
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
            // Max 10 minutes — safety cap so we never hold it forever
            acquire(10 * 60 * 1000L)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Notification
    // ─────────────────────────────────────────────────────────────────────────

    private fun buildNotification(message: String, incidentId: String, mode: String): Notification {
        // Tapping the notification opens MainActivity
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_INCIDENT, incidentId)
        }
        val openAppPi = PendingIntent.getActivity(
            this, 0, openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        // "Acknowledge" action → broadcasts to AlarmActionReceiver → stops service
        val ackIntent = Intent(this, AlarmActionReceiver::class.java).apply {
            action = "ACTION_ACKNOWLEDGE"
            putExtra(EXTRA_INCIDENT, incidentId)
        }
        val ackPi = PendingIntent.getBroadcast(
            this, 0, ackIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val subtitle = when (mode) {
            MODE_RING       -> "Ringing $RING_TOTAL_PLAYS times • $message"
            MODE_FORCE_RING -> "Continuous alert • $message"
            else            -> message
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("🔴 CRITICAL ALERT")
            .setContentText(subtitle)
            .setStyle(NotificationCompat.BigTextStyle().bigText(subtitle))
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setFullScreenIntent(openAppPi, true)   // shows on lockscreen
            .addAction(0, "✅ Acknowledge", ackPi)
            .setOngoing(true)       // cannot be swiped away
            .setAutoCancel(false)
            .build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Critical Alerts",
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = "High-priority developer incident alerts"
                setBypassDnd(true)          // attempt DND bypass
                enableVibration(true)
                setSound(null, null)        // MediaPlayer owns the audio stream
            }
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }
}