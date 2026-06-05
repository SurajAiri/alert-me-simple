import 'package:alert_me_simple/services/notification_service.dart';
import 'package:flutter/material.dart';

class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  String fcmToken = "Fetching...";

  initState() {
    super.initState();
    NotificationService.getDeviceToken().then((token) {
      setState(() {
        fcmToken = token;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Device Screen')),
      body: Column(
        children: [
          const Text('This is the Device Screen!'),
          const SizedBox(height: 20),
          Text(
            'FCM Token: $fcmToken',
          ), // option to refresh token, copy to clipboard, etc. and improved UI/UX
        ],
      ),
    );
  }
}
