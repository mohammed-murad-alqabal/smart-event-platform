import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/cloud/cloud_auth_service.dart';
import '../core/cloud/cloud_callable_service.dart';
import '../core/cloud/cloud_feature_flags.dart';
import '../core/cloud/cloud_sync_service.dart';
import '../core/database/database_constants.dart';
import '../core/notifications/local_notification_service.dart';
import '../core/notifications/notification_plan.dart';
import '../core/notifications/notification_preferences.dart';
import '../core/security/password_hasher.dart';
import '../core/security/secure_session.dart';
import '../core/settings/app_preferences.dart';
import '../features/admin/domain/admin_management_service.dart';
import '../features/auth/domain/entities/user.dart';
import '../features/contacts/data/models/business_contact_model.dart';
import '../features/events/domain/entities/event.dart';
import '../features/program/domain/entities/room.dart';
import '../features/program/domain/entities/session.dart';
import '../features/program/domain/entities/speaker.dart';
import '../features/program/data/repositories/session_attachment_repository_impl.dart';
import '../features/program/data/services/session_attachment_file_store.dart';
import '../features/program/data/services/session_attachment_picker.dart';
import '../features/program/domain/entities/session_attachment.dart';
import '../features/program/domain/repositories/session_attachment_repository.dart';
import '../features/organizer/domain/organizer_management_service.dart';
import '../features/organizer/domain/organizer_report_service.dart';
import '../features/reports/domain/entities/local_report.dart';
import '../features/ratings/domain/session_rating_failure.dart';
import '../features/tickets/data/models/ticket_model.dart';
import 'app_models.dart';
import 'local_app_data.dart';

final secureSessionProvider = Provider<SecureSession>(
  (ref) => const FlutterSecureSession(),
);

final appNowProvider = Provider<DateTime>((ref) => DateTime.now().toUtc());

final appPreferencesStoreProvider = Provider<AppPreferencesStore>(
  (ref) => const AppPreferencesStore(),
);

class AppPreferencesController extends AsyncNotifier<AppPreferences> {
  @override
  Future<AppPreferences> build() =>
      ref.read(appPreferencesStoreProvider).read();

  Future<void> savePreferences(AppPreferences value) async {
    await ref.read(appPreferencesStoreProvider).save(value);
    state = AsyncData(value);
  }

  Future<void> markSyncCompleted() async {
    final current = await future;
    await savePreferences(current.copyWith(lastSyncAt: DateTime.now().toUtc()));
  }
}

final appPreferencesProvider =
    AsyncNotifierProvider<AppPreferencesController, AppPreferences>(
      AppPreferencesController.new,
    );

Future<bool> appSyncEnabled(Ref ref) async {
  if (!CloudFeatureFlags.syncEnabled) return false;
  return (await ref.read(appPreferencesProvider.future)).syncEnabled;
}

final localNotificationServiceProvider = Provider<LocalNotificationService>(
  (ref) => LocalNotificationService.instance,
);

final notificationPreferencesProvider = Provider<NotificationPreferences>(
  (ref) => const NotificationPreferences(),
);

class NotificationPreferencesController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() =>
      ref.read(notificationPreferencesProvider).readEnabled();

  Future<void> setEnabled(bool enabled) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(notificationPreferencesProvider).saveEnabled(enabled);
      if (enabled) {
        await _rescheduleForCurrentUser();
      } else {
        await ref.read(localNotificationServiceProvider).cancelAll();
      }
      return enabled;
    });
  }

  Future<void> _rescheduleForCurrentUser() async {
    final user = await ref.read(currentUserProvider.future);
    if (user == null) return;
    final data = await ref.read(localAppDataProvider.future);
    final tickets = await data.currentTickets(user.id);
    final service = ref.read(localNotificationServiceProvider);
    for (final ticket in tickets.where((ticket) => ticket.status == 'issued')) {
      final event = await data.eventForTicket(ticket);
      if (event == null) continue;
      final sessions = await data.sessions.listByEvent(event.id);
      await service.schedule(
        NotificationPlan.forEvent(event: event, sessions: sessions),
      );
    }
  }
}

final notificationsEnabledProvider =
    AsyncNotifierProvider<NotificationPreferencesController, bool>(
      NotificationPreferencesController.new,
    );

final localAppDataProvider = FutureProvider<LocalAppData>((ref) async {
  final localSessionUid = await ref.read(secureSessionProvider).readUserId();
  final data = await LocalAppData.open(
    scopeUid: localSessionUid,
    seedDemo: localSessionUid?.startsWith('guest-') == true,
  );
  ref.onDispose(() {
    data.database.close();
  });
  return data;
});

final firstAdminSetupRequiredProvider = FutureProvider<bool>((ref) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.adminManagement.isFirstAdminSetupRequired();
});

final sessionAttachmentRepositoryProvider =
    FutureProvider<SessionAttachmentRepository>((ref) async {
      final data = await ref.watch(localAppDataProvider.future);
      return SessionAttachmentRepositoryImpl(
        database: data.database,
        picker: const FilePickerSessionAttachmentPicker(),
        fileStore: LocalSessionAttachmentFileStore(scopeId: 'device'),
      );
    });

final sessionAttachmentsProvider =
    FutureProvider.family<List<SessionAttachment>, String>((
      ref,
      sessionId,
    ) async {
      final repository = await ref.watch(
        sessionAttachmentRepositoryProvider.future,
      );
      return repository.listForSession(sessionId);
    });

final passwordHasherProvider = Provider<PasswordHasher>(
  (ref) => const PasswordHasher(),
);

final cloudAuthServiceProvider = Provider<CloudAuthService>(
  (ref) => const CloudAuthService(),
);

final currentUserProvider = FutureProvider<User?>((ref) async {
  final userId = await ref.watch(secureSessionProvider).readUserId();
  if (userId == null) return null;
  final data = await ref.watch(localAppDataProvider.future);
  final user = await data.findUserById(userId);
  if (user != null && await appSyncEnabled(ref)) {
    unawaited(_syncUserInBackground(data, user));
  }
  return user;
});

Future<void> _syncUserInBackground(LocalAppData data, User user) async {
  try {
    await CloudSyncService(data.database).syncAll(user: user);
  } on FirebaseException catch (error, stackTrace) {
    debugPrint('Cloud sync deferred until connectivity is available: $error');
    debugPrintStack(stackTrace: stackTrace);
  }
}

class AuthController extends AsyncNotifier<User?> {
  @override
  Future<User?> build() => ref.watch(currentUserProvider.future);

  Future<User> signIn({required String email, required String password}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final data = await ref.read(localAppDataProvider.future);
      if (CloudFeatureFlags.enabled) {
        try {
          final cloudUser = await ref
              .read(cloudAuthServiceProvider)
              .signIn(email: email, password: password);
          await _saveCloudUser(data, cloudUser, password);
          if (await appSyncEnabled(ref)) {
            await CloudSyncService(data.database).syncAll(user: cloudUser);
          }
          await ref.read(secureSessionProvider).saveUserId(cloudUser.id);
          ref.invalidate(localAppDataProvider);
          ref.invalidate(currentUserProvider);
          return cloudUser;
        } on CloudAuthFailure catch (cloudError) {
          if (!cloudError.allowLocalFallback) {
            throw StateError(cloudError.message);
          }
          final networkMessage = cloudError.message;
          final localUser = await data.auth.findByEmail(email);
          if (localUser == null) throw StateError(networkMessage);
          final credential = await data.auth.findCredentialByUserId(
            localUser.id,
          );
          if (credential == null) throw StateError(networkMessage);
          final valid = await ref
              .read(passwordHasherProvider)
              .verify(
                salt: credential.salt,
                password: password,
                expectedHash: credential.passwordHash,
              );
          if (!valid) throw StateError(networkMessage);
          await ref.read(secureSessionProvider).saveUserId(localUser.id);
          ref.invalidate(localAppDataProvider);
          ref.invalidate(currentUserProvider);
          return localUser;
        }
      }
      final user = await data.auth.findByEmail(email);
      if (user == null)
        throw StateError('البريد الإلكتروني أو كلمة المرور غير صحيحة.');
      final credential = await data.auth.findCredentialByUserId(user.id);
      if (credential == null) {
        throw StateError(
          'هذا ملف حساب محلي قديم بلا كلمة مرور على الجهاز. لا يمكن إثبات ملكيته بالبريد وحده، ولا يوفر التطبيق استعادة آمنة تلقائية. بياناته محفوظة دون تعديل؛ يلزم تحقق موثق من مالك الجهاز قبل أي إجراء يدوي.',
        );
      }
      final valid = await ref
          .read(passwordHasherProvider)
          .verify(
            password: password,
            salt: credential.salt,
            expectedHash: credential.passwordHash,
          );
      if (!valid)
        throw StateError('البريد الإلكتروني أو كلمة المرور غير صحيحة.');
      await ref.read(secureSessionProvider).saveUserId(user.id);
      ref.invalidate(localAppDataProvider);
      ref.invalidate(currentUserProvider);
      return user;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر إنشاء جلسة الحساب المحلية.');
    return user;
  }

  Future<void> _saveCloudUser(
    LocalAppData data,
    User cloudUser,
    String password,
  ) async {
    final localUser = await data.auth.findByEmail(cloudUser.email);
    if (localUser == null || localUser.id == cloudUser.id) {
      await data.auth.saveUser(cloudUser);
      return;
    }

    final credential = await data.auth.findCredentialByUserId(localUser.id);
    if (credential != null) {
      final passwordMatches = await ref
          .read(passwordHasherProvider)
          .verify(
            salt: credential.salt,
            password: password,
            expectedHash: credential.passwordHash,
          );
      if (!passwordMatches) {
        throw StateError(
          'يوجد حساب محلي بهذا البريد وكلمة مروره مختلفة؛ لم تُدمج بياناته.',
        );
      }
    }
    await data.auth.migrateLocalIdentityToCloud(
      localUserId: localUser.id,
      cloudUser: cloudUser,
    );
  }

  Future<User> createFirstAdmin({
    required String name,
    required String email,
    required String phone,
    required String password,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (name.trim().isEmpty || email.trim().isEmpty || password.length < 8) {
        throw StateError('أدخل الاسم والبريد وكلمة مرور من 8 أحرف على الأقل.');
      }
      final data = await ref.read(localAppDataProvider.future);
      final digest = await ref.read(passwordHasherProvider).hash(password);
      final now = DateTime.now().toUtc();
      final user = User(
        id: _newLocalUserId(),
        name: name.trim(),
        email: email.trim().toLowerCase(),
        phone: phone.trim(),
        role: AppRole.admin.storageValue,
        createdAt: now,
      );
      final admin = await data.adminManagement.createFirstAdmin(
        user: user,
        salt: digest.salt,
        passwordHash: digest.hash,
      );
      await ref.read(secureSessionProvider).saveUserId(admin.id);
      ref.invalidate(firstAdminSetupRequiredProvider);
      ref.invalidate(localAppDataProvider);
      ref.invalidate(currentUserProvider);
      return admin;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر إنشاء جلسة المدير المحلي.');
    return user;
  }

  Future<User> register({
    required String name,
    required String email,
    required String phone,
    required String password,
    required AppRole role,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (role != AppRole.participant) {
        throw StateError(
          'يُنشئ التسجيل العام حساب مشارك فقط؛ يحدد المدير أدوار المستخدمين.',
        );
      }
      final data = await ref.read(localAppDataProvider.future);
      final normalizedEmail = email.trim().toLowerCase();
      if (CloudFeatureFlags.enabled) {
        try {
          final cloudUser = await ref
              .read(cloudAuthServiceProvider)
              .register(name: name, email: normalizedEmail, password: password);
          final user = User(
            id: cloudUser.id,
            name: name.trim(),
            email: normalizedEmail,
            role: 'participant',
            phone: phone.trim(),
            createdAt: cloudUser.createdAt,
          );
          await data.auth.saveUser(user);
          if (await appSyncEnabled(ref)) {
            await CloudSyncService(data.database).syncAll(user: user);
          }
          await ref.read(secureSessionProvider).saveUserId(user.id);
          ref.invalidate(localAppDataProvider);
          ref.invalidate(currentUserProvider);
          return user;
        } on CloudAuthFailure {
          // Preserve local registration if Firebase is unavailable.
        }
      }
      final existing = await data.auth.findByEmail(normalizedEmail);
      if (existing != null) {
        final credential = await data.auth.findCredentialByUserId(existing.id);
        if (credential == null) {
          throw StateError(
            'هذا البريد مرتبط بملف حساب قديم بلا كلمة مرور محلية. لا يمكن ربطه تلقائياً؛ بيانات الحساب محفوظة ولم تتغير.',
          );
        }
        throw StateError('يوجد حساب محلي بهذا البريد الإلكتروني بالفعل.');
      }
      final digest = await ref.read(passwordHasherProvider).hash(password);
      final now = DateTime.now().toUtc();
      final user = User(
        id: _newLocalUserId(),
        name: name.trim(),
        email: normalizedEmail,
        role: role.storageValue,
        phone: phone.trim(),
        createdAt: now,
      );
      await data.auth.registerWithPassword(
        user: user,
        salt: digest.salt,
        passwordHash: digest.hash,
      );
      await ref.read(secureSessionProvider).saveUserId(user.id);
      ref.invalidate(localAppDataProvider);
      ref.invalidate(currentUserProvider);
      return user;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر إنشاء الحساب المحلي.');
    return user;
  }

  Future<User> signInAsGuest() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final data = await ref.read(localAppDataProvider.future);
      final now = DateTime.now().toUtc();
      final id = _newLocalUserId(prefix: 'guest');
      final user = User(
        id: id,
        name: 'زائر',
        email: '$id@local.invalid',
        role: AppRole.participant.storageValue,
        createdAt: now,
      );
      await data.auth.saveUser(user);
      await ref.read(secureSessionProvider).saveUserId(user.id);
      ref.invalidate(localAppDataProvider);
      ref.invalidate(currentUserProvider);
      return user;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر بدء جلسة الزائر المحلية.');
    return user;
  }

  Future<void> sendPasswordReset(String email) async {
    if (!CloudFeatureFlags.enabled) {
      throw StateError(
        'لا يرسل التطبيق بريداً ولا يوفر إعادة تعيين تلقائية للحساب المحلي.',
      );
    }
    await ref.read(cloudAuthServiceProvider).sendPasswordReset(email);
  }

  Future<void> signOut() async {
    if (CloudFeatureFlags.enabled) {
      await ref.read(cloudAuthServiceProvider).signOut();
    }
    await ref.read(secureSessionProvider).clear();
    ref.invalidate(localAppDataProvider);
    ref.invalidate(currentUserProvider);
    state = const AsyncData(null);
  }
}

String _newLocalUserId({String prefix = 'local'}) {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  final suffix = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '$prefix-$suffix';
}

final authControllerProvider = AsyncNotifierProvider<AuthController, User?>(
  AuthController.new,
);

Future<User> requireCurrentUser(Ref ref) async {
  final user = await ref.watch(currentUserProvider.future);
  if (user == null) throw StateError('يجب تسجيل الدخول أولاً.');
  return user;
}

final eventsProvider = FutureProvider<List<Event>>((ref) async {
  final user = await ref.watch(currentUserProvider.future);
  if (user == null) return const [];
  final data = await ref.watch(localAppDataProvider.future);
  final events = await data.listEvents();
  if (user.role == AppRole.admin.storageValue) return events;
  if (user.role == AppRole.organizer.storageValue) {
    return events.where((event) => event.organizerId == user.id).toList();
  }
  if (user.role == AppRole.participant.storageValue) {
    return events.where((event) => event.isPublished).toList();
  }
  return const [];
});

final contactsProvider = FutureProvider<List<BusinessContactModel>>((
  ref,
) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.contacts.listForOwner(user.id);
});

final organizerEventsProvider = FutureProvider<List<Event>>((ref) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.organizerManagement.listEvents(user);
});

final organizerSessionsProvider = FutureProvider.family<List<Session>, String>((
  ref,
  eventId,
) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.organizerManagement.listSessions(actor: user, eventId: eventId);
});

final organizerRoomsProvider = FutureProvider.family<List<Room>, String>((
  ref,
  eventId,
) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.organizerManagement.listRooms(actor: user, eventId: eventId);
});

final organizerSpeakersProvider = FutureProvider.family<List<Speaker>, String>((
  ref,
  eventId,
) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.organizerManagement.listSpeakers(actor: user, eventId: eventId);
});

final organizerAttendeesProvider =
    FutureProvider.family<List<OrganizerAttendee>, String?>((
      ref,
      eventId,
    ) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      return data.organizerManagement.listAttendees(
        actor: user,
        eventId: eventId,
      );
    });

final organizerEventReportProvider =
    FutureProvider.family<OrganizerEventReport, OrganizerReportFilter>((
      ref,
      filter,
    ) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      return data.organizerReports.eventReport(
        actor: user,
        eventId: filter.eventId,
        from: filter.from,
        to: filter.to,
        ticketStatus: filter.ticketStatus,
      );
    });

final class OrganizerEventSummary {
  const OrganizerEventSummary({
    required this.eventId,
    required this.capacity,
    required this.registeredCount,
    required this.remainingCapacity,
  });

  final String eventId;
  final int capacity;
  final int registeredCount;
  final int remainingCapacity;
}

final organizerPublicEventSummaryProvider =
    FutureProvider.family<OrganizerEventSummary, String>((ref, eventId) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      final event = await data.events.findById(eventId);
      if (event == null ||
          (user.role != AppRole.admin.storageValue &&
              event.organizerId != user.id)) {
        throw StateError('الفعالية غير متاحة ضمن حساب المنظم الحالي.');
      }
      final registeredCount = await data.activeRegistrationCount(eventId);
      return OrganizerEventSummary(
        eventId: eventId,
        capacity: event.capacity,
        registeredCount: registeredCount,
        remainingCapacity: (event.capacity - registeredCount).clamp(
          0,
          event.capacity,
        ),
      );
    });

final organizerOperationalSummaryProvider =
    FutureProvider<OrganizerOperationalSummary>((ref) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      final summary = await data.organizerReports.operationalSummary(
        actor: user,
      );
      if (await ref.read(notificationsEnabledProvider.future)) {
        await ref
            .read(localNotificationServiceProvider)
            .schedule(NotificationPlan.forOrganizer(summary: summary));
      }
      return summary;
    });

final organizerAttendanceLogProvider =
    FutureProvider.family<List<OrganizerAttendanceRecord>, String>((
      ref,
      eventId,
    ) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      return data.organizerManagement.listAttendanceLog(
        actor: user,
        eventId: eventId,
      );
    });

class OrganizerEventController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> save(Event event, {required bool update}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      if (event.isPublished && event.status != 'active') {
        throw StateError('فعّل الفعالية قبل إتاحتها للمشاركين على هذا الجهاز.');
      }
      final previous = await data.events.findById(event.id);
      final localEvent = event.copyWith(
        isPublished: event.isPublished,
        registeredCount: previous?.registeredCount ?? 0,
      );
      if (update) {
        await data.organizerManagement.updateEvent(
          actor: user,
          event: localEvent,
        );
      } else {
        await data.organizerManagement.createEvent(
          actor: user,
          event: localEvent,
        );
      }
      if (await appSyncEnabled(ref)) {
        try {
          await CloudSyncService(data.database)
              .pushOrganizerEvent(user: user, event: localEvent);
        } on FirebaseException {
          // The local CRUD remains authoritative when cloud sync is unavailable.
        }
      }
      ref.invalidate(organizerEventsProvider);
      ref.invalidate(organizerOperationalSummaryProvider);
      ref.invalidate(organizerEventReportProvider);
      ref.invalidate(eventsProvider);
      ref.invalidate(eventProvider(event.id));
    });
  }

  Future<void> delete(String eventId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      await data.organizerManagement.deleteEvent(actor: user, eventId: eventId);
      if (await appSyncEnabled(ref)) {
        try {
          await CloudSyncService(data.database)
              .deleteOrganizerEvent(user: user, eventId: eventId);
        } on FirebaseException {
          // Cloud deletion is retried only by an explicit future sync.
        }
      }
      try {
        final attachments = await ref.read(
          sessionAttachmentRepositoryProvider.future,
        );
        await attachments.reconcileOrphanFiles();
      } on Object {
        // The SQLite delete cascades metadata; later listing retries file cleanup.
      }
      ref.invalidate(organizerEventsProvider);
      ref.invalidate(organizerOperationalSummaryProvider);
      ref.invalidate(organizerEventReportProvider);
      ref.invalidate(eventProvider(eventId));
      ref.invalidate(eventsProvider);
    });
  }
}

final organizerEventControllerProvider =
    AsyncNotifierProvider<OrganizerEventController, void>(
      OrganizerEventController.new,
    );

class OrganizerSessionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> save(Session session, {required bool update}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      if (update) {
        await data.organizerManagement.updateSession(
          actor: user,
          session: session,
        );
      } else {
        await data.organizerManagement.createSession(
          actor: user,
          session: session,
        );
      }
      if (await appSyncEnabled(ref)) {
        try {
          await CloudSyncService(data.database)
              .pushOrganizerSession(user: user, session: session);
        } on FirebaseException {
          // The local CRUD remains authoritative when cloud sync is unavailable.
        }
      }
      ref.invalidate(organizerSessionsProvider(session.eventId));
      ref.invalidate(organizerEventReportProvider);
    });
  }

  Future<void> delete({
    required String eventId,
    required String sessionId,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      await data.organizerManagement.deleteSession(
        actor: user,
        sessionId: sessionId,
      );
      if (await appSyncEnabled(ref)) {
        try {
          await CloudSyncService(data.database)
              .deleteOrganizerSession(user: user, sessionId: sessionId);
        } on FirebaseException {
          // Cloud deletion is retried only by an explicit future sync.
        }
      }
      try {
        final attachments = await ref.read(
          sessionAttachmentRepositoryProvider.future,
        );
        await attachments.reconcileOrphanFiles();
      } on Object {
        // The next attachment list retries cleanup without undoing session deletion.
      }
      ref.invalidate(organizerSessionsProvider(eventId));
      ref.invalidate(organizerEventReportProvider);
    });
  }
}

final organizerSessionControllerProvider =
    AsyncNotifierProvider<OrganizerSessionController, void>(
      OrganizerSessionController.new,
    );

final eventProvider = FutureProvider.family<Event?, String>((
  ref,
  eventId,
) async {
  final data = await ref.watch(localAppDataProvider.future);
  final event = await data.events.findById(eventId);
  if (event == null) return null;
  final user = await ref.watch(currentUserProvider.future);
  if (user == null) return null;
  if (user.role == AppRole.admin.storageValue) return event;
  if (user.role == AppRole.organizer.storageValue) {
    return event.organizerId == user.id ? event : null;
  }
  if (user.role == AppRole.participant.storageValue) {
    return event.isPublished ? event : null;
  }
  return null;
});

final eventRegistrationCountProvider = FutureProvider.family<int, String>((
  ref,
  eventId,
) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.activeRegistrationCount(eventId);
});

final sessionsProvider = FutureProvider.family<List<Session>, String>((
  ref,
  eventId,
) async {
  final data = await ref.watch(localAppDataProvider.future);
  final event = await data.events.findById(eventId);
  if (event == null || !event.isPublished) return const [];
  final user = await ref.watch(currentUserProvider.future);
  if (user == null || user.role != AppRole.participant.storageValue) {
    return const [];
  }
  return data.listSessions(eventId);
});

final participantSessionDetailProvider =
    FutureProvider.family<Session?, String>((ref, sessionId) async {
      final user = await ref.watch(currentUserProvider.future);
      if (user == null || user.role != AppRole.participant.storageValue) {
        return null;
      }
      final data = await ref.watch(localAppDataProvider.future);
      final session = await data.sessions.findById(sessionId);
      if (session == null) return null;
      final event = await data.events.findById(session.eventId);
      if (event == null || !event.isPublished) return null;
      return session;
    });

final sessionRatingStatusProvider =
    FutureProvider.family<SessionRatingStatus, String>((ref, sessionId) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      return data.sessionRatingStatus(userId: user.id, sessionId: sessionId);
    });

final recommendationsProvider = FutureProvider<List<Session>>((ref) async {
  final user = await requireCurrentUser(ref);
  if (user.role != AppRole.participant.storageValue) return const [];
  final data = await ref.watch(localAppDataProvider.future);
  return data.recommendationsForUser(user.id);
});

final class SavedSessionListItem {
  const SavedSessionListItem({required this.session, required this.event});

  final Session session;
  final Event? event;
}

final savedSessionsProvider = FutureProvider<List<SavedSessionListItem>>((
  ref,
) async {
  final user = await requireCurrentUser(ref);
  if (user.role != AppRole.participant.storageValue) return const [];
  final data = await ref.watch(localAppDataProvider.future);
  final saved = await data.savedSessions.listForUser(user.id);
  final items = <SavedSessionListItem>[];
  for (final savedSession in saved) {
    final session = await data.sessions.findById(savedSession.sessionId);
    if (session == null) continue;
    final event = await data.events.findById(session.eventId);
    if (event == null || !event.isPublished) continue;
    items.add(SavedSessionListItem(session: session, event: event));
  }
  return items;
});

final currentTicketProvider = FutureProvider<TicketModel?>((ref) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.currentTicket(user.id);
});

final currentTicketsProvider = FutureProvider<List<TicketModel>>((ref) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.currentTickets(user.id);
});

final participantAttendanceProvider =
    FutureProvider<List<ParticipantAttendanceRecord>>((ref) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      return data.currentAttendance(user.id);
    });

final ticketEventProvider = FutureProvider.family<Event?, TicketModel>((
  ref,
  ticket,
) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.eventForTicket(ticket);
});

class RegistrationController extends FamilyAsyncNotifier<TicketModel?, String> {
  late String _eventId;

  @override
  Future<TicketModel?> build(String eventId) async {
    _eventId = eventId;
    final user = await requireCurrentUser(ref);
    final data = await ref.watch(localAppDataProvider.future);
    final registration = await data.registrations.findForUser(eventId, user.id);
    final ticket = registration == null
        ? null
        : await data.tickets.findByRegistration(registration.id);
    return ticket;
  }

  Future<void> register() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      final event = await data.events.findById(_eventId);
      if (event == null) throw StateError('الفعالية غير متوفرة محلياً.');
      final ticket = await data.registerForEvent(
        eventId: _eventId,
        userId: user.id,
      );
      if (await appSyncEnabled(ref)) {
        try {
          final callable = const CloudCallableService();
          if (callable.available) {
            final cloudResult = await callable.registerForEvent(
              eventId: _eventId,
            );
            final qrValue = cloudResult['qrValue'] as String?;
            if (qrValue != null && qrValue.isNotEmpty) {
              await data.database.update(
                DatabaseConstants.tickets,
                {'qr_nonce': qrValue},
                where: 'id = ?',
                whereArgs: [ticket.id],
              );
            }
          }
          await CloudSyncService(data.database).syncAll(user: user);
        } on FirebaseException {
          // Registration remains valid locally if cloud is unavailable.
        }
      }
      final notificationsEnabled = await ref.read(
        notificationsEnabledProvider.future,
      );
      if (notificationsEnabled) {
        final event = await data.events.findById(_eventId);
        if (event != null) {
          final sessions = await data.sessions.listByEvent(_eventId);
          await ref
              .read(localNotificationServiceProvider)
              .schedule(
                NotificationPlan.forEvent(event: event, sessions: sessions),
              );
        }
      }
      ref.invalidate(eventRegistrationCountProvider(_eventId));
      ref.invalidate(currentTicketProvider);
      ref.invalidate(currentTicketsProvider);
      ref.invalidate(registrationControllerProvider(_eventId));
      return ticket;
    });
  }

  Future<void> cancel() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      await data.cancelRegistration(eventId: _eventId, userId: user.id);
      final sessions = await data.sessions.listByEvent(_eventId);
      await ref
          .read(localNotificationServiceProvider)
          .cancelForEvent(NotificationPlan.idsForEvent(_eventId, sessions));
      if (await appSyncEnabled(ref)) {
        try {
          final callable = const CloudCallableService();
          if (callable.available) {
            await callable.cancelEventRegistration(eventId: _eventId);
          }
          await CloudSyncService(data.database).syncAll(user: user);
        } on FirebaseException {
          // Cancellation remains valid locally if cloud is unavailable.
        }
      }
      ref.invalidate(eventRegistrationCountProvider(_eventId));
      ref.invalidate(currentTicketProvider);
      ref.invalidate(currentTicketsProvider);
      ref.invalidate(registrationControllerProvider(_eventId));
      return null;
    });
  }
}

final registrationControllerProvider =
    AsyncNotifierProviderFamily<RegistrationController, TicketModel?, String>(
      RegistrationController.new,
    );

class SavedSessionController extends FamilyAsyncNotifier<bool, String> {
  late String _sessionId;

  @override
  Future<bool> build(String sessionId) async {
    _sessionId = sessionId;
    final user = await requireCurrentUser(ref);
    final data = await ref.watch(localAppDataProvider.future);
    return data.isSessionSavedForUser(userId: user.id, sessionId: sessionId);
  }

  Future<void> toggle() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      final isSaved = await data.isSessionSavedForUser(
        userId: user.id,
        sessionId: _sessionId,
      );
      if (isSaved) {
        await data.removeSavedSessionForUser(
          userId: user.id,
          sessionId: _sessionId,
        );
      } else {
        await data.saveSessionForUser(userId: user.id, sessionId: _sessionId);
      }
      ref.invalidate(recommendationsProvider);
      ref.invalidate(savedSessionsProvider);
      return !isSaved;
    });
  }

  Future<void> remove() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      await data.removeSavedSessionForUser(
        userId: user.id,
        sessionId: _sessionId,
      );
      ref.invalidate(recommendationsProvider);
      ref.invalidate(savedSessionsProvider);
      return false;
    });
  }
}

final savedSessionControllerProvider =
    AsyncNotifierProviderFamily<SavedSessionController, bool, String>(
      SavedSessionController.new,
    );

class RateSessionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> rate({required String sessionId, required int stars}) async {
    state = const AsyncLoading();
    try {
      final user = await requireCurrentUser(ref);
      if (user.role != 'participant') {
        throw const SessionRatingFailure('التقييم متاح للمشاركين فقط.');
      }
      final data = await ref.read(localAppDataProvider.future);
      await data.rateSession(
        userId: user.id,
        sessionId: sessionId,
        stars: stars,
      );
      ref.invalidate(sessionRatingStatusProvider(sessionId));
      ref.invalidate(recommendationsProvider);
      ref.invalidate(localEventReportProvider);
      ref.invalidate(organizerOperationalSummaryProvider);
      ref.invalidate(organizerEventReportProvider);
      state = const AsyncData(null);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
      rethrow;
    }
  }
}

final rateSessionControllerProvider =
    AsyncNotifierProvider<RateSessionController, void>(
      RateSessionController.new,
    );

final adminManagementServiceProvider = Provider<AdminManagementService>((ref) {
  final data = ref.watch(localAppDataProvider).requireValue;
  return data.adminManagement;
});

final adminUsersProvider = StreamProvider<List<User>>((ref) async* {
  final actor = await requireCurrentUser(ref);
  if (CloudFeatureFlags.enabled) {
    yield* FirebaseFirestore.instance
        .collection('users')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .where((doc) => doc.data()['active'] != false)
              .map(
                (doc) => User(
                  id: doc.id,
                  name: (doc.data()['name'] as String?)?.trim() ?? '',
                  email: (doc.data()['email'] as String?)?.trim() ?? '',
                  phone: (doc.data()['phone'] as String?)?.trim() ?? '',
                  role: (doc.data()['role'] as String?) ?? 'participant',
                  createdAt: doc.data()['createdAt'] is Timestamp
                      ? (doc.data()['createdAt'] as Timestamp).toDate().toUtc()
                      : DateTime.now().toUtc(),
                ),
              )
              .toList(),
        );
    return;
  }
  yield await ref.watch(adminManagementServiceProvider).listUsers(actor: actor);
});

final adminEventsProvider = FutureProvider<List<Event>>((ref) async {
  final actor = await requireCurrentUser(ref);
  return ref.watch(adminManagementServiceProvider).listEvents(actor: actor);
});

class AdminController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> createUser({
    required String name,
    required String email,
    required String phone,
    required String password,
    required String role,
  }) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      if (name.trim().isEmpty || email.trim().isEmpty || password.length < 8) {
        throw StateError('أدخل الاسم والبريد وكلمة مرور من 8 أحرف على الأقل.');
      }
      if (!{'participant', 'organizer', 'admin'}.contains(role)) {
        throw StateError('الدور المحدد غير صالح.');
      }
      final actor = await requireCurrentUser(ref);
      final digest = await ref.read(passwordHasherProvider).hash(password);
      final user = User(
        id: _newLocalUserId(),
        name: name.trim(),
        email: email.trim().toLowerCase(),
        phone: phone.trim(),
        role: role,
        createdAt: DateTime.now().toUtc(),
      );
      await ref
          .read(adminManagementServiceProvider)
          .createUser(
            actor: actor,
            user: user,
            salt: digest.salt,
            passwordHash: digest.hash,
          );
      ref.invalidate(adminUsersProvider);
    });
    _throwIfFailed();
  }

  Future<void> updateUser(User user) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final actor = await requireCurrentUser(ref);
      await ref
          .read(adminManagementServiceProvider)
          .updateUser(actor: actor, user: user);
      ref.invalidate(adminUsersProvider);
    });
    _throwIfFailed();
  }

  Future<void> deleteUser(String userId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final actor = await requireCurrentUser(ref);
      await ref
          .read(adminManagementServiceProvider)
          .deleteUser(actor: actor, userId: userId);
      ref.invalidate(adminUsersProvider);
    });
    _throwIfFailed();
  }

  Future<void> updateEventStatus(String eventId, String status) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final actor = await requireCurrentUser(ref);
      await ref
          .read(adminManagementServiceProvider)
          .updateEventStatus(actor: actor, eventId: eventId, status: status);
      ref.invalidate(adminEventsProvider);
      ref.invalidate(eventsProvider);
    });
    _throwIfFailed();
  }

  Future<void> deleteEvent(String eventId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final actor = await requireCurrentUser(ref);
      await ref
          .read(adminManagementServiceProvider)
          .deleteEvent(actor: actor, eventId: eventId);
      ref.invalidate(adminEventsProvider);
      ref.invalidate(eventsProvider);
    });
    _throwIfFailed();
  }

  void _throwIfFailed() {
    if (state.hasError) throw state.error!;
  }
}

final adminControllerProvider = AsyncNotifierProvider<AdminController, void>(
  AdminController.new,
);

final localReportsServiceProvider = Provider((ref) {
  final data = ref.watch(localAppDataProvider).requireValue;
  return data.localReports;
});

final reportExportServiceProvider = Provider((ref) {
  final data = ref.watch(localAppDataProvider).requireValue;
  return data.reportExport;
});

final ticketPdfServiceProvider = Provider((ref) {
  final data = ref.watch(localAppDataProvider).requireValue;
  return data.ticketPdf;
});

final reportsEventsProvider = FutureProvider((ref) async {
  final actor = await requireCurrentUser(ref);
  return ref.watch(localReportsServiceProvider).accessibleEvents(actor: actor);
});

final localEventReportProvider =
    FutureProvider.family<LocalEventReport, ReportQuery>((ref, query) async {
      final actor = await requireCurrentUser(ref);
      return ref
          .watch(localReportsServiceProvider)
          .eventReport(
            actor: actor,
            eventId: query.eventId,
            filter: query.filter,
          );
    });

final localReportsSummaryProvider =
    FutureProvider.family<LocalReportsSummary, ReportFilter>((
      ref,
      filter,
    ) async {
      final actor = await requireCurrentUser(ref);
      return ref
          .watch(localReportsServiceProvider)
          .summary(actor: actor, filter: filter);
    });

class ReportQuery {
  const ReportQuery({
    required this.eventId,
    this.filter = const ReportFilter(),
  });
  final String eventId;
  final ReportFilter filter;

  @override
  bool operator ==(Object other) =>
      other is ReportQuery &&
      other.eventId == eventId &&
      other.filter == filter;

  @override
  int get hashCode => Object.hash(eventId, filter);
}
