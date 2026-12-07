import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/app_navigator.dart';
import 'core/notifications/local_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await LocalNotificationService.instance.initialize(
      onNotificationTap: AppNavigator.openFromEventId,
    );
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('تعذرت تهيئة التذكيرات المحلية: $error\n$stackTrace');
    }
  }
  runApp(const ProviderScope(child: SmartEventApp()));
}
