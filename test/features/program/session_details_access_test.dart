import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/features/program/domain/entities/session.dart';
import '../../../lib/features/program/presentation/pages/session_details_page.dart';

void main() {
  testWidgets('لا يعرض كائن جلسة route عند غيابها أو عدم إتاحتها محلياً', (
    tester,
  ) async {
    final routedSession = Session(
      id: 'unpublished-session',
      eventId: 'unpublished-event',
      title: 'عنوان سري لفعالية غير منشورة',
      description: 'تفاصيل يجب ألا تظهر',
      startsAt: DateTime.utc(2030, 5, 1, 10),
      endsAt: DateTime.utc(2030, 5, 1, 11),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          participantSessionDetailProvider(routedSession.id)
              .overrideWith((ref) async => null),
        ],
        child: MaterialApp(home: SessionDetailsPage(session: routedSession)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(routedSession.title), findsNothing);
    expect(find.textContaining('غير متاحة للمشاركين'), findsOneWidget);
  });
}
