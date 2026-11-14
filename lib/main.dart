import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_navigator.dart';
import 'core/notifications/push_notification_service.dart';
import 'core/sync/background_sync_service.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  try {
    await BackgroundSyncScheduler.instance.initialize();
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('تعذرت تهيئة جدولة مزامنة الخلفية: $error\n$stackTrace');
    }
  }
  FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

  try {
    await PushNotificationService.instance.initialize(
      onNotificationTap: AppNavigator.openFromEventId,
    );
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('تعذرت تهيئة استقبال FCM: $error\n$stackTrace');
    }
  }

  runApp(const ProviderScope(child: SmartEventApp()));
  unawaited(_restorePushRegistration());
}

Future<void> _restorePushRegistration() async {
  try {
    await PushNotificationService.instance.restoreEnabledPreference();
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('تعذرت استعادة تسجيل FCM: $error\n$stackTrace');
    }
  }
}
