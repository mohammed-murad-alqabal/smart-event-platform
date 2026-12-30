import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/admin/presentation/pages/admin_dashboard_page.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_attendees_page.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_resources_page.dart';
import '../../../lib/shared/widgets/ui_components.dart';

final _admin = User(
  id: 'layout-admin',
  name: 'مدير الاختبار',
  email: 'admin@example.test',
  role: 'admin',
  createdAt: DateTime.utc(2026, 1, 1),
);

final _organizerEvent = Event(
  id: 'layout-event',
  organizerId: 'layout-organizer',
  title: 'فعالية الاختبار',
  description: '',
  startsAt: DateTime.utc(2026, 2, 1, 9),
  endsAt: DateTime.utc(2026, 2, 1, 17),
  location: 'قاعة الاختبار',
  capacity: 100,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);

void _setScreenshotViewport(WidgetTester tester, {double keyboardInset = 0}) {
  tester.view
    ..physicalSize = const Size(390, 844)
    ..devicePixelRatio = 1
    ..viewInsets = FakeViewPadding(bottom: keyboardInset);
}

void _resetScreenshotViewport(WidgetTester tester) {
  tester.view
    ..resetPhysicalSize()
    ..resetDevicePixelRatio()
    ..resetViewInsets();
}

Widget _app(Widget child, {List<Override> overrides = const []}) =>
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(textDirection: TextDirection.rtl, child: child),
      ),
    );

void main() {
  testWidgets(
    'resource tabs remain legible and non-overlapping when switched',
    (tester) async {
      _setScreenshotViewport(tester);
      addTearDown(() => _resetScreenshotViewport(tester));
      await tester.pumpWidget(
        _app(
          const OrganizerResourcesPage(eventId: 'layout-event'),
          overrides: [
            organizerRoomsProvider('layout-event')
                .overrideWith((ref) async => const []),
            organizerSpeakersProvider('layout-event')
                .overrideWith((ref) async => const []),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      expect(tabBar.labelColor, Colors.white);
      expect(tabBar.unselectedLabelColor, Colors.white70);
      expect(tabBar.indicatorColor, Colors.white);
      expect(tester.getSize(find.byType(TabBar)).height, 71);
      expect(
        DefaultTextStyle.of(tester.element(find.text('القاعات'))).style.color,
        Colors.white,
      );
      expect(
        IconTheme.of(
          tester.element(
            find.descendant(
              of: find.byType(TabBar),
              matching: find.byIcon(Icons.meeting_room_outlined),
            ),
          ),
        ).color,
        Colors.white,
      );
      expect(
        IconTheme.of(
          tester.element(
            find.descendant(
              of: find.byType(TabBar),
              matching: find.byIcon(Icons.person_outline),
            ),
          ),
        ).color,
        Colors.white70,
      );
      expect(
        tester
            .getRect(find.text('القاعات'))
            .overlaps(tester.getRect(find.text('المتحدثون'))),
        isFalse,
      );

      await tester.tap(find.text('المتحدثون'));
      await tester.pumpAndSettle();

      expect(
        DefaultTextStyle.of(tester.element(find.text('المتحدثون'))).style.color,
        Colors.white,
      );
      expect(
        IconTheme.of(
          tester.element(
            find.descendant(
              of: find.byType(TabBar),
              matching: find.byIcon(Icons.person_outline),
            ),
          ),
        ).color,
        Colors.white,
      );
      expect(find.text('لا يوجد متحدثون'), findsOneWidget);
      expect(find.text('إضافة متحدث'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('admin tabs have clear spacing above local-data banner', (
    tester,
  ) async {
    _setScreenshotViewport(tester);
    addTearDown(() => _resetScreenshotViewport(tester));
    await tester.pumpWidget(
      _app(
        const AdminDashboardPage(),
        overrides: [
          currentUserProvider.overrideWith((ref) async => _admin),
          adminUsersProvider.overrideWith((ref) => Stream.value(const [])),
          adminEventsProvider.overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final tabBar = tester.widget<TabBar>(find.byType(TabBar));
    expect(tabBar.labelColor, Colors.white);
    expect(tabBar.unselectedLabelColor, Colors.white70);
    expect(tester.getSize(find.byType(TabBar)).height, 71);
    expect(
      DefaultTextStyle.of(tester.element(find.text('المستخدمون'))).style.color,
      Colors.white,
    );
    expect(
      IconTheme.of(tester.element(find.byIcon(Icons.people_outline))).color,
      Colors.white,
    );
    final tabRect = tester.getRect(find.byType(TabBar));
    final bannerRect = tester.getRect(find.byType(OfflineBanner));
    expect(tabRect.bottom, lessThanOrEqualTo(bannerRect.top));
    expect(find.text('البيانات محفوظة محلياً على هذا الجهاز'), findsOneWidget);
    final layoutError = tester.takeException();
    expect(layoutError, isNull, reason: '$layoutError');
  });

  testWidgets('admin user list reflects updates from the user stream', (
    tester,
  ) async {
    _setScreenshotViewport(tester);
    addTearDown(() => _resetScreenshotViewport(tester));
    final users = StreamController<List<User>>();
    addTearDown(users.close);

    await tester.pumpWidget(
      _app(
        const AdminDashboardPage(),
        overrides: [
          currentUserProvider.overrideWith((ref) async => _admin),
          adminUsersProvider.overrideWith((ref) => users.stream),
          adminEventsProvider.overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pump();
    users.add(const []);
    await tester.pump();
    await tester.pumpAndSettle();

    users.add([
      User(
        id: 'new-user',
        name: 'مستخدم من جهاز آخر',
        email: 'new-user@example.test',
        role: 'organizer',
        createdAt: DateTime.utc(2026, 12, 30),
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('مستخدم من جهاز آخر'), findsOneWidget);
  });

  testWidgets(
    'attendee empty state scrolls with keyboard inset and uses legible status bar',
    (tester) async {
      _setScreenshotViewport(tester, keyboardInset: 280);
      addTearDown(() => _resetScreenshotViewport(tester));
      await tester.pumpWidget(
        _app(
          const OrganizerAttendeesPage(),
          overrides: [
            organizerEventsProvider.overrideWith(
              (ref) async => [_organizerEvent],
            ),
            organizerAttendeesProvider.overrideWith(
              (ref, eventId) async => const <OrganizerAttendee>[],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('لا توجد نتائج'), findsOneWidget);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
      final overlay = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      );
      expect(overlay.value.statusBarColor, AppColors.brand);
      expect(overlay.value.statusBarIconBrightness, Brightness.light);
      expect(overlay.value.statusBarBrightness, Brightness.dark);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('attendees no-events empty state fits screenshot viewport', (
    tester,
  ) async {
    _setScreenshotViewport(tester);
    addTearDown(() => _resetScreenshotViewport(tester));
    await tester.pumpWidget(
      _app(
        const OrganizerAttendeesPage(),
        overrides: [
          organizerEventsProvider.overrideWith((ref) async => const []),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('لا توجد فعاليات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
