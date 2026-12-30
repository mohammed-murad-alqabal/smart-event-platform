import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_theme.dart';
import '../../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../../../lib/features/design/presentation/pages/splash_page.dart';

void main() {
  testWidgets('splash animates the hero logo for the configured minimum time', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var animationComplete = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: SplashPage(onAnimationComplete: () => animationComplete = true),
      ),
    );

    final logo = find.byKey(const ValueKey('splash-logo-scale'));
    expect(tester.widget<ScaleTransition>(logo).scale.value, lessThan(1));
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.widget<ScaleTransition>(logo).scale.value, greaterThan(1));
    expect(animationComplete, isFalse);
    expect(tester.takeException(), isNull);

    await tester.pump(const Duration(milliseconds: 2899));
    expect(tester.widget<ScaleTransition>(logo).scale.value, 1);
    expect(animationComplete, isFalse);
    await tester.pump(const Duration(milliseconds: 20));
    expect(animationComplete, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('splash respects reduced-motion accessibility preference', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const SplashPage(),
        ),
      ),
    );
    await tester.pump();

    expect(
      tester
          .widget<ScaleTransition>(
            find.byKey(const ValueKey('splash-logo-scale')),
          )
          .scale
          .value,
      1,
    );
    expect(
      tester
          .widget<FadeTransition>(
            find.byKey(const ValueKey('splash-logo-fade')),
          )
          .opacity
          .value,
      1,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'startup splash waits for readiness and fades out after its motion',
    (tester) async {
      tester.view
        ..physicalSize = const Size(390, 844)
        ..devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      Widget buildHost({required bool ready}) => MaterialApp(
        home: SplashStartupTransition(
          ready: ready,
          child: const Scaffold(body: Center(child: Text('Ready content'))),
        ),
      );

      await tester.pumpWidget(buildHost(ready: false));
      expect(find.text('Ready content'), findsNothing);
      expect(find.byType(SplashPage), findsNothing);
      expect(find.byKey(const ValueKey('splash-logo-scale')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 3650));
      await tester.pump();
      expect(find.text('Ready content'), findsNothing);

      await tester.pumpWidget(buildHost(ready: true));
      expect(find.text('Ready content'), findsNothing);
      await tester.pumpAndSettle();

      expect(find.text('Ready content'), findsOneWidget);
      expect(find.byKey(const ValueKey('splash-logo-scale')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('startup splash skips motion when reduced motion is enabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: SplashStartupTransition(
            ready: true,
            child: const Scaffold(body: Center(child: Text('Ready content'))),
          ),
        ),
      ),
    );

    expect(find.text('Ready content'), findsOneWidget);
    expect(find.byKey(const ValueKey('splash-logo-scale')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
