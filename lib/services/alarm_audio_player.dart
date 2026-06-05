import 'package:flutter/services.dart';

/// The three alert modes that map to the backend enum:
///
/// ```
/// NONE            → show notification only, no audio
/// RING            → play alarm 3× then auto-stop (vibrate + ring)
/// FORCE_RING      → loop alarm until developer taps "Acknowledge"
/// ```
enum AlertMode { none, ring, forceRing }

extension AlertModeX on AlertMode {
  /// Wire value sent to the Android foreground service.
  String get nativeValue => switch (this) {
        AlertMode.none => 'NONE',
        AlertMode.ring => 'RING',
        AlertMode.forceRing => 'FORCE_RING',
      };

  String get label => switch (this) {
        AlertMode.none => 'Notify only',
        AlertMode.ring => 'Ring 3× then stop',
        AlertMode.forceRing => 'Ring until acknowledged',
      };
}

/// Dart wrapper around the native [AlarmForegroundService] via MethodChannel.
///
/// ──────────────────────────────────────────────────────────────────────────
/// FCM message format the backend MUST use for background/killed alarms:
///
/// {
///   "android": { "priority": "high" },   ← REQUIRED — wakes device from Doze
///   "data": {
///     "action":      "RING|FORCE_RING_START|FORCE_RING_END|NONE",
///     "message":     "Prod DB is down",
///     "incident_id": "inc-001"
///   }
///   // NO "notification" field — pure data message ensures onReceive() fires
/// }
/// ──────────────────────────────────────────────────────────────────────────
class AlarmAudioPlayer {
  static const _channel = MethodChannel('com.surajairi/alarm_player');

  /// Starts the alarm foreground service.
  Future<void> play({
    AlertMode mode = AlertMode.forceRing,
    double volume = 1.0,
    String message = 'Critical Alert',
    String incidentId = '',
  }) async {
    await _channel.invokeMethod<void>('play', {
      'mode': mode.nativeValue,
      'volume': volume,
      'message': message,
      'incident_id': incidentId,
    });
  }

  /// Stops the alarm and removes the foreground notification.
  Future<void> stop() async {
    await _channel.invokeMethod<void>('stop');
  }

  /// Adjusts the alarm volume without restarting it (0.0 – 1.0).
  Future<void> setVolume(double volume) async {
    assert(volume >= 0.0 && volume <= 1.0);
    await _channel.invokeMethod<void>('setVolume', {'volume': volume});
  }

  /// Opens the system "Ignore battery optimizations?" dialog if not yet exempted.
  ///
  /// **Call this once when the app is set up.** Without battery optimization
  /// exemption, Samsung / Xiaomi / OPPO devices will kill the background alarm
  /// process and the alarm won't ring when the app is closed.
  Future<void> requestBatteryOptimization() async {
    await _channel.invokeMethod<void>('requestBatteryOptimization');
  }

  /// Returns true if the app is already battery-optimization-exempted.
  Future<bool> isBatteryOptimizationExempted() async {
    return await _channel.invokeMethod<bool>('isBatteryOptimizationExempted') ?? false;
  }
}
