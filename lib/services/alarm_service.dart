// // actions required: start alarm sound, stop alarm sound
// import 'dart:isolate';
// import 'dart:ui';
// import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

// class AlarmService {
//   AlarmService._();
//   static final AlarmService instance = AlarmService._();
//   factory AlarmService() {
//     return instance;
//   }
//   late final FlutterRingtonePlayer _ringtonePlayer = FlutterRingtonePlayer();
//   bool _isPlaying = false;
//   static const String _isolateName = 'alarm_isolate';

//   void playAlarm() {
//     print("Already playing status: $_isPlaying");
//     if (_isPlaying) return;

//     // Register port for cross-isolate communication
//     final ReceivePort receivePort = ReceivePort();
//     final bool registered = IsolateNameServer.registerPortWithName(
//       receivePort.sendPort,
//       _isolateName,
//     );

//     if (!registered) {
//       IsolateNameServer.removePortNameMapping(_isolateName);
//       IsolateNameServer.registerPortWithName(
//         receivePort.sendPort,
//         _isolateName,
//       );
//     }

//     receivePort.listen((message) {
//       if (message == 'stop') {
//         print("Received stop command in isolate");
//         stopAlarm();
//         receivePort.close();
//         IsolateNameServer.removePortNameMapping(_isolateName);
//       }
//     });

//     _ringtonePlayer.play(
//       android: AndroidSounds.ringtone,
//       ios: IosSounds.glass,
//       looping: true, // Android only - API >= 28
//       volume: 0.1, // Android only - API >= 28
//       asAlarm: true, // Android only - all APIs
//     );
//     _isPlaying = true;
//   }

//   void stopAlarm() {
//     print("Stopping alarm. Is playing: $_isPlaying");

//     // Stop local playback
//     _ringtonePlayer.stop();
//     _isPlaying = false;

//     // Send stop signal to other isolates (e.g. background)
//     final SendPort? sendPort = IsolateNameServer.lookupPortByName(_isolateName);
//     if (sendPort != null) {
//       print("Sending stop command to background isolate");
//       sendPort.send('stop');
//     }
//   }
// }
