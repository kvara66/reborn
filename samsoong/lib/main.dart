import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'splash_screen.dart';
import 'setting.dart';
import 'firebase_options.dart';
import 'config.dart';

Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  await AppConfig.init();

  // FCM 백그라운드 핸들러 등록
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  // 알림 권한 요청 + FCM 토큰 저장 (실패해도 앱 계속 실행)
  _initFcm().catchError((_) {});
  await initNotifications();
  runApp(const FigmaToCodeApp());
}

Future<void> _initFcm() async {
  try {
    final messaging = FirebaseMessaging.instance;
    await messaging.requestPermission(alert: true, badge: true, sound: true);

    final token = await messaging.getToken();
    if (token == null) return;

    final prefs = await SharedPreferences.getInstance();
    final uid = prefs.getString('uid');
    if (uid != null && uid.isNotEmpty) {
      await FirebaseFirestore.instance
          .collection('users').doc(uid)
          .update({'fcmToken': token});
    }

    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(alert: true, badge: true, sound: true);
  } catch (_) {}
}

class FigmaToCodeApp extends StatelessWidget {
  const FigmaToCodeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Inter',
        scaffoldBackgroundColor: const Color(0xFFF5F0E8),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFDFAF4),
          foregroundColor: Color(0xFF2C1E14),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
        colorScheme: ColorScheme.light(
          primary: const Color(0xFF2D3A5C),
          surface: const Color(0xFFFDFAF4),
          background: const Color(0xFFF5F0E8),
        ),
        dividerColor: const Color(0xFFD9CDB8),
        iconButtonTheme: IconButtonThemeData(
          style: ButtonStyle(
            padding: WidgetStateProperty.all(const EdgeInsets.all(12)),
            minimumSize: WidgetStateProperty.all(const Size(48, 48)),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(
            padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
            minimumSize: WidgetStateProperty.all(const Size(48, 48)),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ButtonStyle(
            padding: WidgetStateProperty.all(const EdgeInsets.symmetric(horizontal: 20, vertical: 14)),
            minimumSize: WidgetStateProperty.all(const Size(48, 48)),
            tapTargetSize: MaterialTapTargetSize.padded,
          ),
        ),
      ),
      home: const SplashScreen(),
    );
  }
}