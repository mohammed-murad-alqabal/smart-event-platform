import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../../../lib/core/settings/app_preferences.dart';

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

class _InteractiveAppPreferencesController extends AppPreferencesController {
  AppPreferences value = const AppPreferences(syncEnabled: true);

  @override
  Future<AppPreferences> build() async => value;

  @override
  Future<void> savePreferences(AppPreferences preferences) async {
    value = preferences;
    state = AsyncData(preferences);
  }
}

class _FixedAuthNotifier extends AuthController {
  @override
  Future<User?> build() async => _testUser;
}

Widget _settingsApp({
  required NotificationPreferencesController Function() notifications,
  required AppPreferencesController Function() preferences,
}) => ProviderScope(
  overrides: [
    notificationsEnabledProvider.overrideWith(notifications),
    appPreferencesProvider.overrideWith(preferences),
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
    await tester.pumpWidget(
      _settingsApp(
        notifications: () => notifier,
        preferences: _InteractiveAppPreferencesController.new,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('تذكيرات الفعاليات والجلسات'),
      240,
    );
    await tester.pumpAndSettle();
    final notificationTile = find.widgetWithText(
      SwitchListTile,
      'تذكيرات الفعاليات والجلسات',
    );
    await tester.tap(notificationTile);
    await tester.pumpAndSettle();

    expect(notifier.lastChangedValue, isTrue);
    expect(
      tester
          .widget<Switch>(
            find.descendant(
              of: notificationTile,
              matching: find.byType(Switch),
            ),
          )
          .value,
      isTrue,
    );

    await tester.scrollUntilVisible(find.text('بياناتك محفوظة محلياً'), 240);
    await tester.pumpAndSettle();
    expect(find.text('بياناتك محفوظة محلياً'), findsOneWidget);
    expect(find.text('مستخدم تجريبي'), findsOneWidget);
    expect(find.textContaining('منظم'), findsOneWidget);
  });

  testWidgets('settings shows notification load failure and reload action', (
    tester,
  ) async {
    final attempts = <int>[0];
    await tester.pumpWidget(
      _settingsApp(
        notifications: () => _RetryingNotificationsNotifier(attempts),
        preferences: _InteractiveAppPreferencesController.new,
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('تعذر تحميل إعداد التذكيرات'),
      240,
    );
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل إعداد التذكيرات'), findsOneWidget);
    expect(find.text('إعادة القراءة'), findsOneWidget);

    await tester.tap(find.text('إعادة القراءة'));
    await tester.pumpAndSettle();

    expect(attempts.single, 2);
    expect(
      find.descendant(
        of: find.widgetWithText(SwitchListTile, 'تذكيرات الفعاليات والجلسات'),
        matching: find.byType(Switch),
      ),
      findsOneWidget,
    );
  });

  testWidgets('settings updates theme, font, and text scale preferences', (
    tester,
  ) async {
    final preferences = _InteractiveAppPreferencesController();
    await tester.pumpWidget(
      _settingsApp(
        notifications: () => _InteractiveNotificationsNotifier(false),
        preferences: () => preferences,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byType(DropdownButtonFormField<AppThemeChoice>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('داكن').last);
    await tester.pumpAndSettle();
    expect(preferences.value.theme, AppThemeChoice.dark);

    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Roboto').last);
    await tester.pumpAndSettle();
    expect(preferences.value.fontFamily, AppFontFamilies.roboto);

    await tester.tap(find.byType(DropdownButtonFormField<double>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('كبير').last);
    await tester.pumpAndSettle();
    expect(preferences.value.textScale, 1.15);

    await tester.scrollUntilVisible(
      find.text('مزامنة البيانات مع Firebase'),
      240,
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.widgetWithText(SwitchListTile, 'مزامنة البيانات مع Firebase'),
    );
    await tester.pumpAndSettle();
    expect(preferences.value.syncEnabled, isFalse);
  });
}
