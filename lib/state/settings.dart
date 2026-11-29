import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/personality.dart';

class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.light,
    this.personality = Personality.neutral,
    this.developerMode = false,
  });

  final ThemeMode themeMode;
  final Personality personality;

  /// Shows retrieval details: the context panel, [n] markers and source chips.
  final bool developerMode;

  AppSettings copyWith({ThemeMode? themeMode, Personality? personality, bool? developerMode}) => AppSettings(
    themeMode: themeMode ?? this.themeMode,
    personality: personality ?? this.personality,
    developerMode: developerMode ?? this.developerMode,
  );
}

/// Overridden in `main` with the instance loaded before the first frame.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (_) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

const _kThemeMode = 'themeMode';
const _kPersonality = 'personality';
const _kDeveloperMode = 'developerMode';

class SettingsNotifier extends Notifier<AppSettings> {
  SharedPreferences get _prefs => ref.read(sharedPreferencesProvider);

  @override
  AppSettings build() {
    final p = ref.watch(sharedPreferencesProvider);
    return AppSettings(
      themeMode: p.getString(_kThemeMode) == 'dark' ? ThemeMode.dark : ThemeMode.light,
      personality: Personality.fromId(p.getString(_kPersonality)),
      developerMode: p.getBool(_kDeveloperMode) ?? false,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await _prefs.setString(_kThemeMode, mode == ThemeMode.dark ? 'dark' : 'light');
  }

  Future<void> setPersonality(Personality p) async {
    state = state.copyWith(personality: p);
    await _prefs.setString(_kPersonality, p.id);
  }

  Future<void> setDeveloperMode(bool on) async {
    state = state.copyWith(developerMode: on);
    await _prefs.setBool(_kDeveloperMode, on);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
