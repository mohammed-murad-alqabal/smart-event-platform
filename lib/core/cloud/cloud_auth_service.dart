import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';

import '../../features/auth/domain/entities/user.dart';

final class CloudAuthFailure implements Exception {
  const CloudAuthFailure(this.message, {this.allowLocalFallback = false});
  final String message;
  final bool allowLocalFallback;
  @override
  String toString() => message;
}

class CloudAuthService {
  const CloudAuthService();

  bool get available =>
      Firebase.apps.isNotEmpty &&
      firebase_auth.FirebaseAuth.instance.app.name.isNotEmpty;

  Future<User> signIn({required String email, required String password}) async {
    if (!available) {
      throw const CloudAuthFailure('خدمات Firebase غير مهيأة على هذا الجهاز.');
    }
    try {
      final credential = await firebase_auth.FirebaseAuth.instance
          .signInWithEmailAndPassword(
            email: email.trim().toLowerEmail,
            password: password,
          );
      final account = credential.user;
      if (account == null) {
        throw const CloudAuthFailure('تعذر إنشاء جلسة المستخدم السحابي.');
      }
      final tokenResult = await account.getIdTokenResult(true);
      final profile = await _ensureProfile(
        uid: account.uid,
        name: account.displayName?.trim().isNotEmpty == true
            ? account.displayName!.trim()
            : email.trim().split('@').first,
        email: account.email?.trim().toLowerEmail ?? email.trim().toLowerEmail,
        tokenRole: tokenResult.claims?['role'],
      );
      return profile;
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw CloudAuthFailure(
        _authMessage(error),
        allowLocalFallback: error.code == 'network-request-failed',
      );
    }
  }

  Future<User> register({
    required String name,
    required String email,
    required String password,
  }) async {
    if (!available) {
      throw const CloudAuthFailure('خدمات Firebase غير مهيأة على هذا الجهاز.');
    }
    try {
      final credential = await firebase_auth.FirebaseAuth.instance
          .createUserWithEmailAndPassword(
            email: email.trim().toLowerEmail,
            password: password,
          );
      final account = credential.user;
      if (account == null) {
        throw const CloudAuthFailure('تعذر إنشاء الحساب السحابي.');
      }
      await account.updateDisplayName(name.trim());
      final now = DateTime.now().toUtc();
      final user = User(
        id: account.uid,
        name: name.trim(),
        email: account.email?.trim().toLowerEmail ?? email.trim().toLowerEmail,
        role: 'participant',
        phone: '',
        createdAt: now,
      );
      await FirebaseFirestore.instance.collection('users').doc(account.uid).set(
        {
          'name': user.name,
          'email': user.email,
          'phone': '',
          'role': 'participant',
          'createdAt': Timestamp.fromDate(user.createdAt),
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(merge: true),
      );
      return user;
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw CloudAuthFailure(_authMessage(error));
    } on FirebaseException catch (error) {
      throw CloudAuthFailure(error.message ?? 'تعذر حفظ ملف الحساب السحابي.');
    }
  }

  Future<void> sendPasswordReset(String email) async {
    if (!available) {
      throw const CloudAuthFailure('خدمات Firebase غير مهيأة على هذا الجهاز.');
    }
    try {
      await firebase_auth.FirebaseAuth.instance.sendPasswordResetEmail(
        email: email.trim().toLowerEmail,
      );
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw CloudAuthFailure(_authMessage(error));
    }
  }

  Future<void> signOut() async {
    if (available) {
      await firebase_auth.FirebaseAuth.instance.signOut();
    }
  }

  Future<User> _ensureProfile({
    required String uid,
    required String name,
    required String email,
    required Object? tokenRole,
  }) async {
    final firestore = FirebaseFirestore.instance;
    final doc = firestore.collection('users').doc(uid);
    final snapshot = await doc.get();
    if (!snapshot.exists) {
      const validRoles = {'participant', 'organizer', 'admin'};
      if (tokenRole is String &&
          validRoles.contains(tokenRole) &&
          tokenRole != 'participant') {
        throw const CloudAuthFailure(
          'ملف الحساب ذي الصلاحية الموثوقة غير موجود؛ تواصل مع المدير.',
        );
      }
      final now = DateTime.now().toUtc();
      await doc.set({
        'name': name,
        'email': email,
        'phone': '',
        'role': 'participant',
        'createdAt': Timestamp.fromDate(now),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      final existingData = snapshot.data();
      if (existingData == null) {
        throw const CloudAuthFailure('ملف الحساب السحابي غير صالح.');
      }
      final missingFields = <String, Object?>{};
      if (!existingData.containsKey('email')) {
        missingFields['email'] = email;
      }
      if (!existingData.containsKey('createdAt')) {
        missingFields['createdAt'] = FieldValue.serverTimestamp();
      }
      if (missingFields.isNotEmpty) {
        await doc.set(missingFields, SetOptions(merge: true));
      }
    }
    final data = snapshot.data();
    if (data?['active'] == false) {
      throw const CloudAuthFailure('تم تعطيل هذا الحساب.');
    }
    const validRoles = {'participant', 'organizer', 'admin'};
    final storedRole = data?['role'];
    if (storedRole is String &&
        validRoles.contains(storedRole) &&
        ((tokenRole is String && validRoles.contains(tokenRole))
            ? tokenRole != storedRole
            : storedRole != 'participant')) {
      throw const CloudAuthFailure(
        'دور الحساب السحابي غير متزامن مع صلاحياته الموثوقة؛ تواصل مع المدير.',
      );
    }
    final createdAt = data?['createdAt'];
    return User(
      id: uid,
      name: (data?['name'] as String?)?.trim().isNotEmpty == true
          ? (data!['name'] as String).trim()
          : name,
      email: (data?['email'] as String?)?.trim().isNotEmpty == true
          ? (data!['email'] as String).trim()
          : email,
      role: tokenRole is String && validRoles.contains(tokenRole)
          ? tokenRole
          : 'participant',
      phone: (data?['phone'] as String?) ?? '',
      createdAt: createdAt is Timestamp
          ? createdAt.toDate().toUtc()
          : DateTime.now().toUtc(),
    );
  }

  String _authMessage(firebase_auth.FirebaseAuthException error) =>
      switch (error.code) {
        'invalid-email' => 'البريد الإلكتروني غير صالح.',
        'user-disabled' => 'تم تعطيل هذا الحساب.',
        'user-not-found' ||
        'wrong-password' ||
        'invalid-credential' => 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
        'email-already-in-use' => 'البريد الإلكتروني مستخدم في حساب سحابي آخر.',
        'weak-password' => 'كلمة المرور ضعيفة؛ استخدم 8 أحرف على الأقل.',
        'network-request-failed' => 'تعذر الاتصال بالخدمات السحابية.',
        _ =>
          error.message?.isNotEmpty == true
              ? error.message!
              : 'تعذر إكمال المصادقة السحابية.',
      };
}

extension on String {
  String get toLowerEmail => trim().toLowerCase();
}
