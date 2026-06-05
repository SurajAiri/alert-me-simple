import 'package:flutter/services.dart';

/// The three alert modes that map to the Python backend enum:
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
/// Usage:
/// ```dart
/// final player = AlarmAudioPlayer();
/// await player.play(
///   mode: AlertMode.forceRing,
///   message: 'Prod DB is down',
///   incidentId: 'inc-001',
/// );
/// // ... later, when user acknowledges:
/// await player.stop();
/// ```
class AlarmAudioPlayer {
  static const _channel = MethodChannel('com.surajairi/alarm_player');

  /// Starts the alarm foreground service.
  ///
  /// [mode] controls the alert behaviour:
  ///   - [AlertMode.ring] → plays 3× then auto-stops
  ///   - [AlertMode.forceRing] → loops until [stop] is called
  ///
  /// [message] is shown in the persistent notification.
  /// [incidentId] is forwarded to the Acknowledge action for backend tracking.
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
    assert(volume >= 0.0 && volume <= 1.0, 'Volume must be between 0.0 and 1.0');
    await _channel.invokeMethod<void>('setVolume', {'volume': volume});
  }
}
