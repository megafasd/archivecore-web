import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/models/personality.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container([Map<String, Object> saved = const {}]) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('defaults to light, neutral and Normal mode', () async {
    final s = (await _container()).read(settingsProvider);
    expect(s.themeMode, ThemeMode.light);
    expect(s.personality, Personality.neutral);
    expect(s.developerMode, isFalse);
  });

  test('changes are saved and read back', () async {
    final c = await _container();
    final n = c.read(settingsProvider.notifier);
    await n.setThemeMode(ThemeMode.dark);
    await n.setPersonality(Personality.ultron);
    await n.setDeveloperMode(true);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('themeMode'), 'dark');
    expect(prefs.getString('personality'), 'ultron');
    expect(prefs.getBool('developerMode'), isTrue);

    // A fresh app start reads the saved values.
    final reloaded = (await _container({
      'themeMode': 'dark',
      'personality': 'ultron',
      'developerMode': true,
    })).read(settingsProvider);
    expect(reloaded.themeMode, ThemeMode.dark);
    expect(reloaded.personality, Personality.ultron);
    expect(reloaded.developerMode, isTrue);
  });

  test('an unknown saved personality falls back to neutral', () async {
    final s = (await _container({'personality': 'loki'})).read(settingsProvider);
    expect(s.personality, Personality.neutral);
  });
}
