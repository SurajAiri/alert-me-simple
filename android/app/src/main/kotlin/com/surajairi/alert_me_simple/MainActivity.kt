package com.surajairi.alert_me_simple

import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import com.surajairi.alert_me_simple.alarm.AlarmChannelHandler

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            AlarmChannelHandler.CHANNEL
        ).setMethodCallHandler(AlarmChannelHandler(this))
    }
}