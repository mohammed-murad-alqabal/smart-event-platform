import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_providers.dart';
import 'app_theme.dart';
import 'local_data_scope.dart';
import 'router/app_routes.dart';
import '../features/attendance/presentation/pages/qr_scanner_page.dart'
    as attendance_pages;
import '../features/admin/presentation/pages/admin_dashboard_page.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/contacts/presentation/pages/business_card_ocr_page.dart'
    as contacts_pages;
import '../features/design/presentation/pages/design_reference_pages.dart';
import '../features/events/presentation/pages/event_details_page.dart';
import '../features/events/presentation/pages/home_page.dart';
import '../features/events/domain/entities/event.dart';
import '../features/organizer/presentation/pages/organizer_dashboard_page.dart';
import '../features/organizer/presentation/pages/organizer_attendees_page.dart';
import '../features/organizer/presentation/pages/organizer_reports_page.dart';
import '../features/organizer/presentation/pages/organizer_event_editor_page.dart';
import '../features/organizer/presentation/pages/organizer_sessions_page.dart';
import '../features/program/presentation/pages/sessions_page.dart';
import '../features/reports/presentation/pages/local_reports_page.dart';
import '../features/tickets/presentation/pages/my_tickets_page.dart';

class SmartEventApp extends ConsumerWidget {
  const SmartEventApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(localAppDataProvider);
    return data.when(
      loading: () =>
          MaterialApp(theme: AppTheme.light(), home: const _BootstrapView()),
      error: (error, _) => MaterialApp(
        theme: AppTheme.light(),
        home: _BootstrapError(message: error.toString()),
      ),
      data: (localData) =>
          LocalDataScope(data: localData, child: _materialApp()),
    );
  }

  MaterialApp _materialApp() => MaterialApp(
    title: 'نظام إدارة الفعاليات الذكي',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    home: const LoginPage(),
    onGenerateRoute: (settings) {
      switch (settings.name) {
        case AppRoutes.home:
        case AppRoutes.events:
          return MaterialPageRoute<void>(builder: (_) => const HomePage());
        case AppRoutes.eventDetails:
          return MaterialPageRoute<void>(
            builder: (_) =>
                EventDetailsPage(eventId: settings.arguments! as String),
          );
        case AppRoutes.sessions:
          return MaterialPageRoute<void>(
            builder: (_) =>
                SessionsPage(eventId: settings.arguments! as String),
          );
        case AppRoutes.myTicket:
          return MaterialPageRoute<void>(builder: (_) => const MyTicketsPage());
        case AppRoutes.organizer:
          return MaterialPageRoute<void>(
            builder: (_) => const OrganizerDashboardPage(),
          );
        case AppRoutes.admin:
          return MaterialPageRoute<void>(
            builder: (_) => const AdminDashboardPage(),
          );
        case AppRoutes.localReports:
          return MaterialPageRoute<void>(
            builder: (_) => const LocalReportsPage(),
          );
        case AppRoutes.splash:
          return MaterialPageRoute<void>(builder: (_) => const SplashPage());
        case AppRoutes.register:
          return MaterialPageRoute<void>(
            builder: (_) => const RegistrationPage(),
          );
        case AppRoutes.profile:
          return MaterialPageRoute<void>(builder: (_) => const ProfilePage());
        case AppRoutes.badge:
          return MaterialPageRoute<void>(
            builder: (_) => const DigitalBadgePage(),
          );
        case AppRoutes.ocrScanner:
          return MaterialPageRoute<void>(
            builder: (_) => const contacts_pages.BusinessCardOcrPage(),
          );
        case AppRoutes.contacts:
          return MaterialPageRoute<void>(builder: (_) => const ContactsPage());
        case AppRoutes.createEvent:
          return MaterialPageRoute<void>(
            builder: (_) => OrganizerEventEditorPage(
              initial: settings.arguments is Event
                  ? settings.arguments as Event
                  : null,
            ),
          );
        case AppRoutes.manageSessions:
          return MaterialPageRoute<void>(
            builder: (_) => OrganizerSessionsPage(
              eventId: settings.arguments is String
                  ? settings.arguments as String
                  : '',
            ),
          );
        case AppRoutes.attendees:
          return MaterialPageRoute<void>(
            builder: (_) => OrganizerAttendeesPage(
              initialEventId: settings.arguments is String
                  ? settings.arguments as String
                  : null,
            ),
          );
        case AppRoutes.qrScanner:
          final arguments = settings.arguments;
          return MaterialPageRoute<void>(
            builder: (_) => attendance_pages.QrScannerPage(
              sessionId: arguments is attendance_pages.QrScannerArguments
                  ? arguments.sessionId
                  : null,
              organizerId: arguments is attendance_pages.QrScannerArguments
                  ? arguments.organizerId
                  : null,
            ),
          );
        case AppRoutes.attendanceLog:
          return MaterialPageRoute<void>(
            builder: (_) => const AttendanceLogPage(),
          );
        case AppRoutes.ratingsFeedback:
          return MaterialPageRoute<void>(
            builder: (_) => const RatingsFeedbackPage(),
          );
        case AppRoutes.exportReports:
          return MaterialPageRoute<void>(
            builder: (_) => OrganizerReportsPage(
              initialEventId: settings.arguments is String
                  ? settings.arguments as String
                  : null,
            ),
          );
        case AppRoutes.settings:
          return MaterialPageRoute<void>(builder: (_) => const SettingsPage());
        case AppRoutes.offlineStatus:
          return MaterialPageRoute<void>(
            builder: (_) => const OfflineStatusPage(),
          );
        case AppRoutes.search:
          return MaterialPageRoute<void>(builder: (_) => const SearchPage());
        case AppRoutes.notifications:
          return MaterialPageRoute<void>(
            builder: (_) => const NotificationsPage(),
          );
        default:
          return MaterialPageRoute<void>(builder: (_) => const LoginPage());
      }
    },
  );
}

class _BootstrapView extends StatelessWidget {
  const _BootstrapView();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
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
