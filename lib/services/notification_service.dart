import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// import 'package:open_alert_app/services/alarm_service.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp();
  await NotificationService.instance.setupFlutterNotifications();
  NotificationService.instance.notificationActionHandler(message);
  // await NotificationService.instance.showNotification(message);
}

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final _messaging = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();
  bool _isFlutterLocalNotificationsInitialized = false;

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
    print('Permission status: ${settings.authorizationStatus}');

    final androidImplementation = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await androidImplementation?.requestNotificationsPermission();
  }

  Future<void> setupFlutterNotifications() async {
    if (_isFlutterLocalNotificationsInitialized) {
      return;
    }

    // android initialization
    const channel = AndroidNotificationChannel(
      "high_importance_channel",
      "High Importance Notification",
      description: "This channel is used for important notifications",
      importance: Importance.high,
    );

    const alarmChannel = AndroidNotificationChannel(
      "alarm_channel",
      "Alarm Notification",
      description: "Channel for alarm notifications",
      importance: Importance.max,
      playSound: true,
    );

    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();

    await androidPlugin?.createNotificationChannel(channel);
    await androidPlugin?.createNotificationChannel(alarmChannel);

    const initializationSettingsAndroid = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    // ios setup
    const initializationSettingsIOS = DarwinInitializationSettings();

    const initializationSettings = InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    // flutter notification setup
    await _localNotifications.initialize(
      settings: initializationSettings,
      onDidReceiveNotificationResponse: (details) {
        // Handle notification tapped logic here
      },
    );

    _isFlutterLocalNotificationsInitialized = true;
  }

  Future<void> showNotification(RemoteMessage message) async {
    RemoteNotification? notification = message.notification;
    AndroidNotification? android = message.notification?.android;

    bool isAlarm = message.data['action'] == 'play_alarm';

    if ((notification != null && android != null) || isAlarm) {
      String title = notification?.title ?? "Alarm Alert";
      String body = notification?.body ?? "Tap to stop alarm";

      String channelId = isAlarm ? "alarm_channel" : "high_importance_channel";
      String channelName = isAlarm
          ? "Alarm Notification"
          : "High Importance Notification";

      await _localNotifications.show(
        id: 888,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            channelId,
            channelName,
            channelDescription: "Important notifications",
            icon: android?.smallIcon ?? '@mipmap/ic_launcher',
            priority: Priority.max,
            importance: Importance.max,
            fullScreenIntent: true,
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
            timeoutAfter: isAlarm ? 300000 : null,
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
  }

  Future<void> cancelAlarmNotification() async {
    // await _localNotifications.cancel(888);
  }

  Future<void> _handleBackgroundMessage(RemoteMessage message) async {
    // await showNotification(message); // todo: have to check if this is causing two time showing notification
    // notificationActionHandler(message);
  }

  void notificationActionHandler(RemoteMessage message) {
    final data = message.data;
    final action = data['action'];
    // data['action'] -> play_alarm, stop_alarm
    print('Notification action: $action');
    if (action == 'play_alarm') {
      // play alarm sound
      // AlarmService.instance.playAlarm();
      // showNotification(message);
      print('Playing alarm sound from notification action');
    } else if (action == 'stop_alarm') {
      // stop alarm sound
      // AlarmService.instance.stopAlarm();
      cancelAlarmNotification();
      print('Stopping alarm sound from notification action');
    }
  }

  Future<void> _setupMessageHandlers() async {
    // foreground message handler
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      print("foreground message data: ${message.data}");
      // notificationActionHandler(message);

      showNotification(message);
    });

    // background & terminated message handler
    FirebaseMessaging.onMessageOpenedApp.listen(_handleBackgroundMessage);

    // // opened app
    // final initialMessage = await _messaging.getInitialMessage();
    // if (initialMessage != null) {
    //   _handleBackgroundMessage(initialMessage);
    // }
  }

  static Future<NotificationService> initialize() async {
    FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
    final service = NotificationService.instance;
    await service._requestPermission();
    await service.setupFlutterNotifications();
    await service._setupMessageHandlers();

    final token = await service._messaging.getToken();
    print("Firebase Messaging Token: $token");
    return service;
  }
}
