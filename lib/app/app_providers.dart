import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications/local_notification_service.dart';
import '../core/notifications/notification_plan.dart';
import '../core/notifications/notification_preferences.dart';
import '../core/notifications/push_notification_service.dart';
import '../core/security/secure_session.dart';
import '../core/sync/cloud_sync_preferences.dart';
import '../core/sync/firestore_sync_adapter.dart';
import '../core/sync/remote_sync_record.dart';
import '../core/sync/sync_manager.dart';
import '../core/sync/sync_operation.dart';
import '../features/admin/domain/admin_management_service.dart';
import '../features/auth/domain/entities/user.dart';
import '../features/auth/data/repositories/firebase_auth_repository.dart';
import '../features/auth/domain/repositories/cloud_auth_repository.dart';
import '../features/contacts/data/models/business_contact_model.dart';
import '../features/events/domain/entities/event.dart';
import '../features/program/domain/entities/room.dart';
import '../features/program/domain/entities/session.dart';
import '../features/program/domain/entities/speaker.dart';
import '../features/organizer/domain/organizer_management_service.dart';
import '../features/organizer/domain/organizer_report_service.dart';
import '../features/reports/domain/entities/local_report.dart';
import '../features/tickets/data/models/ticket_model.dart';
import 'app_models.dart';
import 'local_app_data.dart';

final secureSessionProvider = Provider<SecureSession>(
  (ref) => const FlutterSecureSession(),
);

final firebaseAuthProvider = Provider<firebase_auth.FirebaseAuth>(
  (ref) => firebase_auth.FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final cloudSyncPreferencesProvider = Provider<CloudSyncPreferences>(
  (ref) => const CloudSyncPreferences(),
);

final cloudSyncEnabledProvider = FutureProvider.family<bool, String>(
  (ref, uid) => ref.watch(cloudSyncPreferencesProvider).readEnabled(uid),
);

final firestoreSyncAdapterProvider = Provider<RemoteSyncAdapter>((ref) {
  // Defer Firebase plugin access until the user explicitly starts a sync.
  return _LazyFirestoreSyncAdapter(
    () => FirestoreRemoteSyncAdapter(
      auth: ref.read(firebaseAuthProvider),
      firestore: ref.read(firestoreProvider),
    ),
  );
});

final class _LazyFirestoreSyncAdapter
    implements RemoteSyncAdapter, RemotePullAdapter {
  const _LazyFirestoreSyncAdapter(this._create);

  final FirestoreRemoteSyncAdapter Function() _create;

  @override
  Future<void> push(SyncOperation operation) => _create().push(operation);

  @override
  Future<RemoteSyncPage> pullPage({
    required String ownerUid,
    String? afterDocumentId,
    int limit = 100,
  }) => _create().pullPage(
    ownerUid: ownerUid,
    afterDocumentId: afterDocumentId,
    limit: limit,
  );
}

final cloudAuthRepositoryProvider = Provider<CloudAuthRepository>((ref) {
  return FirebaseAuthRepository(
    auth: ref.watch(firebaseAuthProvider),
    firestore: ref.watch(firestoreProvider),
  );
});

final cloudAuthStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(cloudAuthRepositoryProvider).watchAuthState();
});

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

final pushNotificationServiceProvider = Provider<PushNotificationService>(
  (ref) => PushNotificationService.instance,
);

class PushNotificationsController extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final preferences = ref.read(notificationPreferencesProvider);
    final enabled = await preferences.readPushEnabled();
    if (!enabled) return false;
    final permitted = await ref
        .read(pushNotificationServiceProvider)
        .hasNotificationPermission();
    if (!permitted) await preferences.savePushEnabled(false);
    return permitted;
  }

  Future<bool> setEnabled(bool enabled) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final preferences = ref.read(notificationPreferencesProvider);
      if (enabled) {
        final granted = await ref
            .read(pushNotificationServiceProvider)
            .enable();
        await preferences.savePushEnabled(granted);
        return granted;
      }

      await preferences.savePushEnabled(false);
      await ref.read(pushNotificationServiceProvider).disable();
      return false;
    });
    if (state.hasError) throw state.error!;
    return state.requireValue;
  }
}

final pushNotificationsEnabledProvider =
    AsyncNotifierProvider<PushNotificationsController, bool>(
      PushNotificationsController.new,
    );

final localAppDataProvider = FutureProvider<LocalAppData>((ref) async {
  // Watch auth state so an account switch recreates the repository against a
  // different SQLite file. Prefer FirebaseAuth.currentUser during the brief
  // interval before the StreamProvider emits its new value.
  final authState = await ref.watch(cloudAuthStateProvider.future);
  final localSessionUid = await ref.read(secureSessionProvider).readUserId();
  final scopeUid =
      ref.read(firebaseAuthProvider).currentUser?.uid ??
      authState?.id ??
      localSessionUid;
  final isGuest = scopeUid?.startsWith('guest-') == true;
  final data = await LocalAppData.open(
    scopeUid: scopeUid,
    seedDemo: isGuest,
    remoteAdapter: ref.watch(firestoreSyncAdapterProvider),
  );
  ref.onDispose(() {
    data.database.close();
  });
  return data;
});

final currentUserProvider = FutureProvider<User?>((ref) async {
  final cloudUser = await ref.watch(cloudAuthStateProvider.future);
  final data = await ref.watch(localAppDataProvider.future);
  if (cloudUser != null) {
    final emailConflict = await data.findUserByEmail(
      cloudUser.email.trim().toLowerCase(),
    );
    if (emailConflict != null && emailConflict.id != cloudUser.id) {
      throw StateError(
        'يوجد حساب محلي قديم يستخدم هذا البريد. استخدم بريداً آخر أو أزل بيانات الحساب القديم من هذا الجهاز.',
      );
    }
    await data.auth.saveUser(cloudUser);
    return cloudUser;
  }

  final userId = await ref.watch(secureSessionProvider).readUserId();
  if (userId == null || !userId.startsWith('guest-')) return null;
  return data.findUserById(userId);
});

class AuthController extends AsyncNotifier<User?> {
  @override
  Future<User?> build() => ref.watch(currentUserProvider.future);

  Future<User> signIn({required String email, required String password}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await ref
          .read(cloudAuthRepositoryProvider)
          .signIn(email: email, password: password);
      try {
        await _cacheCloudUser(user);
      } catch (_) {
        try {
          await ref.read(cloudAuthRepositoryProvider).signOut();
        } catch (_) {}
        ref.invalidate(cloudAuthStateProvider);
        ref.invalidate(currentUserProvider);
        rethrow;
      }
      await ref.read(secureSessionProvider).clear();
      ref.invalidate(cloudAuthStateProvider);
      ref.invalidate(currentUserProvider);
      return user;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر إنشاء جلسة الحساب.');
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
      if (role == AppRole.admin) {
        throw StateError('لا يمكن إنشاء حساب مدير من شاشة التسجيل.');
      }
      final user = await ref
          .read(cloudAuthRepositoryProvider)
          .register(
            name: name,
            email: email,
            phone: phone,
            password: password,
            requestedRole: role.storageValue,
          );
      try {
        await _cacheCloudUser(user);
      } catch (_) {
        try {
          await ref.read(cloudAuthRepositoryProvider).signOut();
        } catch (_) {}
        ref.invalidate(cloudAuthStateProvider);
        ref.invalidate(currentUserProvider);
        rethrow;
      }
      await ref.read(secureSessionProvider).clear();
      ref.invalidate(cloudAuthStateProvider);
      ref.invalidate(currentUserProvider);
      return user;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر إنشاء حساب Firebase.');
    return user;
  }

  Future<void> sendPasswordResetEmail(String email) =>
      ref.read(cloudAuthRepositoryProvider).sendPasswordResetEmail(email);

  Future<User> signInAsGuest() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      await ref.read(cloudAuthRepositoryProvider).signOut();
      final now = DateTime.now().toUtc();
      final id = 'guest-${now.microsecondsSinceEpoch}';
      final user = User(
        id: id,
        name: 'زائر',
        email: '$id@local.invalid',
        role: AppRole.participant.storageValue,
        createdAt: now,
      );
      await ref.read(secureSessionProvider).saveUserId(user.id);
      ref.invalidate(cloudAuthStateProvider);
      ref.invalidate(localAppDataProvider);
      final data = await ref.read(localAppDataProvider.future);
      await data.auth.saveUser(user);
      ref.invalidate(currentUserProvider);
      return user;
    });
    if (state.hasError) throw state.error!;
    final user = state.requireValue;
    if (user == null) throw StateError('تعذر بدء جلسة الزائر.');
    return user;
  }

  Future<void> signOut() async {
    await ref.read(cloudAuthRepositoryProvider).signOut();
    await ref.read(secureSessionProvider).clear();
    ref.invalidate(cloudAuthStateProvider);
    ref.invalidate(localAppDataProvider);
    ref.invalidate(currentUserProvider);
    state = const AsyncData(null);
  }

  Future<void> _cacheCloudUser(User user) async {
    // Re-evaluate the scope after FirebaseAuth has switched identities. This
    // prevents caching a cloud profile in a guest or previous account DB.
    ref.invalidate(localAppDataProvider);
    final data = await ref.read(localAppDataProvider.future);
    final emailConflict = await data.findUserByEmail(
      user.email.trim().toLowerCase(),
    );
    if (emailConflict != null && emailConflict.id != user.id) {
      throw StateError(
        'يوجد حساب محلي قديم يستخدم هذا البريد. استخدم بريداً آخر أو أزل بيانات الحساب القديم من هذا الجهاز.',
      );
    }
    await data.auth.saveUser(user);
  }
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
  final data = await ref.watch(localAppDataProvider.future);
  return data.listEvents();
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
      if (update) {
        await data.organizerManagement.updateEvent(actor: user, event: event);
      } else {
        await data.organizerManagement.createEvent(actor: user, event: event);
      }
      ref.invalidate(organizerEventsProvider);
    });
  }

  Future<void> delete(String eventId) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      await data.organizerManagement.deleteEvent(actor: user, eventId: eventId);
      ref.invalidate(organizerEventsProvider);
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
      ref.invalidate(organizerSessionsProvider(session.eventId));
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
      ref.invalidate(organizerSessionsProvider(eventId));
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
  return data.events.findById(eventId);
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
  return data.listSessions(eventId);
});

final sessionRatingStatusProvider =
    FutureProvider.family<SessionRatingStatus, String>((ref, sessionId) async {
      final user = await requireCurrentUser(ref);
      final data = await ref.watch(localAppDataProvider.future);
      return data.sessionRatingStatus(userId: user.id, sessionId: sessionId);
    });

final recommendationsProvider = FutureProvider<List<Session>>((ref) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  return data.recommendationsForUser(user.id);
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
    if (registration == null) return null;
    return data.tickets.findByRegistration(registration.id);
  }

  Future<void> register() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      final ticket = await data.registerForEvent(
        eventId: _eventId,
        userId: user.id,
      );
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
      return !isSaved;
    });
  }
}

final savedSessionControllerProvider =
    AsyncNotifierProviderFamily<SavedSessionController, bool, String>(
      SavedSessionController.new,
    );

final syncSnapshotProvider = FutureProvider<SyncSnapshot>((ref) async {
  final user = await ref.watch(currentUserProvider.future);
  final data = await ref.watch(localAppDataProvider.future);
  return data.syncManager.snapshot(ownerUid: user?.id);
});

class SyncController extends AsyncNotifier<SyncSnapshot> {
  @override
  Future<SyncSnapshot> build() async {
    final user = await ref.watch(currentUserProvider.future);
    final data = await ref.watch(localAppDataProvider.future);
    return data.syncManager.snapshot(ownerUid: user?.id);
  }

  Future<void> synchronize() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      if (user.id.startsWith('guest-')) {
        throw StateError('المزامنة السحابية تتطلب حساب Firebase مسجلاً.');
      }
      final enabled = await ref
          .read(cloudSyncPreferencesProvider)
          .readEnabled(user.id);
      if (!enabled) {
        throw StateError('فعّل موافقة المزامنة السحابية من الإعدادات أولاً.');
      }
      final data = await ref.read(localAppDataProvider.future);
      final snapshot = await data.syncManager.synchronize(ownerUid: user.id);
      ref.invalidate(syncSnapshotProvider);
      return snapshot;
    });
  }
}

final syncControllerProvider =
    AsyncNotifierProvider<SyncController, SyncSnapshot>(SyncController.new);

class RateSessionController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

  Future<void> rate({required String sessionId, required int stars}) async {
    state = const AsyncLoading();
    try {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      await data.rateSession(
        userId: user.id,
        sessionId: sessionId,
        stars: stars,
      );
      ref.invalidate(sessionRatingStatusProvider(sessionId));
      ref.invalidate(recommendationsProvider);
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

final adminUsersProvider = FutureProvider<List<User>>((ref) async {
  final actor = await requireCurrentUser(ref);
  return ref.watch(adminManagementServiceProvider).listUsers(actor: actor);
});

final adminEventsProvider = FutureProvider<List<Event>>((ref) async {
  final actor = await requireCurrentUser(ref);
  return ref.watch(adminManagementServiceProvider).listEvents(actor: actor);
});

class AdminController extends AsyncNotifier<void> {
  @override
  Future<void> build() async {}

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
