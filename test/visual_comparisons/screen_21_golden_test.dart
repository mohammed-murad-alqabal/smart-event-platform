import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../helpers/load_app_fonts.dart';

/// Explicit, local-only fixture values. No device permissions, camera, or
/// Firebase/network state is used by this visual comparison.
const _localNotificationsFixture = false;
const _pushNotificationsFixture = false;

class _FixedNotificationsNotifier extends NotificationPreferencesController {
  _FixedNotificationsNotifier(this.value);
  final bool value;

  @override
  Future<bool> build() async => value;
}

class _FixedPushNotifier extends PushNotificationsController {
  _FixedPushNotifier(this.value);
  final bool value;

  @override
  Future<bool> build() async => value;
}

class _FixedAuthNotifier extends AuthController {
  @override
  Future<User?> build() async => null;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('screen 21 Settings production page golden', (tester) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsEnabledProvider.overrideWith(
            () => _FixedNotificationsNotifier(_localNotificationsFixture),
          ),
          pushNotificationsEnabledProvider.overrideWith(
            () => _FixedPushNotifier(_pushNotificationsFixture),
          ),
          currentUserProvider.overrideWith((ref) async => null),
          authControllerProvider.overrideWith(_FixedAuthNotifier.new),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: SettingsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(SettingsPage), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../goldens/visual_screen_21.png'),
    );
  });
}
