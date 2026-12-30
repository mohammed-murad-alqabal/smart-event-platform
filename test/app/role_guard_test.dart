import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app.dart';
import '../../lib/app/app_providers.dart';
import '../../lib/app/app_models.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/auth/presentation/pages/role_selection_page.dart';

void main() {
  testWidgets('signed-out route returns to role selection', (tester) async {
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) async => null),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: RoleGuard(
            allowedRoles: {AppRole.admin},
            child: Text('صفحة المدير'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('العودة إلى تسجيل الدخول'));
    await tester.pumpAndSettle();

    expect(find.byType(RoleSelectionPage), findsOneWidget);
    expect(find.text('دخول المنظم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('does not show the signed-out notice while session refreshes', (
    tester,
  ) async {
    final refreshedUser = Completer<User?>();
    var refreshing = false;
    final container = ProviderContainer(
      overrides: [
        currentUserProvider.overrideWith((ref) {
          return refreshing ? refreshedUser.future : Future<User?>.value(null);
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: RoleGuard(
            allowedRoles: {AppRole.admin},
            child: Text('صفحة المدير'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      find.text('تحتاج إلى تسجيل الدخول لفتح هذه الشاشة.'),
      findsOneWidget,
    );

    refreshing = true;
    container.invalidate(currentUserProvider);
    await tester.pump();
    await tester.pump();
    expect(find.text('تحتاج إلى تسجيل الدخول لفتح هذه الشاشة.'), findsNothing);

    refreshedUser.complete(
      User(
        id: 'firebase-admin',
        name: 'مدير',
        email: 'admin@example.test',
        role: 'admin',
        phone: '',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('صفحة المدير'), findsOneWidget);
  });
}
