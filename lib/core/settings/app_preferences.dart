import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../cloud/cloud_feature_flags.dart';

enum AppThemeChoice { system, light, dark }

abstract final class AppFontFamilies {
  static const arabic = 'NotoSansArabic';
  static const roboto = 'Roboto';
}

final class AppPreferences {
  const AppPreferences({
    this.theme = AppThemeChoice.system,
    this.textScale = 1,
    this.fontFamily = AppFontFamilies.arabic,
    required this.syncEnabled,
    this.lastSyncAt,
  });

  final AppThemeChoice theme;
  final double textScale;
  final String fontFamily;
  final bool syncEnabled;
  final DateTime? lastSyncAt;

  ThemeMode get themeMode => switch (theme) {
    AppThemeChoice.system => ThemeMode.system,
    AppThemeChoice.light => ThemeMode.light,
    AppThemeChoice.dark => ThemeMode.dark,
  };

  AppPreferences copyWith({
    AppThemeChoice? theme,
    double? textScale,
    String? fontFamily,
    bool? syncEnabled,
    DateTime? lastSyncAt,
  }) => AppPreferences(
    theme: theme ?? this.theme,
    textScale: textScale ?? this.textScale,
    fontFamily: fontFamily ?? this.fontFamily,
    syncEnabled: syncEnabled ?? this.syncEnabled,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
  );
}

final class AppPreferencesStore {
  const AppPreferencesStore();

  static const _themeKey = 'app_theme_choice';
  static const _textScaleKey = 'app_text_scale';
  static const _fontFamilyKey = 'app_font_family';
  static const _syncEnabledKey = 'app_sync_enabled';
  static const _lastSyncAtKey = 'app_last_sync_at';

  Future<AppPreferences> read() async {
    final preferences = await SharedPreferences.getInstance();
    final themeName = preferences.getString(_themeKey);
    final theme = AppThemeChoice.values.firstWhere(
      (choice) => choice.name == themeName,
      orElse: () => AppThemeChoice.system,
    );
    final savedFont = preferences.getString(_fontFamilyKey);
    final fontFamily = savedFont == AppFontFamilies.roboto
        ? AppFontFamilies.roboto
        : AppFontFamilies.arabic;
    final lastSyncValue = preferences.getString(_lastSyncAtKey);
    final lastSyncAt = lastSyncValue == null
        ? null
        : DateTime.tryParse(lastSyncValue)?.toUtc();

    return AppPreferences(
      theme: theme,
      textScale: _validTextScale(preferences.getDouble(_textScaleKey)),
      fontFamily: fontFamily,
      syncEnabled:
          CloudFeatureFlags.syncEnabled &&
          (preferences.getBool(_syncEnabledKey) ??
              CloudFeatureFlags.syncEnabled),
      lastSyncAt: lastSyncAt,
    );
  }

  Future<void> save(AppPreferences value) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_themeKey, value.theme.name);
    await preferences.setDouble(
      _textScaleKey,
      _validTextScale(value.textScale),
    );
    await preferences.setString(_fontFamilyKey, value.fontFamily);
    await preferences.setBool(
      _syncEnabledKey,
      CloudFeatureFlags.syncEnabled && value.syncEnabled,
    );
    final lastSyncAt = value.lastSyncAt;
    if (lastSyncAt == null) {
      await preferences.remove(_lastSyncAtKey);
    } else {
      await preferences.setString(
        _lastSyncAtKey,
        lastSyncAt.toUtc().toIso8601String(),
      );
    }
  }

  static double _validTextScale(double? value) =>
      value != null && value >= 0.85 && value <= 1.3 ? value : 1;
}
