import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';

import 'app/app.dart';
import 'app/app_navigator.dart';
import 'core/notifications/local_notification_service.dart';
import 'core/cloud/cloud_feature_flags.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (CloudFeatureFlags.useFirebaseEmulators && kReleaseMode) {
    throw StateError('لا يمكن تشغيل محاكيات Firebase في إصدار الإنتاج.');
  }
  if (CloudFeatureFlags.enabled) {
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      if (CloudFeatureFlags.useFirebaseEmulators) {
        await _configureFirebaseEmulators();
      }
    } catch (error, stackTrace) {
      if (CloudFeatureFlags.useFirebaseEmulators) rethrow;
      if (kDebugMode) {
        debugPrint('تعذر تهيئة Firebase: $error\n$stackTrace');
      }
    }
  }
  runApp(const ProviderScope(child: SmartEventApp()));
  unawaited(_initializeLocalNotifications());
}

Future<void> _configureFirebaseEmulators() async {
  final host = CloudFeatureFlags.firebaseEmulatorHost;
  await FirebaseAuth.instance.useAuthEmulator(
    host,
    9099,
    automaticHostMapping: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator(
    host,
    8080,
    automaticHostMapping: false,
  );
  FirebaseFunctions.instanceFor(region: CloudFeatureFlags.functionsRegion)
      .useFunctionsEmulator(host, 5001, automaticHostMapping: false);
  await FirebaseStorage.instance.useStorageEmulator(
    host,
    9199,
    automaticHostMapping: false,
  );
}

Future<void> _initializeLocalNotifications() async {
  try {
    await LocalNotificationService.instance.initialize(
      onNotificationTap: AppNavigator.openFromEventId,
    );
  } catch (error, stackTrace) {
    if (kDebugMode) {
      debugPrint('تعذرت تهيئة التذكيرات المحلية: $error\n$stackTrace');
    }
  }
}
