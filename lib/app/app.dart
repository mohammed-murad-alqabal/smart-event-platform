import 'package:flutter/material.dart';

import 'app_models.dart';
import 'app_theme.dart';
import 'router/app_routes.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/events/presentation/pages/event_details_page.dart';
import '../features/events/presentation/pages/home_page.dart';
import '../features/program/presentation/pages/sessions_page.dart';
import '../features/tickets/presentation/pages/my_tickets_page.dart';
import '../features/organizer/presentation/pages/organizer_dashboard_page.dart';

class SmartEventApp extends StatelessWidget {
  const SmartEventApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نظام إدارة الفعاليات الذكي',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      home: const LoginPage(),
      onGenerateRoute: (settings) {
        final route = settings.name;
        if (route == AppRoutes.home) {
          return MaterialPageRoute<void>(builder: (_) => const HomePage());
        }
        if (route == AppRoutes.events) {
          return MaterialPageRoute<void>(builder: (_) => const HomePage());
        }
        if (route == AppRoutes.eventDetails) {
          final event = settings.arguments as DemoEvent? ?? demoEvents.first;
          return MaterialPageRoute<void>(builder: (_) => EventDetailsPage(event: event));
        }
        if (route == AppRoutes.sessions) {
          return MaterialPageRoute<void>(builder: (_) => const SessionsPage());
        }
        if (route == AppRoutes.myTicket) {
          return MaterialPageRoute<void>(builder: (_) => const MyTicketsPage());
        }
        if (route == AppRoutes.organizer) {
          return MaterialPageRoute<void>(builder: (_) => const OrganizerDashboardPage());
        }
        return MaterialPageRoute<void>(builder: (_) => const LoginPage());
      },
    );
  }
}
