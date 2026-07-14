import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'alarm_audio_player.dart';

// ─── Background handler (top-level function, required by firebase_messaging) ───
//
// IMPORTANT: When a FCM push arrives and the app is killed/background, the
// native MyFirebaseMessagingService.kt already starts the AlarmForegroundService
// directly on the native side. This handler is called by Flutter in a separate
// headless isolate and should NOT also start the alarm (double-trigger).
//
// Its only job is to initialise Flutter plugins so that flutter_local_notifications
// can show a standard notification for NONE-mode pushes.
@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await NotificationService.instance.setupFlutterNotifications();

  // For NONE-mode, show a standard notification via flutter_local_notifications.
  // For RING / FORCE_RING, the native side already triggered the alarm service.
  final action = message.data['action'];
  if (action == null || action == 'NONE') {
    await NotificationService.instance.showNotification(message);
  }
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final _messaging = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();
  bool _isFlutterLocalNotificationsInitialized = false;

  // ─── Permissions ──────────────────────────────────────────────────────────

  Future<void> _requestPermission() async {
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
      provisional: false,
      announcement: false,
      carPlay: false,
      criticalAlert: true,
    );
    debugPrint('FCM permission status: ${settings.authorizationStatus}');

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidImplementation?.requestNotificationsPermission();
  }

  // ─── Initialisation ───────────────────────────────────────────────────────

  Future<void> setupFlutterNotifications() async {
    if (_isFlutterLocalNotificationsInitialized) return;

    // Standard high-importance channel (used for NONE-mode notifications)
    const channel = AndroidNotificationChannel(
      'high_importance_channel',
      'High Importance Notification',
      description: 'Standard developer alert notifications',
      importance: Importance.high,
    );

    // Alarm channel (used for RING / FORCE_RING local notifications if needed)
    const alarmChannel = AndroidNotificationChannel(
      'alarm_channel',
      'Alarm Notification',
      description: 'Critical alarm notifications',
      importance: Importance.max,
      playSound: true,
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    await androidPlugin?.createNotificationChannel(channel);
    await androidPlugin?.createNotificationChannel(alarmChannel);

    const initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const initializationSettingsIOS = DarwinInitializationSettings();

    const initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _localNotifications.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (details) {
        // TODO: navigate to incident detail screen based on payload
        debugPrint('Notification tapped: ${details.payload}');
      },
    );

    _isFlutterLocalNotificationsInitialized = true;
  }

  // ─── Notification display ─────────────────────────────────────────────────

  /// Shows a flutter_local_notifications notification.
  /// Used for NONE-mode alerts (no audio) and foreground FCM messages.
  Future<void> showNotification(RemoteMessage message) async {
    final notification = message.notification;
    final android = message.notification?.android;
    final isAlarm = message.data['action'] == 'RING' ||
        message.data['action'] == 'FORCE_RING_START' || message.data['action'] == 'RING_STOP';

    if (notification == null && !isAlarm) return;

    final title = notification?.title ?? 'Alert';
    final body = notification?.body ?? message.data['message'] ?? 'Tap to view';
    final channelId = isAlarm ? 'alarm_channel' : 'high_importance_channel';
    final channelName =
        isAlarm ? 'Alarm Notification' : 'High Importance Notification';

    await _localNotifications.show(
      id: 888,
      title: title,
      body: body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: 'Developer incident alert',
          icon: android?.smallIcon ?? '@mipmap/ic_launcher',
          priority: Priority.max,
          importance: Importance.max,
          fullScreenIntent: isAlarm,
          visibility: NotificationVisibility.public,
          enableLights: true,
          enableVibration: true,
          ongoing: isAlarm,
          autoCancel: !isAlarm,
          audioAttributesUsage: isAlarm
              ? AudioAttributesUsage.alarm
              : AudioAttributesUsage.notification,
          category: isAlarm
              ? AndroidNotificationCategory.alarm
              : AndroidNotificationCategory.message,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.critical,
        ),
      ),
      payload: message.data.toString(),
    );
  }

  Future<void> cancelAlarmNotification() async {
    await _localNotifications.cancel(id: 888);
  }

  // ─── Foreground message handler ───────────────────────────────────────────

  /// Called when a FCM message arrives while the app is in the FOREGROUND.
  /// The native service does NOT fire in foreground, so Flutter handles it here.
  Future<void> _handleForegroundMessage(RemoteMessage message) async {
    debugPrint('FCM foreground: action=${message.data["action"]}');
    final action = message.data['action'];

    switch (action) {
      case 'RING':
      case 'FORCE_RING_START':
        final mode = action == 'RING' ? AlertMode.ring : AlertMode.forceRing;
        await AlarmAudioPlayer().play(
          mode: mode,
          message: message.data['message'] ??
              message.notification?.body ??
              'Critical Alert',
          incidentId: message.data['incident_id'] ?? '',
        );
        break;

      case 'RING_STOP':
      case 'FORCE_RING_STOP':
      case 'STOP_ALARM':
        await AlarmAudioPlayer().stop();
        break;

      case 'NONE':
      default:
        // Just show a standard notification
        await showNotification(message);
        break;
    }
  }

  Future<void> _setupMessageHandlers() async {
    // Foreground: Flutter handles alarm triggering
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Background tap (user taps notification to open app): no alarm restart needed
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      debugPrint('Notification opened app: ${message.data}');
      // TODO: navigate to the relevant incident screen
    });
  }

  // ─── Public API ───────────────────────────────────────────────────────────

  static Future<NotificationService> initialize() async {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    final service = NotificationService.instance;
    await service._requestPermission();
    await service.setupFlutterNotifications();
    await service._setupMessageHandlers();

    // Request battery optimization exemption — CRITICAL for Samsung/Xiaomi/OPPO.
    // Without this, the OS kills background processes and the alarm won't fire
    // when the app is closed. This shows a one-time system dialog.
    await AlarmAudioPlayer().requestBatteryOptimization();

    final token = await service._messaging.getToken();
    debugPrint('FCM token: $token');
    return service;
  }

  static Future<String> getDeviceToken() async {
    return await instance._messaging.getToken() ?? '';
  }
}
