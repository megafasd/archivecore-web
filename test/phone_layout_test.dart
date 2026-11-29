import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/screens/library_screen.dart';
import 'package:rag_chat/state/documents.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:rag_chat/theme/app_theme.dart';
import 'package:rag_chat/widgets/hud/hud_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_api.dart';

/// No network for the knowledge base or health checks.
class _EmptyLibrary extends LibraryNotifier {
  @override
  Future<List<Document>> build() async => const [];
}

/// Pumps [child] at [width] logical pixels. A layout overflow fails the test.
/// The header loads the open chat (Purge needs one that exists): [api] serves
/// it, by default as a chat that loads.
Future<void> _pumpAt(WidgetTester tester, double width, Widget child, {FakeApi? api}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiProvider.overrideWithValue(api ?? FakeApi()),
        libraryProvider.overrideWith(_EmptyLibrary.new),
        healthProvider.overrideWith((_) => Future<Health>.error('offline')),
      ],
      child: MaterialApp(theme: AppTheme.light, home: Scaffold(body: child)),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
}

/// Unmounts and lets Riverpod's retry timers for a failed chat run out.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 60));
}

FakeApi _gone() => FakeApi(messagesError: ApiException(404, 'conversation c1 not found'));

Widget _header() => HudHeader(
  location: '/chat/c1',
  conversationId: 'c1',
  onOpenSessions: () {},
  onOpenMatrix: () {},
  onShowHealth: () {},
);

/// The header's emblem animates forever, so pumpAndSettle never settles.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('phone header fits, and Purge is in the More menu with its confirmation', (tester) async {
    await _pumpAt(tester, 390, _header());
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Delete this chat'), findsNothing);

    await tester.tap(find.byTooltip('More'));
    await _settle(tester);
    expect(find.text('Developer mode'), findsOneWidget);
    expect(find.text('Switch visual mode'), findsOneWidget);
    await tester.tap(find.text('Purge this chat'));
    await _settle(tester);
    expect(find.text('PURGE SESSION?'), findsOneWidget);
  });

  testWidgets('phone header outside a chat offers no Purge', (tester) async {
    await _pumpAt(
      tester,
      390,
      HudHeader(location: '/library', conversationId: null, onShowHealth: () {}),
    );
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('More'));
    await _settle(tester);
    expect(find.text('Purge this chat'), findsNothing);
  });

  testWidgets('wide header keeps every pill inline', (tester) async {
    await _pumpAt(tester, 1440, _header());
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('More'), findsNothing);
    expect(find.byTooltip('Delete this chat'), findsOneWidget);
    expect(find.byTooltip('Developer mode'), findsOneWidget);
  });

  testWidgets('no Purge for a chat that no longer exists, wide or phone', (tester) async {
    await _pumpAt(tester, 1440, _header(), api: _gone());
    expect(find.byTooltip('Delete this chat'), findsNothing);
    expect(find.byTooltip('Developer mode'), findsOneWidget);

    await _pumpAt(tester, 390, _header(), api: _gone());
    await tester.tap(find.byTooltip('More'));
    await _settle(tester);
    expect(find.text('Developer mode'), findsOneWidget);
    expect(find.text('Purge this chat'), findsNothing);
    await _finish(tester);
  });

  testWidgets('phone library tile wraps a long name and keeps actions in a menu', (tester) async {
    final doc = Document.fromJson({
      'id': 'd1',
      'filename': 'quarterly-onboarding-call-recording-final.wav',
      'modality': 'audio',
      'scope': 'library',
      'status': 'ready',
      'chunkCount': 3,
      'durationMs': 61000,
      'sizeBytes': 2048,
      'createdAt': '2026-11-01T00:00:00Z',
    });
    await _pumpAt(tester, 390, ListView(children: [DocumentTile(doc)]));
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Delete'), findsNothing);
    final title = tester.widget<Text>(find.text(doc.filename));
    expect(title.maxLines, 2);

    await tester.tap(find.byTooltip('Actions'));
    await tester.pumpAndSettle();
    expect(find.text('Reindex'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });
}
