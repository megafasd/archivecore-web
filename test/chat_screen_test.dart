import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/screens/chat_screen.dart';
import 'package:rag_chat/state/documents.dart';
import 'package:rag_chat/state/last_chat.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:rag_chat/theme/app_theme.dart';
import 'package:rag_chat/widgets/hud/hud_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_api.dart';

const _longTitle = fakeChatTitle;
typedef _FakeApi = FakeApi;

Document _doc(String id, String status) => Document.fromJson({
  'id': id,
  'filename': '$id.txt',
  'modality': 'text',
  'scope': 'library',
  'status': status,
  'createdAt': '2026-11-01T00:00:00Z',
});

class _Library extends LibraryNotifier {
  _Library(this.docs);
  final List<Document> docs;
  @override
  Future<List<Document>> build() async => docs;
}

Future<(ProviderContainer, GoRouter)> _pump(
  WidgetTester tester, {
  required _FakeApi api,
  String location = '/chat/c1',
  List<Document> docs = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(1440, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiProvider.overrideWithValue(api),
      libraryProvider.overrideWith(() => _Library(docs)),
      healthProvider.overrideWith((_) => Future<Health>.error('offline')),
    ],
  );
  addTearDown(container.dispose);
  final router = GoRouter(
    initialLocation: location,
    routes: [
      GoRoute(path: '/chat', builder: (_, _) => const Scaffold(body: ChatScreen())),
      GoRoute(path: '/chat/:id', builder: (_, s) => Scaffold(body: ChatScreen(conversationId: s.pathParameters['id']))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(theme: AppTheme.light, routerConfig: router),
    ),
  );
  // The persona gem animates forever, so pumpAndSettle never settles.
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return (container, router);
}

Finder get _composer => find.byType(TextField);

/// Unmounts and lets Riverpod's retry timers for failed providers run out,
/// as hud_test does; a pending timer fails the test.
Future<void> _finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 60));
}

void main() {
  group('sources under an answer (Normal mode)', () {
    Map<String, dynamic> cite(int n, String file, String modality, int startMs, {bool cited = false}) => {
      'n': n,
      'chunkId': 'k$n',
      'documentId': 'd-$file',
      'filename': file,
      'modality': modality,
      'startMs': startMs,
      'endMs': startMs < 0 ? -1 : startMs + 20000,
      'similarity': 0.7,
      'snippet': 'excerpt $n of $file',
      'hasFrame': false,
      'cited': cited,
    };
    List<Message> answer(List<Map<String, dynamic>> citations, String text) => [
      Message.fromJson({'id': 'u1', 'role': 'user', 'content': 'Who led the bridge restoration?'}),
      Message.fromJson({'id': 'a1', 'role': 'assistant', 'content': text, 'citations': citations}),
    ];
    const video = 'uat-kestrel-tour.mp4';

    testWidgets('no [n] in the answer: every source it was given, once each, as chips that open it', (tester) async {
      await _pump(
        tester,
        api: _FakeApi(
          history: answer([
            cite(2, video, 'video', 40000),
            cite(1, video, 'video', 20000),
            cite(3, 'notes.txt', 'text', -1),
          ], 'The stone bridge was led by Bartholomew Quince.'),
        ),
      );
      expect(find.text('References'), findsOneWidget);
      // One chip per file, opening that file's best (lowest-numbered) excerpt;
      // the label is the plain filename, the time is in the tooltip.
      expect(find.text(video), findsOneWidget);
      expect(find.byTooltip('Open at 0:20'), findsOneWidget);
      expect(find.byTooltip('Open at 0:40'), findsNothing);
      expect(find.text('notes.txt'), findsOneWidget);
      final chip = tester.widget<ActionChip>(find.ancestor(of: find.text(video), matching: find.byType(ActionChip)));
      expect(chip.onPressed, isNotNull);

      await tester.tap(find.text(video));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('0:20 – 0:40'), findsOneWidget);
      await _finish(tester);
    });

    testWidgets('with [n] in the answer: only the cited sources', (tester) async {
      await _pump(
        tester,
        api: _FakeApi(
          history: answer([
            cite(1, video, 'video', 20000, cited: true),
            cite(2, 'notes.txt', 'text', -1),
          ], 'Bartholomew Quince [1].'),
        ),
      );
      expect(find.text(video), findsOneWidget);
      expect(find.text('notes.txt'), findsNothing);
      await _finish(tester);
    });
  });

  group('a chat that cannot be loaded', () {
    testWidgets('gone (404): explains, offers a new session, and has no composer', (tester) async {
      final api = _FakeApi(messagesError: ApiException(404, 'conversation c9 not found'));
      final (container, router) = await _pump(tester, api: api, location: '/chat/c9');
      container.read(lastChatProvider.notifier).set('c9');

      expect(find.text('This chat no longer exists'), findsOneWidget);
      expect(find.textContaining('conversation c9 not found'), findsNothing);
      expect(_composer, findsNothing);
      expect(find.text('QUERIES:'), findsNothing);

      await tester.tap(find.text('New session'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(router.routerDelegate.currentConfiguration.uri.path, '/chat');
      expect(container.read(lastChatProvider), isNull);
      expect(_composer, findsOneWidget);
      await _finish(tester);
    });

    testWidgets('other errors: keep the message and offer to retry', (tester) async {
      final api = _FakeApi(messagesError: ApiException(503, 'service layer unavailable'));
      await _pump(tester, api: api);

      expect(find.text('Could not load this chat'), findsOneWidget);
      expect(find.text('service layer unavailable'), findsOneWidget);
      expect(_composer, findsNothing);

      api.messagesError = null;
      final loads = api.messageLoads;
      await tester.tap(find.text('Retry'));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(api.messageLoads, greaterThan(loads));
      expect(find.text('Could not load this chat'), findsNothing);
      expect(_composer, findsOneWidget);
      await _finish(tester);
    });

    testWidgets('a chat that loads keeps its composer', (tester) async {
      await _pump(tester, api: _FakeApi());
      expect(_composer, findsOneWidget);
      await _finish(tester);
    });
  });

  testWidgets('session titles show two lines, and the whole title on hover', (tester) async {
    await _pump(tester, api: _FakeApi());
    final title = tester.widget<Text>(find.text(_longTitle));
    expect(title.maxLines, 2);
    expect(find.byTooltip(_longTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _finish(tester);
  });

  group('archive counter', () {
    test('counts what the library counts, and how many are ready when that differs', () {
      expect(archiveCount(const []), '0 ITEMS');
      expect(archiveCount([_doc('a', 'ready')]), '1 ITEM');
      expect(archiveCount([_doc('a', 'ready'), _doc('b', 'ready')]), '2 ITEMS');
      expect(archiveCount([_doc('a', 'ready'), _doc('b', 'failed'), _doc('c', 'embedding')]), '1/3 READY');
    });

    testWidgets('shows in the header', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            libraryProvider.overrideWith(() => _Library([_doc('a', 'ready'), _doc('b', 'failed')])),
            healthProvider.overrideWith((_) => Future<Health>.error('offline')),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(body: HudHeader(location: '/library', conversationId: null, onShowHealth: () {})),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.textContaining('1/2 READY', findRichText: true), findsOneWidget);
      await _finish(tester);
    });
  });
}
