package com.surajairi.alert_me_simple.alarm

import android.app.*
import android.content.Intent
import android.content.SharedPreferences
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.IBinder
import android.os.PowerManager
import android.util.Log
import androidx.core.app.NotificationCompat
import com.surajairi.alert_me_simple.MainActivity
import com.surajairi.alert_me_simple.R

class AlarmForegroundService : Service() {

    companion object {
        const val CHANNEL_ID    = "critical_alerts"
        const val NOTIF_ID      = 1001
        private const val TAG   = "AlarmService"

        // Intent actions (sent from AlertFcmReceiver / AlarmChannelHandler)
        const val ACTION_PLAY   = "ACTION_PLAY"
        const val ACTION_STOP   = "ACTION_STOP"
        const val ACTION_VOLUME = "ACTION_VOLUME"

        // Intent extras
        const val EXTRA_SOUND    = "sound_name"
        const val EXTRA_VOLUME   = "volume"
        const val EXTRA_MESSAGE  = "message"
        const val EXTRA_INCIDENT = "incident_id"
        /**
         * Alert mode:
         *   RING        → play system alarm 3× then auto-stop
         *   FORCE_RING  → loop alarm until developer taps Acknowledge
         */
        const val EXTRA_MODE     = "mode"

        const val MODE_RING       = "RING"
        const val MODE_FORCE_RING = "FORCE_RING"

        private const val RING_TOTAL_PLAYS = 3
        private const val WAKE_LOCK_TAG    = "AlertMe::AlarmWakeLock"

        // SharedPreferences keys for START_STICKY restart persistence
        private const val PREFS_NAME       = "alarm_state"
        private const val PREF_MODE        = "mode"
        private const val PREF_MESSAGE     = "message"
        private const val PREF_INCIDENT    = "incident"
        private const val PREF_VOLUME      = "volume"
        private const val PREF_ACTIVE      = "active"
    }

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var ringPlaysCompleted = 0

    private val prefs: SharedPreferences by lazy {
        getSharedPreferences(PREFS_NAME, MODE_PRIVATE)
    }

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

                Log.d(TAG, "ACTION_PLAY mode=$mode message=$message")

                // Persist so we can resume if Android kills and restarts with START_STICKY
                prefs.edit()
                    .putBoolean(PREF_ACTIVE, true)
                    .putString(PREF_MODE, mode)
                    .putString(PREF_MESSAGE, message)
                    .putString(PREF_INCIDENT, incident)
                    .putFloat(PREF_VOLUME, volume)
                    .apply()

                // CRITICAL FIX: Acquire wake lock BEFORE startForeground().
                // Without this, the CPU can suspend in the window between the receiver
                // handing off control and the service actually calling startForeground(),
                // causing the service to be silently dropped by Android.
                acquireWakeLock()
                startForegroundCompat(NOTIF_ID, buildNotification(message, incident, mode))
                play(volume, mode)
            }

            ACTION_STOP -> {
                Log.d(TAG, "ACTION_STOP")
                // Clear persisted state so START_STICKY restart doesn't resume
                prefs.edit().putBoolean(PREF_ACTIVE, false).apply()
                stopAlarm()
                stopForeground(STOP_FOREGROUND_REMOVE)
                stopSelf()
            }

            ACTION_VOLUME -> {
                val volume = intent.getFloatExtra(EXTRA_VOLUME, 1.0f)
                adjustVolume(volume)
            }

            null -> {
                // Service restarted by START_STICKY after being killed by OS.
                // Resume alarm if it was active before the kill.
                val wasActive = prefs.getBoolean(PREF_ACTIVE, false)
                Log.d(TAG, "START_STICKY restart, wasActive=$wasActive")
                if (wasActive) {
                    val mode     = prefs.getString(PREF_MODE, MODE_FORCE_RING) ?: MODE_FORCE_RING
                    val message  = prefs.getString(PREF_MESSAGE, "Critical Alert") ?: "Critical Alert"
                    val incident = prefs.getString(PREF_INCIDENT, "") ?: ""
                    val volume   = prefs.getFloat(PREF_VOLUME, 1.0f)
                    Log.d(TAG, "Resuming alarm after OS restart: mode=$mode")
                    // Same fix: wake lock before startForeground on START_STICKY restart
                    acquireWakeLock()
                    startForegroundCompat(NOTIF_ID, buildNotification(message, incident, mode))
                    play(volume, mode)
                } else {
                    stopSelf()
                }
            }
        }
        return START_STICKY
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        Log.d(TAG, "onDestroy")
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
            // Use the device's default alarm sound — same one the clock app uses.
            // USAGE_ALARM routes audio through the alarm stream which bypasses
            // DND "Priority Only" mode (if the user allows alarms in DND settings).
            val alarmUri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
                ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)

            val isForceRing = (mode == MODE_FORCE_RING)

            mediaPlayer = MediaPlayer().apply {
                // CRITICAL FIX: Tell MediaPlayer to hold its own PARTIAL_WAKE_LOCK.
                // This keeps the CPU alive for the entire duration of audio playback,
                // even if our service's explicit wake lock were to expire early.
                // Without this, the CPU can suspend mid-playback on some devices.
                setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
                setDataSource(applicationContext, alarmUri)
                setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                isLooping = isForceRing
                setVolume(volume, volume)
                if (!isForceRing) {
                    setOnCompletionListener { player -> handleRingCompletion(player, volume) }
                }
                prepare()
                start()
            }
            Log.d(TAG, "MediaPlayer started. isPlaying=${mediaPlayer?.isPlaying} mode=$mode")
        } catch (e: Exception) {
            Log.e(TAG, "MediaPlayer failed: ${e.message}", e)
        }
    }

    /**
     * Called each time the alarm finishes one play in RING mode.
     * Plays up to [RING_TOTAL_PLAYS] times then stops automatically.
     */
    private fun handleRingCompletion(player: MediaPlayer, volume: Float) {
        ringPlaysCompleted++
        Log.d(TAG, "Ring completed #$ringPlaysCompleted / $RING_TOTAL_PLAYS")
        if (ringPlaysCompleted < RING_TOTAL_PLAYS) {
            player.seekTo(0)
            player.start()
        } else {
            Log.d(TAG, "RING mode done — auto-stopping")
            prefs.edit().putBoolean(PREF_ACTIVE, false).apply()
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
    // WakeLock — keeps CPU alive so MediaPlayer isn't killed mid-alarm
    // ─────────────────────────────────────────────────────────────────────────

    private fun acquireWakeLock() {
        val pm = getSystemService(POWER_SERVICE) as PowerManager
        wakeLock?.let { if (it.isHeld) it.release() }
        wakeLock = pm.newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, WAKE_LOCK_TAG).apply {
            // 30-minute cap — FORCE_RING alerts may legitimately run for a long time.
            // MediaPlayer.setWakeMode() provides an additional safety net for audio.
            acquire(30 * 60 * 1000L)
        }
        Log.d(TAG, "WakeLock acquired")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // startForeground compat — uses typed foreground service on API 29+.
    // Android 14 requires the service type to be declared when starting a
    // foreground service from the background (e.g. from a BroadcastReceiver).
    // Without this, the OS may kill the service start silently on API 34+.
    // ─────────────────────────────────────────────────────────────────────────

    private fun startForegroundCompat(id: Int, notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(
                id,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
            )
        } else {
            startForeground(id, notification)
        }
        Log.d(TAG, "startForeground called (API ${Build.VERSION.SDK_INT})")
    }

    // ─────────────────────────────────────────────────────────────────────────
    // Notification
    // ─────────────────────────────────────────────────────────────────────────

    private fun buildNotification(message: String, incidentId: String, mode: String): Notification {
        val openAppIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_INCIDENT, incidentId)
        }
        val openAppPi = PendingIntent.getActivity(
            this, 0, openAppIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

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
            // VISIBILITY_PUBLIC: show full notification content on the lock screen.
            // Without this, Android shows a redacted "Contents hidden" placeholder
            // and the full-screen intent may not trigger on a locked device.
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setFullScreenIntent(openAppPi, true)
            .addAction(0, "✅ Acknowledge", ackPi)
            .setOngoing(true)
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
                setBypassDnd(true)
                enableVibration(true)
                setSound(null, null)  // MediaPlayer owns the audio
            }
            getSystemService(NotificationManager::class.java)
                .createNotificationChannel(channel)
        }
    }
}