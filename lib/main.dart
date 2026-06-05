import 'package:alert_me_simple/firebase_options.dart';
import 'package:alert_me_simple/screens/alert.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import 'services/notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  await NotificationService.initialize();

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Flutter Demo',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.deepPurple),
      ),
      // home: const HomeScreen(),
      // home: DeviceScreen(),
      home: const AlertScreen(),
    );
  }
}
