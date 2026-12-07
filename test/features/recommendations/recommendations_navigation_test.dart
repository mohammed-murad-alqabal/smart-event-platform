import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/router/app_routes.dart';
import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/recommendations/presentation/pages/recommendations_page.dart';

class _FakeSavedSessionController extends SavedSessionController {
  @override
  Future<bool> build(String sessionId) async => false;
}

void main() {
  testWidgets('زر تفاصيل التوصية يمرر الجلسة إلى مسار التفاصيل', (
    tester,
  ) async {
    final session = Session(
      id: 'session-recommended',
      eventId: 'event-recommended',
      title: 'جلسة موصى بها',
      description: 'وصف',
      startsAt: DateTime.utc(2026, 12, 1, 10),
      endsAt: DateTime.utc(2026, 12, 1, 11),
    );
    String? routeName;
    Object? routeArguments;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          recommendationsProvider.overrideWith((ref) async => [session]),
          savedSessionControllerProvider.overrideWith(
            _FakeSavedSessionController.new,
          ),
        ],
        child: MaterialApp(
          home: const RecommendationsPage(),
          onGenerateRoute: (settings) {
            routeName = settings.name;
            routeArguments = settings.arguments;
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const Scaffold(body: Text('تفاصيل الجلسة')),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('تفاصيل الجلسة'));
    await tester.pumpAndSettle();

    expect(routeName, AppRoutes.sessionDetails);
    expect(routeArguments, same(session));
    expect(find.text('تفاصيل الجلسة'), findsOneWidget);
  });
}
