import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;

import '../../domain/entities/user.dart' as app_user;
import '../../domain/repositories/cloud_auth_repository.dart';

final class FirebaseAuthRepository implements CloudAuthRepository {
  FirebaseAuthRepository({
    required firebase_auth.FirebaseAuth auth,
    required FirebaseFirestore firestore,
  }) : _auth = auth,
       _firestore = firestore;

  final firebase_auth.FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final Map<String, Future<app_user.User>> _profileLoads = {};
  final Map<String, _PendingRegistration> _pendingRegistrations = {};

  @override
  Stream<app_user.User?> watchAuthState() => _auth.authStateChanges().asyncMap(
    (account) => account == null ? null : _loadProfile(account),
  );

  @override
  Future<app_user.User> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim().toLowerCase(),
        password: password,
      );
      final account = credential.user;
      if (account == null) {
        throw StateError('تعذر استعادة حساب Firebase بعد تسجيل الدخول.');
      }
      return await _loadProfile(account);
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw StateError(_authErrorMessage(error.code));
    } on FirebaseException catch (error) {
      throw StateError(_firestoreErrorMessage(error));
    }
  }

  @override
  Future<app_user.User> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String requestedRole,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final registration = _PendingRegistration(
      name: name.trim(),
      phone: phone.trim(),
      requestedRole: requestedRole == 'organizer' ? 'organizer' : null,
    );
    _pendingRegistrations[normalizedEmail] = registration;

    try {
      final currentAccount = _auth.currentUser;
      if (currentAccount != null &&
          currentAccount.email?.trim().toLowerCase() == normalizedEmail) {
        final user = await _loadProfile(currentAccount);
        if (identical(_pendingRegistrations[normalizedEmail], registration)) {
          _pendingRegistrations.remove(normalizedEmail);
        }
        return user;
      }

      final credential = await _auth.createUserWithEmailAndPassword(
        email: normalizedEmail,
        password: password,
      );
      final account = credential.user;
      if (account == null) {
        throw StateError('تعذر استعادة حساب Firebase بعد إنشاء الحساب.');
      }
      final user = await _loadProfile(account);
      if (identical(_pendingRegistrations[normalizedEmail], registration)) {
        _pendingRegistrations.remove(normalizedEmail);
      }
      return user;
    } on firebase_auth.FirebaseAuthException catch (error) {
      if (identical(_pendingRegistrations[normalizedEmail], registration)) {
        _pendingRegistrations.remove(normalizedEmail);
      }
      throw StateError(_authErrorMessage(error.code));
    } on FirebaseException catch (error) {
      throw StateError(_firestoreErrorMessage(error));
    }
  }

  Future<app_user.User> _loadProfile(firebase_auth.User account) {
    final existing = _profileLoads[account.uid];
    if (existing != null) return existing;

    final pending = _loadProfileOnce(account);
    _profileLoads[account.uid] = pending;
    return pending.whenComplete(() {
      if (identical(_profileLoads[account.uid], pending)) {
        _profileLoads.remove(account.uid);
      }
    });
  }

  Future<app_user.User> _loadProfileOnce(firebase_auth.User account) async {
    try {
      final document = _firestore.collection('users').doc(account.uid);
      final snapshot = await document.get();
      final data = snapshot.data();
      if (snapshot.exists && data != null) {
        return _toUser(account, data);
      }

      final email = (account.email ?? '').trim().toLowerCase();
      final pending = _pendingRegistrations[email];
      final profile = <String, Object?>{
        'uid': account.uid,
        'name': pending?.name ?? _fallbackName(account),
        'email': email,
        'phone': pending?.phone ?? '',
        'role': 'participant',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (pending?.requestedRole == 'organizer') {
        profile['requestedRole'] = 'organizer';
      }
      await document.set(profile);
      return _toUser(account, profile);
    } on FirebaseException catch (error) {
      throw StateError(_firestoreErrorMessage(error));
    }
  }

  app_user.User _toUser(firebase_auth.User account, Map<String, dynamic> data) {
    final storedRole = data['role'];
    final role =
        storedRole is String &&
            const {'participant', 'organizer', 'admin'}.contains(storedRole)
        ? storedRole
        : 'participant';
    final createdAt = data['createdAt'];
    final createdAtValue = switch (createdAt) {
      Timestamp value => value.toDate().toUtc(),
      DateTime value => value.toUtc(),
      _ => account.metadata.creationTime?.toUtc() ?? DateTime.now().toUtc(),
    };

    final storedName = data['name'];
    final storedEmail = data['email'];
    final storedPhone = data['phone'];
    return app_user.User(
      id: account.uid,
      name: storedName is String && storedName.trim().isNotEmpty
          ? storedName.trim()
          : _fallbackName(account),
      email: storedEmail is String && storedEmail.isNotEmpty
          ? storedEmail
          : (account.email ?? ''),
      phone: storedPhone is String ? storedPhone : '',
      role: role,
      createdAt: createdAtValue,
    );
  }

  String _fallbackName(firebase_auth.User account) {
    final displayName = account.displayName?.trim();
    if (displayName != null && displayName.isNotEmpty) return displayName;
    final email = account.email ?? '';
    final separator = email.indexOf('@');
    return separator > 0 ? email.substring(0, separator) : 'مستخدم';
  }

  @override
  Future<void> sendPasswordResetEmail(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim().toLowerCase());
    } on firebase_auth.FirebaseAuthException catch (error) {
      throw StateError(_authErrorMessage(error.code));
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();

  String _authErrorMessage(String code) => switch (code) {
    'invalid-email' => 'صيغة البريد الإلكتروني غير صحيحة.',
    'email-already-in-use' => 'يوجد حساب مسجل بهذا البريد الإلكتروني.',
    'weak-password' => 'كلمة المرور ضعيفة؛ استخدم ثمانية أحرف على الأقل.',
    'invalid-credential' ||
    'user-not-found' ||
    'wrong-password' => 'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
    'user-disabled' => 'تم تعطيل هذا الحساب. تواصل مع مسؤول المنصة.',
    'operation-not-allowed' =>
      'تسجيل البريد وكلمة المرور غير مفعّل في Firebase.',
    'too-many-requests' => 'محاولات كثيرة؛ انتظر قليلاً ثم أعد المحاولة.',
    'network-request-failed' =>
      'تعذر الاتصال بالإنترنت. تحقق من الاتصال وحاول مجدداً.',
    _ => 'تعذر إتمام المصادقة الآن. تحقق من البيانات والاتصال ثم أعد المحاولة.',
  };

  String _firestoreErrorMessage(FirebaseException error) =>
      switch (error.code) {
        'permission-denied' =>
          'تعذر الوصول إلى ملف الحساب في Firestore. تحقق من نشر قواعد الأمان.',
        'unavailable' || 'network-request-failed' => 'تعذر الاتصال بقاعدة البيانات السحابية. تحقق من الإنترنت ثم أعد المحاولة.',
        _ => 'تعذر تحميل ملف الحساب السحابي (${error.code}).',
      };
}

final class _PendingRegistration {
  const _PendingRegistration({
    required this.name,
    required this.phone,
    required this.requestedRole,
  });

  final String name;
  final String phone;
  final String? requestedRole;
}
