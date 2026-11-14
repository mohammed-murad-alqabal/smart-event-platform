import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/notifications/local_notification_service.dart';
import '../core/notifications/notification_plan.dart';
import '../core/notifications/notification_preferences.dart';
import '../core/notifications/push_notification_service.dart';
import '../core/security/secure_session.dart';
import '../core/sync/background_sync_service.dart';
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
import '../features/events/data/repositories/public_event_gateway.dart';
import '../features/program/domain/entities/room.dart';
import '../features/program/domain/entities/session.dart';
import '../features/program/domain/entities/speaker.dart';
import '../features/program/domain/entities/cloud_session_attachment.dart';
import '../features/program/data/repositories/session_attachment_repository_impl.dart';
import '../features/program/data/services/firebase_session_attachment_cloud_gateway.dart';
import '../features/program/data/services/session_attachment_file_store.dart';
import '../features/program/data/services/session_attachment_picker.dart';
import '../features/program/data/services/session_attachment_cloud_service.dart';
import '../features/program/domain/entities/session_attachment.dart';
import '../features/program/domain/repositories/session_attachment_cloud_gateway.dart';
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

final firebaseAuthProvider = Provider<firebase_auth.FirebaseAuth>(
  (ref) => firebase_auth.FirebaseAuth.instance,
);

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);

final firebaseStorageProvider = Provider<FirebaseStorage>(
  (ref) => FirebaseStorage.instance,
);

// Opt in only after the matching client-write Firestore Rules are deployed.
final publicCatalogBackendEnabledProvider = Provider<bool>(
  (ref) => const bool.fromEnvironment(
    'PUBLIC_EVENT_FIRESTORE_ENABLED',
    defaultValue: false,
  ),
);
final publicEventGatewayProvider = Provider<PublicEventGateway>((ref) {
  return FirebasePublicEventGateway(
    firestore: ref.watch(firestoreProvider),
    auth: ref.watch(firebaseAuthProvider),
  );
});

final cloudSyncPreferencesProvider = Provider<CloudSyncPreferences>(
  (ref) => const CloudSyncPreferences(),
);

final backgroundSyncSchedulerProvider = Provider<BackgroundSyncScheduler>(
  (ref) => BackgroundSyncScheduler.instance,
);

final cloudSyncEnabledProvider = FutureProvider.family<bool, String>(
  (ref, uid) => ref.watch(cloudSyncPreferencesProvider).readEnabled(uid),
);

final backgroundSyncConsentProvider = FutureProvider.family<bool, String>(
  (ref, uid) =>
      ref.watch(cloudSyncPreferencesProvider).readBackgroundSyncConsent(uid),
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

final sessionAttachmentRepositoryProvider =
    FutureProvider<SessionAttachmentRepository>((ref) async {
      final data = await ref.watch(localAppDataProvider.future);
      final user = await ref.watch(currentUserProvider.future);
      return SessionAttachmentRepositoryImpl(
        database: data.database,
        picker: const FilePickerSessionAttachmentPicker(),
        fileStore: LocalSessionAttachmentFileStore(
          scopeId: user?.id ?? 'guest',
        ),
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

final sessionAttachmentCloudGatewayProvider =
    Provider<SessionAttachmentCloudGateway>(
      (ref) => FirebaseSessionAttachmentCloudGateway(
        auth: ref.watch(firebaseAuthProvider),
        firestore: ref.watch(firestoreProvider),
        storage: ref.watch(firebaseStorageProvider),
      ),
    );

final sessionAttachmentCloudServiceProvider =
    FutureProvider<SessionAttachmentCloudService>((ref) async {
      final data = await ref.watch(localAppDataProvider.future);
      final user = await ref.watch(currentUserProvider.future);
      final repository = await ref.watch(
        sessionAttachmentRepositoryProvider.future,
      );
      final uid = ref.read(firebaseAuthProvider).currentUser?.uid ?? user?.id;
      return SessionAttachmentCloudService(
        database: data.database,
        localRepository: repository,
        fileStore: LocalSessionAttachmentFileStore(
          scopeId: user?.id ?? 'guest',
        ),
        gateway: ref.watch(sessionAttachmentCloudGatewayProvider),
        userId: uid,
      );
    });

final sessionAttachmentCloudConsentProvider =
    FutureProvider.family<AttachmentCloudConsent, String>((ref, eventId) async {
      final service = await ref.watch(
        sessionAttachmentCloudServiceProvider.future,
      );
      return service.consentForOwner(eventId);
    });

final cloudSessionAttachmentsProvider =
    FutureProvider.family<List<CloudSessionAttachment>, (String, String)>((
      ref,
      scope,
    ) async {
      final service = await ref.watch(
        sessionAttachmentCloudServiceProvider.future,
      );
      return service.listForSession(eventId: scope.$1, sessionId: scope.$2);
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
  final user = await ref.watch(currentUserProvider.future);
  final data = await ref.watch(localAppDataProvider.future);
  if (ref.watch(publicCatalogBackendEnabledProvider) && user != null) {
    final cloudUser = ref.read(firebaseAuthProvider).currentUser;
    if (cloudUser?.uid == user.id) {
      try {
        final published = await ref
            .read(publicEventGatewayProvider)
            .listPublishedEvents();
        await data.cachePublicEvents(published);
      } on Object {
        // Keep the last SQLite catalog snapshot when the service is unavailable.
      }
    }
  }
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

final organizerPublicEventSummaryProvider =
    FutureProvider.family<OrganizerEventSummary, String>((ref, eventId) async {
      final user = await requireCurrentUser(ref);
      if (!ref.watch(publicCatalogBackendEnabledProvider)) {
        throw StateError('الإجمالي السحابي غير متاح في هذه النسخة.');
      }
      final data = await ref.watch(localAppDataProvider.future);
      final event = await data.events.findById(eventId);
      if (event == null || !event.isPublished) {
        throw StateError('لا يوجد نشر سحابي مؤكد لهذه الفعالية.');
      }
      if (ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
        throw StateError('سجّل الدخول إلى حساب المنظم السحابي لعرض الإجمالي.');
      }
      return ref.read(publicEventGatewayProvider).organizerSummary(eventId);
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
        throw StateError('فعّل الفعالية قبل نشرها في كتالوج المشاركين.');
      }
      final previous = await data.events.findById(event.id);
      final previousPublished = previous?.isPublished ?? false;
      if ((event.isPublished || previousPublished) &&
          !ref.read(publicCatalogBackendEnabledProvider)) {
        throw StateError(
          'النشر السحابي غير متاح في هذه النسخة؛ لم تُحفظ التغييرات على الفعالية المنشورة.',
        );
      }
      final localEvent = event.copyWith(
        isPublished: previousPublished,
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
      ref.invalidate(organizerEventsProvider);
      ref.invalidate(eventsProvider);
      ref.invalidate(eventProvider(event.id));
      try {
        if (event.isPublished || previousPublished) {
          if (ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
            throw StateError('سجّل الدخول إلى حساب Firebase لنشر الفعالية.');
          }
          await ref
              .read(publicEventGatewayProvider)
              .publish(event, published: event.isPublished);
          await data.setEventPublished(
            eventId: event.id,
            ownerUid: user.id,
            published: event.isPublished,
          );
        }
      } catch (error) {
        throw StateError(
          'حُفظت التغييرات محلياً، لكن تعذر ${event.isPublished ? 'نشر' : 'إلغاء نشر'} الفعالية: $error',
        );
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
      final event = await data.events.findById(eventId);
      if (event?.isPublished == true) {
        if (!ref.read(publicCatalogBackendEnabledProvider)) {
          throw StateError('تعذر التحقق من النشر السحابي؛ لم تُحذف الفعالية.');
        }
        if (ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
          throw StateError('تعذر إلغاء نشر الفعالية دون جلسة Firebase للمنظم.');
        }
        await ref
            .read(publicEventGatewayProvider)
            .publish(event!, published: false);
      }
      await data.organizerManagement.deleteEvent(actor: user, eventId: eventId);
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
  final user = await ref.watch(currentUserProvider.future);
  final data = await ref.watch(localAppDataProvider.future);
  final local = await data.events.findById(eventId);
  if (local != null) return local;
  if (!ref.watch(publicCatalogBackendEnabledProvider)) return null;
  if (user == null ||
      ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
    return null;
  }
  final event = await ref
      .read(publicEventGatewayProvider)
      .findPublishedEvent(eventId);
  if (event == null) return null;
  await data.cachePublicEvents([event]);
  return data.events.findById(eventId);
});

final eventRegistrationCountProvider = FutureProvider.family<int, String>((
  ref,
  eventId,
) async {
  final data = await ref.watch(localAppDataProvider.future);
  final event = await data.events.findById(eventId);
  if (event?.isPublicCatalogEvent == true) {
    if (!ref.watch(publicCatalogBackendEnabledProvider)) {
      return event!.registeredCount;
    }
    try {
      final count = await ref
          .read(publicEventGatewayProvider)
          .registeredCount(eventId);
      await data.updateCachedPublicEventCount(
        eventId: eventId,
        registeredCount: count,
      );
      return count;
    } on Object {
      return event!.registeredCount;
    }
  }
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

final class SavedSessionListItem {
  const SavedSessionListItem({required this.session, required this.event});

  final Session session;
  final Event? event;
}

final savedSessionsProvider = FutureProvider<List<SavedSessionListItem>>((
  ref,
) async {
  final user = await requireCurrentUser(ref);
  final data = await ref.watch(localAppDataProvider.future);
  final saved = await data.savedSessions.listForUser(user.id);
  final items = <SavedSessionListItem>[];
  for (final savedSession in saved) {
    final session = await data.sessions.findById(savedSession.sessionId);
    if (session == null) continue;
    items.add(
      SavedSessionListItem(
        session: session,
        event: await data.events.findById(session.eventId),
      ),
    );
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
    final localTicket = registration == null
        ? null
        : await data.tickets.findByRegistration(registration.id);
    if (localTicket != null && localTicket.status != 'cancelled') {
      return localTicket;
    }
    final event = await data.events.findById(eventId);
    if (event?.isPublicCatalogEvent != true ||
        !ref.read(publicCatalogBackendEnabledProvider) ||
        ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
      return localTicket;
    }
    try {
      final remote = await ref
          .read(publicEventGatewayProvider)
          .myRegistration(eventId: eventId, userId: user.id);
      if (remote == null || !remote.isActive) return localTicket;
      return await data.restorePublicRegistration(
        eventId: eventId,
        userId: user.id,
        qrNonce: remote.qrNonce,
        createdAt: remote.createdAt,
      );
    } on Object {
      // Preserve the local ticket if the account is temporarily offline.
      return localTicket;
    }
  }

  Future<void> register() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      final data = await ref.read(localAppDataProvider.future);
      final event = await data.events.findById(_eventId);
      if (event == null) throw StateError('الفعالية غير متوفرة محلياً.');
      final TicketModel ticket;
      if (event.isPublicCatalogEvent) {
        if (!ref.read(publicCatalogBackendEnabledProvider)) {
          throw StateError(
            'الحجز العام غير متاح في هذه النسخة؛ لم يتم تأكيد أي مقعد.',
          );
        }
        if (ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
          throw StateError('اتصل بالإنترنت وسجّل الدخول لتأكيد المقعد.');
        }
        final reservation = await ref
            .read(publicEventGatewayProvider)
            .register(_eventId);
        if (!reservation.isActive) {
          throw StateError('لم تؤكد معاملة Firestore حجز المقعد.');
        }
        ticket = await data.registerForEvent(
          eventId: _eventId,
          userId: user.id,
          qrNonce: reservation.qrNonce,
          remoteConfirmed: true,
        );
        await data.updateCachedPublicEventCount(
          eventId: _eventId,
          registeredCount: reservation.registeredCount,
        );
      } else {
        ticket = await data.registerForEvent(
          eventId: _eventId,
          userId: user.id,
        );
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
      final event = await data.events.findById(_eventId);
      if (event?.isPublicCatalogEvent == true) {
        if (!ref.read(publicCatalogBackendEnabledProvider)) {
          throw StateError(
            'إلغاء مقعد الكتالوج غير متاح في هذه النسخة؛ لم يُرسل أي تغيير.',
          );
        }
        if (ref.read(firebaseAuthProvider).currentUser?.uid != user.id) {
          throw StateError('اتصل بالإنترنت لإلغاء المقعد في الكتالوج.');
        }
        await data.validateCanCancelRegistration(
          eventId: _eventId,
          userId: user.id,
        );
        final count = await ref
            .read(publicEventGatewayProvider)
            .cancel(_eventId);
        await data.updateCachedPublicEventCount(
          eventId: _eventId,
          registeredCount: count,
        );
      }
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

  Future<void> synchronize({bool initiatedByUser = true}) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final user = await requireCurrentUser(ref);
      if (user.id.startsWith('guest-')) {
        throw StateError('المزامنة السحابية تتطلب حساب Firebase مسجلاً.');
      }
      final preferences = ref.read(cloudSyncPreferencesProvider);
      final enabled = await preferences.readEnabled(user.id);
      if (!enabled) {
        throw StateError('فعّل موافقة المزامنة السحابية من الإعدادات أولاً.');
      }
      if (initiatedByUser) {
        await preferences.markManualSyncStarted(user.id);
        await ref
            .read(backgroundSyncSchedulerProvider)
            .scheduleIfAllowed(user.id);
      } else if (!await preferences.readAutomaticRecoveryEnabled(user.id)) {
        throw StateError(
          'ابدأ المزامنة يدوياً مرة واحدة لتفعيل الاسترداد التلقائي.',
        );
      }
      final data = await ref.read(localAppDataProvider.future);
      final snapshot = await data.syncManager.synchronize(
        ownerUid: user.id,
        shouldContinue: () async {
          final activeUser = await ref.read(currentUserProvider.future);
          return activeUser?.id == user.id &&
              await preferences.readAutomaticRecoveryEnabled(user.id);
        },
      );
      ref.invalidate(syncSnapshotProvider);
      ref.invalidate(organizerOperationalSummaryProvider);
      ref.invalidate(organizerEventReportProvider);
      ref.invalidate(organizerAttendeesProvider);
      ref.invalidate(organizerAttendanceLogProvider);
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
