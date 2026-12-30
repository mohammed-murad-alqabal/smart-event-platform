import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../lib/core/settings/app_preferences.dart';

void main() {
  late AppPreferencesStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = const AppPreferencesStore();
  });

  test('persists and restores appearance and sync preferences', () async {
    final syncTime = DateTime.utc(2026, 12, 30, 17, 15);
    await store.save(
      AppPreferences(
        theme: AppThemeChoice.dark,
        textScale: 1.15,
        fontFamily: AppFontFamilies.roboto,
        syncEnabled: false,
        lastSyncAt: syncTime,
      ),
    );

    final restored = await store.read();

    expect(restored.theme, AppThemeChoice.dark);
    expect(restored.themeMode, ThemeMode.dark);
    expect(restored.textScale, 1.15);
    expect(restored.fontFamily, AppFontFamilies.roboto);
    expect(restored.syncEnabled, isFalse);
    expect(restored.lastSyncAt, syncTime);
  });

  test('uses system appearance and the available sync default', () async {
    final restored = await store.read();

    expect(restored.theme, AppThemeChoice.system);
    expect(restored.themeMode, ThemeMode.system);
    expect(restored.textScale, 1);
    expect(restored.fontFamily, AppFontFamilies.arabic);
  });
}
