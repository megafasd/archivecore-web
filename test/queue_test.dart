import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/models/personality.dart';
import 'package:rag_chat/state/chat.dart';
import 'package:rag_chat/state/documents.dart';
import 'package:rag_chat/state/prompts.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Document _doc(String id, {String status = 'ready', String scope = 'conversation', int day = 1}) => Document.fromJson({
  'id': id,
  'filename': '$id.mp3',
  'modality': 'audio',
  'scope': scope,
  'status': status,
  'createdAt': '2026-11-${day.toString().padLeft(2, '0')}T00:00:00Z',
});

/// The server, without HTTP. (Implements ApiClient: its constructor creates a
/// browser-only HTTP client.)
class _FakeApi implements ApiClient {
  _FakeApi(this.attached);
  List<Document> attached;
  final events = StreamController<SseEvent>();
  /// Each sent message as "text | attachment ids".
  final sent = <String>[];

  /// When set, sendMessage streams these events instead of a plain "done".
  Stream<SseEvent>? answer;

  @override
  Future<List<Conversation>> conversations() async => const [];

  /// How long loading the history takes (a new chat's first message races it).
  Duration historyDelay = Duration.zero;

  @override
  Future<List<Message>> messages(String conversationId) async {
    await Future<void>.delayed(historyDelay);
    return const [];
  }

  @override
  Future<List<Document>> attachments(String conversationId) async => attached;

  @override
  Stream<SseEvent> documentEvents(String id) => events.stream;

  @override
  Future<Document> document(String id) async => _doc(id);

  @override
  Stream<SseEvent> sendMessage(
    String conversationId,
    String content, {
    List<String> attachmentIds = const [],
    String personality = 'neutral',
  }) {
    sent.add('$content | ${attachmentIds.join(',')}');
    if (answer != null) return answer!;
    return Stream.fromIterable([
      SseEvent('done', {
        'message': {'id': 'a1', 'role': 'assistant', 'content': 'ok', 'citations': []},
        'usage': {'estimatedPromptTokens': 0},
      }),
    ]);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

Future<(ProviderContainer, _FakeApi)> _setup() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final api = _FakeApi([_doc('d1', status: 'embedding')]);
  final c = ProviderContainer(
    overrides: [apiProvider.overrideWithValue(api), sharedPreferencesProvider.overrideWithValue(prefs)],
  );
  addTearDown(c.dispose);
  return (c, api);
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  test('a queued message is sent once its attachment is ready, even with the chat closed', () async {
    final (c, api) = await _setup();
    // The chat is on screen: it watches its attachments and state.
    final screenFiles = c.listen(attachmentsProvider('c1'), (_, _) {});
    final screenChat = c.listen(chatProvider('c1'), (_, _) {});
    await c.read(chatProvider('c1').future);
    await c.read(attachmentsProvider('c1').future);

    await c.read(chatProvider('c1').notifier).sendWhenReady('what is this song about?');
    expect(c.read(chatProvider('c1')).value?.queued, 'what is this song about?');
    expect(c.read(chatProvider('c1')).value?.queuedFor, ['d1.mp3']);
    expect(api.sent, isEmpty);

    // The user switches to another chat: the screen stops watching.
    screenFiles.close();
    screenChat.close();
    await _settle();

    // Processing finishes while the chat is off screen.
    api.events.add(SseEvent('status', {'status': 'ready'}));
    await api.events.close();
    await _settle();

    expect(api.sent, ['what is this song about? | d1']);
    expect(c.read(chatProvider('c1')).value?.queued, isNull);
  });

  test('cancelling a queued message hands it back and sends nothing', () async {
    final (c, api) = await _setup();
    final screenFiles = c.listen(attachmentsProvider('c1'), (_, _) {});
    addTearDown(screenFiles.close);
    await c.read(chatProvider('c1').future);
    await c.read(attachmentsProvider('c1').future);

    await c.read(chatProvider('c1').notifier).sendWhenReady('hello');
    expect(c.read(chatProvider('c1').notifier).cancelQueued(), 'hello');
    expect(c.read(chatProvider('c1')).value?.queued, isNull);

    api.events.add(SseEvent('status', {'status': 'ready'}));
    await api.events.close();
    await _settle();
    expect(api.sent, isEmpty);
  });

  test('a message with no pending attachment is sent at once', () async {
    final (c, api) = await _setup();
    api.attached = [];
    await c.read(chatProvider('c1').future);
    await c.read(chatProvider('c1').notifier).sendWhenReady('hi');
    expect(api.sent, ['hi | ']);
  });

  test("a new chat's first message survives its history finishing loading", () async {
    final (c, api) = await _setup();
    api.attached = [];
    api.historyDelay = const Duration(milliseconds: 60);
    final events = StreamController<SseEvent>();
    api.answer = events.stream;
    final chat = c.listen(chatProvider('c1'), (_, _) {});
    addTearDown(chat.close);

    // Sent straight away, while the (empty) history is still loading.
    final sending = c.read(chatProvider('c1').notifier).sendWhenReady('first question');
    await Future<void>.delayed(const Duration(milliseconds: 120));
    final mid = c.read(chatProvider('c1')).value;
    expect(mid?.messages.map((m) => m.content), ['first question', '']);
    expect(mid?.sending, isTrue);

    await events.close();
    await sending;
  });

  test('suggesting covers the gap between the answer and its follow-ups', () async {
    final (c, api) = await _setup();
    api.attached = [];
    final events = StreamController<SseEvent>();
    api.answer = events.stream;
    final chat = c.listen(chatProvider('c1'), (_, _) {});
    addTearDown(chat.close);
    await c.read(chatProvider('c1').future);

    final sending = c.read(chatProvider('c1').notifier).sendWhenReady('q');
    events.add(SseEvent('done', {
      'message': {'id': 'a1', 'role': 'assistant', 'content': 'ok', 'citations': []},
      'usage': {'estimatedPromptTokens': 0},
    }));
    await _settle();
    expect(c.read(chatProvider('c1')).value?.sending, isFalse);
    expect(c.read(chatProvider('c1')).value?.suggesting, isTrue);
    expect(c.read(chatProvider('c1')).value?.suggestions, isEmpty);

    events.add(SseEvent('suggestions', {'items': ['Next?']}));
    await _settle();
    expect(c.read(chatProvider('c1')).value?.suggesting, isFalse);
    expect(c.read(chatProvider('c1')).value?.suggestions, ['Next?']);
    await events.close();
    await sending;
  });

  test('suggesting ends with the stream when no follow-ups come', () async {
    final (c, api) = await _setup();
    api.attached = [];
    await c.read(chatProvider('c1').future);
    await c.read(chatProvider('c1').notifier).sendWhenReady('q');
    expect(c.read(chatProvider('c1')).value?.suggesting, isFalse);
    expect(c.read(chatProvider('c1')).value?.suggestions, isEmpty);
  });

  group('starterPrompts', () {
    test('leaves out what this chat already asked, however it was typed', () {
      final out = starterPrompts(
        attached: [_doc('song', day: 2)],
        library: [_doc('policy', scope: 'library', day: 5)],
        personality: Personality.vision,
        asked: ['summarize SONG.mp3', '  What connects these items  '],
      );
      expect(out, ['What are the key points of policy.mp3?']);
    });

    test('never asks about the archive list', () {
      for (final p in Personality.values) {
        final out = starterPrompts(
          attached: [_doc('song', day: 2)],
          library: [_doc('policy', scope: 'library', day: 5)],
          personality: p,
        );
        expect(out, isNot(contains('What have I shared?')));
      }
    });

    test('is empty when everything was asked', () {
      expect(
        starterPrompts(
          attached: const [],
          library: const [],
          personality: Personality.edith,
          asked: ['What can you help me with?', Personality.edith.starter],
        ),
        isEmpty,
      );
    });

    test('names real items, this chat first, plus the personality starter', () {
      final out = starterPrompts(
        attached: [_doc('song', day: 2)],
        library: [_doc('policy', scope: 'library', day: 5), _doc('old', scope: 'library', day: 1)],
        personality: Personality.vision,
      );
      expect(out, [
        'Summarize song.mp3',
        'What are the key points of policy.mp3?',
        Personality.vision.starter,
      ]);
    });

    test('with nothing shared, offers help and the personality starter', () {
      expect(starterPrompts(attached: const [], library: const [], personality: Personality.edith), [
        'What can you help me with?',
        Personality.edith.starter,
      ]);
    });

    test('skips items still processing', () {
      final out = starterPrompts(
        attached: [_doc('wip', status: 'embedding')],
        library: [_doc('policy', scope: 'library')],
        personality: Personality.neutral,
      );
      expect(out, ['Summarize policy.mp3', Personality.neutral.starter]);
    });
  });
}
