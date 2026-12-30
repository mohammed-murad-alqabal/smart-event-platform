import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/design/presentation/pages/live_design_pages.dart';

final _testUser = User(
  id: 'settings-user',
  name: 'مستخدم تجريبي',
  email: 'settings@example.test',
  role: 'organizer',
  createdAt: DateTime.utc(2026, 1, 1),
);

class _InteractiveNotificationsNotifier
    extends NotificationPreferencesController {
  _InteractiveNotificationsNotifier(this.value);

  bool value;
  bool? lastChangedValue;

  @override
  Future<bool> build() async => value;

  @override
  Future<void> setEnabled(bool enabled) async {
    lastChangedValue = enabled;
    value = enabled;
    state = AsyncData(enabled);
  }
}

class _RetryingNotificationsNotifier extends NotificationPreferencesController {
  _RetryingNotificationsNotifier(this.attempts);

  final List<int> attempts;

  @override
  Future<bool> build() async {
    attempts[0]++;
    if (attempts[0] == 1) throw StateError('Unable to load preferences');
    return false;
  }
}

class _FixedAuthNotifier extends AuthController {
  @override
  Future<User?> build() async => _testUser;
}

Widget _settingsApp({
  required NotificationPreferencesController Function() notifications,
}) => ProviderScope(
  overrides: [
    notificationsEnabledProvider.overrideWith(notifications),
    currentUserProvider.overrideWith((ref) async => _testUser),
    authControllerProvider.overrideWith(_FixedAuthNotifier.new),
  ],
  child: MaterialApp(
    theme: AppTheme.light(),
    home: const Directionality(
      textDirection: TextDirection.rtl,
      child: SettingsPage(),
    ),
  ),
);

void main() {
  testWidgets('settings exposes local data and persists notification toggle', (
    tester,
  ) async {
    final notifier = _InteractiveNotificationsNotifier(false);
    await tester.pumpWidget(_settingsApp(notifications: () => notifier));
    await tester.pumpAndSettle();

    expect(find.text('بياناتك محفوظة محلياً'), findsOneWidget);
    expect(find.text('مستخدم تجريبي'), findsOneWidget);
    expect(find.textContaining('منظم'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    expect(notifier.lastChangedValue, isTrue);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
  });

  testWidgets('settings shows notification load failure and reload action', (
    tester,
  ) async {
    final attempts = <int>[0];
    await tester.pumpWidget(
      _settingsApp(
        notifications: () => _RetryingNotificationsNotifier(attempts),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('تعذر تحميل إعداد التذكيرات'), findsOneWidget);
    expect(find.text('إعادة القراءة'), findsOneWidget);

    await tester.tap(find.text('إعادة القراءة'));
    await tester.pumpAndSettle();

    expect(attempts.single, 2);
    expect(find.byType(Switch), findsOneWidget);
  });
}
