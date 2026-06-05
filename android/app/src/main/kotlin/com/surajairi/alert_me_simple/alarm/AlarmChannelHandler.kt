package com.surajairi.alert_me_simple.alarm

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.PowerManager
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges Flutter MethodChannel calls to [AlarmForegroundService].
 *
 * Channel: "com.surajairi/alarm_player"
 *
 * Methods:
 *   play(mode, volume, message, incident_id)
 *   stop()
 *   setVolume(volume)
 *   requestBatteryOptimization()  ← opens system dialog if not yet exempted
 *   isBatteryOptimizationExempted() → bool
 */
class AlarmChannelHandler(private val context: Context) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL = "com.surajairi/alarm_player"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {

            "play" -> {
                val mode = call.argument<String>("mode") ?: AlarmForegroundService.MODE_FORCE_RING
                val intent = Intent(context, AlarmForegroundService::class.java).apply {
                    action = AlarmForegroundService.ACTION_PLAY
                    putExtra(AlarmForegroundService.EXTRA_MODE, mode)
                    putExtra(AlarmForegroundService.EXTRA_SOUND,
                        call.argument<String>("sound") ?: "alarm")
                    putExtra(AlarmForegroundService.EXTRA_VOLUME,
                        (call.argument<Double>("volume") ?: 1.0).toFloat())
                    putExtra(AlarmForegroundService.EXTRA_MESSAGE,
                        call.argument<String>("message") ?: "Critical Alert")
                    putExtra(AlarmForegroundService.EXTRA_INCIDENT,
                        call.argument<String>("incident_id") ?: "")
                }
                ContextCompat.startForegroundService(context, intent)
                result.success(null)
            }

            "stop" -> {
                context.startService(
                    Intent(context, AlarmForegroundService::class.java).apply {
                        action = AlarmForegroundService.ACTION_STOP
                    }
                )
                result.success(null)
            }

            "setVolume" -> {
                val volume = (call.argument<Double>("volume") ?: 1.0).toFloat()
                context.startService(
                    Intent(context, AlarmForegroundService::class.java).apply {
                        action = AlarmForegroundService.ACTION_VOLUME
                        putExtra(AlarmForegroundService.EXTRA_VOLUME, volume)
                    }
                )
                result.success(null)
            }

            /**
             * Shows the system "Ignore battery optimizations?" dialog if the app is not yet
             * exempted. Once exempted, Android won't kill the app's background processes,
             * which is CRITICAL for the alarm to fire reliably on Samsung/Xiaomi/OPPO.
             */
            "requestBatteryOptimization" -> {
                val pm = context.getSystemService(PowerManager::class.java)
                if (!pm.isIgnoringBatteryOptimizations(context.packageName)) {
                    val intent = Intent(
                        Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                        Uri.parse("package:${context.packageName}")
                    ).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK
                    }
                    context.startActivity(intent)
                }
                result.success(null)
            }

            /**
             * Returns true if the app is already exempted from battery optimisation.
             * Use this to decide whether to show an in-app explanation before the dialog.
             */
            "isBatteryOptimizationExempted" -> {
                val pm = context.getSystemService(PowerManager::class.java)
                result.success(pm.isIgnoringBatteryOptimizations(context.packageName))
            }

            else -> result.notImplemented()
        }
    }
}