import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_navigator.dart';
import 'app_models.dart';
import 'app_providers.dart';
import 'app_theme.dart';
import '../core/cloud/cloud_feature_flags.dart';
import 'local_app_data.dart';
import 'local_data_scope.dart';
import 'router/app_routes.dart';
import '../features/attendance/presentation/pages/qr_scanner_page.dart'
    as attendance_pages;
import '../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../features/auth/domain/entities/user.dart';
import '../features/auth/presentation/pages/role_selection_page.dart';
import '../features/auth/presentation/pages/first_admin_setup_page.dart';
import '../features/contacts/presentation/pages/business_card_ocr_page.dart'
    as contacts_pages;
import '../features/contacts/presentation/pages/contact_card_qr_pages.dart'
    as contact_card_pages;
import '../features/design/presentation/pages/live_design_pages.dart';
import '../features/design/presentation/pages/splash_page.dart';
import '../features/events/domain/entities/event.dart';
import '../features/events/presentation/pages/event_details_page.dart';
import '../features/events/presentation/pages/home_page.dart';
import '../features/organizer/presentation/pages/organizer_dashboard_page.dart';
import '../features/organizer/presentation/pages/organizer_attendees_page.dart';
import '../features/organizer/presentation/pages/organizer_reports_page.dart';
import '../features/organizer/presentation/pages/organizer_event_editor_page.dart';
import '../features/organizer/presentation/pages/organizer_sessions_page.dart';
import '../features/organizer/presentation/pages/organizer_resources_page.dart';
import '../features/program/presentation/pages/sessions_page.dart';
import '../features/program/presentation/pages/session_details_page.dart';
import '../features/program/presentation/pages/saved_sessions_page.dart';
import '../features/reports/presentation/pages/local_reports_page.dart';
import '../features/tickets/presentation/pages/my_tickets_page.dart';
import '../features/recommendations/presentation/pages/recommendations_page.dart';
import '../features/program/domain/entities/session.dart';

class SmartEventApp extends ConsumerWidget {
  const SmartEventApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(localAppDataProvider);
    final firstAdminSetup = ref.watch(firstAdminSetupRequiredProvider);
    final currentUser = ref.watch(currentUserProvider);
    final preferencesState = ref.watch(appPreferencesProvider);
    final preferences = preferencesState.valueOrNull;
    final startupReady =
        !data.isLoading &&
        (data.hasError ||
            (!firstAdminSetup.isLoading && !currentUser.isLoading));
    final ready = startupReady && !preferencesState.isLoading;

    final home = data.when(
      loading: () => const _BootstrapView(),
      error: (error, _) => _BootstrapError(message: error.toString()),
      data: (_) => const _SessionGate(),
    );
    return _materialApp(
      home: home,
      startupReady: ready,
      localData: data.valueOrNull,
      themeMode: preferences?.themeMode ?? ThemeMode.system,
      fontFamily: preferences?.fontFamily ?? 'NotoSansArabic',
      textScale: preferences?.textScale ?? 1,
    );
  }

  MaterialApp _materialApp({
    required Widget home,
    required bool startupReady,
    required LocalAppData? localData,
    required ThemeMode themeMode,
    required String fontFamily,
    required double textScale,
  }) => MaterialApp(
    title: 'منصة إدارة الفعاليات',
    debugShowCheckedModeBanner: false,
    navigatorKey: AppNavigator.navigatorKey,
    theme: AppTheme.light(fontFamily: fontFamily),
    darkTheme: AppTheme.dark(fontFamily: fontFamily),
    themeMode: themeMode,
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: home,
    builder: (context, child) {
      final content = localData == null
          ? child ?? const SizedBox.shrink()
          : LocalDataScope(
              data: localData,
              child: child ?? const SizedBox.shrink(),
            );
      final scaledContent = MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: content,
      );
      return SplashStartupTransition(ready: startupReady, child: scaledContent);
    },
    onGenerateRoute: (settings) {
      switch (settings.name) {
        case AppRoutes.home:
        case AppRoutes.events:
          return _guarded(const HomePage(), const {AppRole.participant});
        case AppRoutes.eventDetails:
          final eventId = _routeId(settings.arguments);
          if (eventId == null) return _invalidRoute('معرّف الفعالية غير صالح.');
          return _guarded(EventDetailsPage(eventId: eventId), const {
            AppRole.participant,
          });
        case AppRoutes.sessions:
          final eventId = _routeId(settings.arguments);
          if (eventId == null) return _invalidRoute('معرّف الفعالية غير صالح.');
          return _guarded(SessionsPage(eventId: eventId), const {
            AppRole.participant,
          });
        case AppRoutes.sessionDetails:
          final session = settings.arguments;
          if (session is! Session)
            return _invalidRoute('بيانات الجلسة غير صالحة.');
          return _guarded(SessionDetailsPage(session: session), const {
            AppRole.participant,
          });
        case AppRoutes.myTicket:
          return _guarded(const MyTicketsPage(), const {AppRole.participant});
        case AppRoutes.recommendations:
          return _guarded(const RecommendationsPage(), const {
            AppRole.participant,
          });
        case AppRoutes.savedSessions:
          return _guarded(const SavedSessionsPage(), const {
            AppRole.participant,
          });
        case AppRoutes.organizer:
          return _guarded(const OrganizerDashboardPage(), const {
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.admin:
          return _guarded(const AdminDashboardPage(), const {AppRole.admin});
        case AppRoutes.adminUsers:
          return _guarded(const AdminDashboardPage(), const {AppRole.admin});
        case AppRoutes.localReports:
          return _guarded(const LocalReportsPage(), const {
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.splash:
          return MaterialPageRoute<void>(builder: (_) => const _SessionGate());
        case AppRoutes.register:
          return MaterialPageRoute<void>(
            builder: (_) => const _RegistrationGate(),
          );
        case AppRoutes.profile:
          return _guarded(const ProfilePage(), const {AppRole.participant});
        case AppRoutes.badge:
          return _guarded(const DigitalBadgePage(), const {
            AppRole.participant,
          });
        case AppRoutes.ocrScanner:
          return _guarded(const contacts_pages.BusinessCardOcrPage(), const {
            AppRole.participant,
          });
        case AppRoutes.contacts:
          return _guarded(const ContactsPage(), const {AppRole.participant});
        case AppRoutes.myContactCard:
          return _guarded(const contact_card_pages.MyContactCardPage(), const {
            AppRole.participant,
          });
        case AppRoutes.scanContactCard:
          return _guarded(
            const contact_card_pages.ContactCardScannerPage(),
            const {AppRole.participant},
          );
        case AppRoutes.createEvent:
          return _guarded(
            OrganizerEventEditorPage(
              initial: settings.arguments is Event
                  ? settings.arguments as Event
                  : null,
            ),
            const {AppRole.organizer, AppRole.admin},
          );
        case AppRoutes.manageSessions:
          return _guarded(
            OrganizerSessionsPage(
              eventId: settings.arguments is String
                  ? settings.arguments as String
                  : '',
            ),
            const {AppRole.organizer, AppRole.admin},
          );
        case AppRoutes.manageResources:
          return _guarded(
            OrganizerResourcesPage(
              eventId: settings.arguments is String
                  ? settings.arguments as String
                  : '',
            ),
            const {AppRole.organizer, AppRole.admin},
          );
        case AppRoutes.attendees:
          return _guarded(
            OrganizerAttendeesPage(
              initialEventId: settings.arguments is String
                  ? settings.arguments as String
                  : null,
            ),
            const {AppRole.organizer, AppRole.admin},
          );
        case AppRoutes.qrScanner:
          final arguments = settings.arguments;
          return _guarded(
            attendance_pages.QrScannerPage(
              sessionId: arguments is attendance_pages.QrScannerArguments
                  ? arguments.sessionId
                  : _routeId(arguments),
            ),
            const {AppRole.organizer, AppRole.admin},
          );
        case AppRoutes.attendanceLog:
          return _guarded(const AttendanceLogPage(), const {
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.ratingsFeedback:
          return _guarded(const RatingsFeedbackPage(), const {
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.exportReports:
          return _guarded(
            OrganizerReportsPage(
              initialEventId: settings.arguments is String
                  ? settings.arguments as String
                  : null,
            ),
            const {AppRole.organizer, AppRole.admin},
          );
        case AppRoutes.settings:
          return _guarded(const SettingsPage(), const {
            AppRole.participant,
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.offlineStatus:
          return _guarded(const OfflineStatusPage(), const {
            AppRole.participant,
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.search:
          return _guarded(const SearchPage(), const {
            AppRole.participant,
            AppRole.organizer,
            AppRole.admin,
          });
        case AppRoutes.notifications:
          return _guarded(const NotificationsPage(), const {
            AppRole.participant,
            AppRole.organizer,
            AppRole.admin,
          });
        default:
          return _invalidRoute('الصفحة المطلوبة غير موجودة.');
      }
    },
  );
}

MaterialPageRoute<void> _guarded(Widget child, Set<AppRole> allowedRoles) =>
    MaterialPageRoute<void>(
      builder: (_) => RoleGuard(allowedRoles: allowedRoles, child: child),
    );

String? _routeId(Object? value) =>
    value is String && value.trim().isNotEmpty ? value.trim() : null;

MaterialPageRoute<void> _invalidRoute(String message) =>
    MaterialPageRoute<void>(
      builder: (_) => _InvalidRoutePage(message: message),
    );

class _InvalidRoutePage extends StatelessWidget {
  const _InvalidRoutePage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline,
                color: AppColors.danger,
                size: 48,
              ),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('العودة'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _SessionGate extends ConsumerWidget {
  const _SessionGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppNavigator.flushPendingNotification();
    });
    if (CloudFeatureFlags.enabled) {
      return ref
          .watch(currentUserProvider)
          .when(
            loading: () => const SplashPage(),
            error: (error, _) => _RetrySession(message: error.toString()),
            data: (user) {
              if (user == null) return const RoleSelectionPage();
              return switch (user.role) {
                'organizer' => const OrganizerDashboardPage(),
                'admin' => const AdminDashboardPage(),
                'participant' => const HomePage(),
                _ => _AccessNotice(
                  message: 'تعذر فتح الحساب بدون دور سحابي صالح؛ سجّل الخروج وأعد الدخول.',
                  actionLabel: 'تسجيل الخروج',
                  onPressed: () async {
                    await ref.read(authControllerProvider.notifier).signOut();
                  },
                ),
              };
            },
          );
    }
    return ref
        .watch(firstAdminSetupRequiredProvider)
        .when(
          loading: () => const SplashPage(),
          error: (error, _) => _RetrySession(message: error.toString()),
          data: (setupRequired) {
            if (setupRequired) return const FirstAdminSetupPage();
            return ref
                .watch(currentUserProvider)
                .when(
                  loading: () => const SplashPage(),
                  error: (error, _) => _RetrySession(message: error.toString()),
                  data: (user) {
                    if (user == null) return const RoleSelectionPage();
                    return switch (user.role) {
                      'organizer' => const OrganizerDashboardPage(),
                      'admin' => const AdminDashboardPage(),
                      'participant' => const HomePage(),
                      _ => _AccessNotice(
                        message: 'تعذر فتح حساب بدور غير معروف. سجّل الخروج ثم أعد تسجيل الدخول.',
                        actionLabel: 'تسجيل الخروج',
                        onPressed: () async {
                          await ref
                              .read(authControllerProvider.notifier)
                              .signOut();
                        },
                      ),
                    };
                  },
                );
          },
        );
  }
}

class _RegistrationGate extends ConsumerWidget {
  const _RegistrationGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (CloudFeatureFlags.enabled) {
      return ref
          .watch(currentUserProvider)
          .when(
            loading: () => const SplashPage(),
            error: (error, _) => _RetrySession(message: error.toString()),
            data: (user) =>
                user == null ? const RegistrationPage() : const _SessionGate(),
          );
    }
    return ref
        .watch(firstAdminSetupRequiredProvider)
        .when(
          loading: () => const SplashPage(),
          error: (error, _) => _RetrySession(message: error.toString()),
          data: (setupRequired) {
            if (setupRequired) return const FirstAdminSetupPage();
            return ref
                .watch(currentUserProvider)
                .when(
                  loading: () => const SplashPage(),
                  error: (error, _) => _RetrySession(message: error.toString()),
                  data: (user) => user == null
                      ? const RegistrationPage()
                      : const _SessionGate(),
                );
          },
        );
  }
}

class RoleGuard extends ConsumerWidget {
  const RoleGuard({required this.allowedRoles, required this.child});

  final Set<AppRole> allowedRoles;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(currentUserProvider)
      .when(
        skipLoadingOnRefresh: false,
        loading: () => const _BootstrapView(),
        error: (error, _) => _RetrySession(message: error.toString()),
        data: (user) {
          if (user == null) {
            return _AccessNotice(
              message: 'تحتاج إلى تسجيل الدخول لفتح هذه الشاشة.',
              actionLabel: 'العودة إلى تسجيل الدخول',
              onPressed: () => _replaceWithRoleSelection(context),
            );
          }
          final role = AppRole.values.where(
            (item) => item.storageValue == user.role,
          );
          if (role.isEmpty || !allowedRoles.contains(role.first)) {
            return _AccessNotice(
              message: 'لا يملك حسابك صلاحية فتح هذه الشاشة.',
              actionLabel: 'العودة إلى صفحتي',
              onPressed: () => _replaceWithHome(context, user),
            );
          }
          return child;
        },
      );
}

void _replaceWithRoleSelection(BuildContext context) {
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => const RoleSelectionPage()),
    (_) => false,
  );
}

void _replaceWithHome(BuildContext context, User user) {
  final Widget destination = switch (user.role) {
    'organizer' => const OrganizerDashboardPage(),
    'admin' => const AdminDashboardPage(),
    _ => const HomePage(),
  };
  Navigator.of(context).pushAndRemoveUntil(
    MaterialPageRoute<void>(builder: (_) => destination),
    (_) => false,
  );
}

class _AccessNotice extends StatelessWidget {
  const _AccessNotice({
    required this.message,
    required this.actionLabel,
    required this.onPressed,
  });

  final String message;
  final String actionLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline,
                  color: AppColors.danger,
                  size: 52,
                ),
                const SizedBox(height: 14),
                Text(message, textAlign: TextAlign.center),
                const SizedBox(height: 18),
                FilledButton(onPressed: onPressed, child: Text(actionLabel)),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _RetrySession extends ConsumerWidget {
  const _RetrySession({required this.message});
  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.danger, size: 44),
            const SizedBox(height: 12),
            const Text(
              'تعذر استعادة جلسة الحساب.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => ref.invalidate(currentUserProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () async {
                await ref.read(authControllerProvider.notifier).signOut();
              },
              icon: const Icon(Icons.logout),
              label: const Text('تسجيل الخروج والعودة للدخول'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BootstrapView extends StatelessWidget {
  const _BootstrapView();

  @override
  Widget build(BuildContext context) => const SplashPage();
}

class _BootstrapError extends StatelessWidget {
  const _BootstrapError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'تعذر تهيئة قاعدة البيانات المحلية.\n$message',
          textAlign: TextAlign.center,
        ),
      ),
    ),
  );
}
