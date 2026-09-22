import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_providers.dart';
import 'app_theme.dart';
import 'local_data_scope.dart';
import 'router/app_routes.dart';
import '../features/auth/presentation/pages/login_page.dart';
import '../features/events/presentation/pages/event_details_page.dart';
import '../features/events/presentation/pages/home_page.dart';
import '../features/organizer/presentation/pages/organizer_dashboard_page.dart';
import '../features/program/presentation/pages/sessions_page.dart';
import '../features/tickets/presentation/pages/my_tickets_page.dart';

class SmartEventApp extends ConsumerWidget {
  const SmartEventApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(localAppDataProvider);
    return data.when(
      loading: () => MaterialApp(theme: AppTheme.light(), home: const _BootstrapView()),
      error: (error, _) => MaterialApp(theme: AppTheme.light(), home: _BootstrapError(message: error.toString())),
      data: (localData) => LocalDataScope(data: localData, child: _materialApp()),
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
  Widget build(BuildContext context) => const Scaffold(body: Center(child: CircularProgressIndicator()));
}

class _BootstrapError extends StatelessWidget {
  const _BootstrapError({required this.message});
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('تعذر تهيئة قاعدة البيانات المحلية.\n$message', textAlign: TextAlign.center))));
}
