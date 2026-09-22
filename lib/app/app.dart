import 'package:flutter/material.dart';

import 'app_theme.dart';
import 'local_app_data.dart';
import 'local_data_scope.dart';
import 'router/app_routes.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/events/presentation/pages/event_details_page.dart';
import '../features/events/presentation/pages/home_page.dart';
import '../features/organizer/presentation/pages/organizer_dashboard_page.dart';
import '../features/program/presentation/pages/sessions_page.dart';
import '../features/tickets/presentation/pages/my_tickets_page.dart';

class SmartEventApp extends StatefulWidget {
  const SmartEventApp({super.key});

  @override
  State<SmartEventApp> createState() => _SmartEventAppState();
}

class _SmartEventAppState extends State<SmartEventApp> {
  late final Future<LocalAppData> _data = LocalAppData.open();

  @override
  Widget build(BuildContext context) => FutureBuilder<LocalAppData>(
        future: _data,
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const _BootstrapView();
          return LocalDataScope(data: snapshot.data!, child: _materialApp());
        },
      );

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
              return MaterialPageRoute<void>(builder: (_) => EventDetailsPage(eventId: settings.arguments! as String));
            case AppRoutes.sessions:
              return MaterialPageRoute<void>(builder: (_) => SessionsPage(eventId: settings.arguments! as String));
            case AppRoutes.myTicket:
              return MaterialPageRoute<void>(builder: (_) => const MyTicketsPage());
            case AppRoutes.organizer:
              return MaterialPageRoute<void>(builder: (_) => const OrganizerDashboardPage());
            default:
              return MaterialPageRoute<void>(builder: (_) => const LoginPage());
          }
        },
      );
}

class _BootstrapView extends StatelessWidget {
  const _BootstrapView();
  @override
  Widget build(BuildContext context) => MaterialApp(theme: AppTheme.light(), home: const Scaffold(body: Center(child: CircularProgressIndicator())));
}
