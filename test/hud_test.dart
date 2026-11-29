import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/models/personality.dart';
import 'package:rag_chat/screens/matrix_sidebar.dart';
import 'package:rag_chat/state/chat.dart';
import 'package:rag_chat/state/documents.dart';
import 'package:rag_chat/state/prompts.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:rag_chat/theme/app_theme.dart';
import 'package:rag_chat/widgets/hud/hud.dart';
import 'package:shared_preferences/shared_preferences.dart';

Document _doc(String id, {String status = 'ready', String scope = 'library', int day = 1}) => Document.fromJson({
  'id': id,
  'filename': '$id.txt',
  'modality': 'text',
  'scope': scope,
  'status': status,
  'createdAt': '2026-11-${day.toString().padLeft(2, '0')}T00:00:00Z',
});

/// No network for the knowledge base or health checks.
class _EmptyLibrary extends LibraryNotifier {
  @override
  Future<List<Document>> build() async => const [];
}

Future<ProviderContainer> _pumpSidebar(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      libraryProvider.overrideWith(_EmptyLibrary.new),
      healthProvider.overrideWith((_) => Future<Health>.error('offline')),
    ],
  );
  addTearDown(container.dispose);
  tester.view.physicalSize = const Size(1400, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox(width: 360, child: MatrixSidebar())),
      ),
    ),
  );
  await tester.pump();
  return container;
}

void main() {
  test('VisionHud matches the theme brightness', () {
    expect(AppTheme.light.extension<VisionHud>()!.dark, isFalse);
    expect(AppTheme.dark.extension<VisionHud>()!.dark, isTrue);
    expect(AppTheme.light.colorScheme.surface, const Color(0xFFF4F7F9));
    expect(AppTheme.dark.colorScheme.surface, const Color(0xFF0A0B0E));
  });

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets('HudFrame and the grid paint (${theme.brightness.name})', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const GridBackground(child: Center(child: HudFrame(child: Text('panel')))),
        ),
      );
      expect(find.text('panel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('construct grid marks the active personality and switches on tap', (tester) async {
    final container = await _pumpSidebar(tester);
    expect(find.text('STANDARD CORE'), findsOneWidget);
    await tester.tap(find.text('ULTRON'));
    await tester.pump();
    expect(container.read(settingsProvider).personality, Personality.ultron);
    // Let the toast finish and the provider retry timers run out.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('empty archive offers to add material', (tester) async {
    await _pumpSidebar(tester);
    expect(find.text('NO FRAGMENTS — ADD MATERIAL IN ARCHIVE'), findsOneWidget);
    expect(find.text('READY FOR SYNTHESIS'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  });

  test('fragments: this chat first, then the library, newest first, ready only, max 4', () {
    final out = recentFragments(
      attached: [_doc('a1', scope: 'conversation', day: 1), _doc('a2', scope: 'conversation', status: 'embedding', day: 9)],
      library: [_doc('l1', day: 2), _doc('l2', day: 5), _doc('l3', day: 4), _doc('l4', day: 3), _doc('l5', status: 'failed', day: 8)],
    );
    expect(out.map((d) => d.id), ['a1', 'l2', 'l3', 'l4']);
  });

  test('the prompt outbox hands a message over once', () {
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(promptOutboxProvider.notifier).send('Summarize Band.');
    expect(c.read(promptOutboxProvider), 'Summarize Band.');
    expect(c.read(promptOutboxProvider.notifier).take(), 'Summarize Band.');
    expect(c.read(promptOutboxProvider), isNull);
  });

  test('every personality has a greeting, placeholder and starter without franchise names', () {
    const banned = ['stark', 'wakanda', 'westview', 's.w.o.r.d', 'avengers', 'mind stone', 'jarvis', 'j.a.r.v.i.s'];
    for (final p in Personality.values) {
      expect(p.starter, isNotEmpty);
      final copy = [p.greeting, p.placeholder, p.tagline, p.starter].join(' ').toLowerCase();
      for (final w in banned) {
        expect(copy, isNot(contains(w)), reason: '${p.id} mentions $w');
      }
    }
  });

  testWidgets('the pulsing gem glows but never changes size', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Center(child: Gem(size: 14, border: Colors.white, glow: Colors.amber, pulse: true)),
      ),
    );
    final size = tester.getSize(find.byType(Gem));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.getSize(find.byType(Gem)), size);
      for (final t in tester.widgetList<Transform>(find.descendant(of: find.byType(Gem), matching: find.byType(Transform)))) {
        // Only the 45 degree rotation; no scale component.
        expect(t.transform.getMaxScaleOnAxis(), closeTo(1, 1e-9));
      }
    }
  });
}
