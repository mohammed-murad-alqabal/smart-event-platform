import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';

import 'cloud_feature_flags.dart';

final class CloudCallableFailure implements Exception {
  const CloudCallableFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

final class CloudCallableService {
  const CloudCallableService();

  bool get available =>
      Firebase.apps.isNotEmpty &&
      firebase_auth.FirebaseAuth.instance.currentUser != null;

  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: CloudFeatureFlags.functionsRegion);

  Future<Map<String, dynamic>> registerForEvent({
    required String eventId,
  }) async {
    final callable = _functions.httpsCallable('registerForEvent');
    try {
      final result = await callable.call<Map<String, dynamic>>({
        'eventId': eventId,
      });
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر الحجز السحابي.');
    }
  }

  Future<void> cancelEventRegistration({required String eventId}) async {
    final callable = _functions.httpsCallable('cancelEventRegistration');
    try {
      await callable.call<Map<String, dynamic>>({'eventId': eventId});
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر إلغاء الحجز السحابي.');
    }
  }

  Future<Map<String, dynamic>> previewCheckIn({
    required String qrValue,
    required String sessionId,
  }) async {
    final callable = _functions.httpsCallable('previewCheckIn');
    try {
      final result = await callable.call<Map<String, dynamic>>({
        'qrValue': qrValue,
        'sessionId': sessionId,
      });
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر معاينة الحضور.');
    }
  }

  Future<Map<String, dynamic>> verifyCheckIn({
    required String qrValue,
    required String sessionId,
  }) async {
    final callable = _functions.httpsCallable('verifyCheckIn');
    try {
      final result = await callable.call<Map<String, dynamic>>({
        'qrValue': qrValue,
        'sessionId': sessionId,
      });
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر تسجيل الحضور السحابي.');
    }
  }

  Future<void> bootstrapFirstAdmin({required String bootstrapSecret}) async {
    final callable = _functions.httpsCallable('bootstrapFirstAdmin');
    try {
      await callable.call<Map<String, dynamic>>({
        'bootstrapSecret': bootstrapSecret,
      });
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر إعداد المدير الأول.');
    }
  }

  Future<void> setUserRole({required String uid, required String role}) async {
    final callable = _functions.httpsCallable('setUserRole');
    try {
      await callable.call<Map<String, dynamic>>({'uid': uid, 'role': role});
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر تعيين الدور السحابي.');
    }
  }

  Future<Map<String, dynamic>> createManagedUser({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String role,
  }) async {
    final callable = _functions.httpsCallable('createManagedUser');
    try {
      final result = await callable.call<Map<String, dynamic>>({
        'name': name,
        'email': email,
        'phone': phone,
        'password': password,
        'role': role,
      });
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(
        error.message ?? 'تعذر إنشاء المستخدم السحابي.',
      );
    }
  }

  Future<void> deleteManagedUser({required String uid}) async {
    final callable = _functions.httpsCallable('deleteManagedUser');
    try {
      await callable.call<Map<String, dynamic>>({'uid': uid});
    } on FirebaseFunctionsException catch (error) {
      throw CloudCallableFailure(error.message ?? 'تعذر عزل المستخدم السحابي.');
    }
  }
}
