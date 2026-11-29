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

  /// applyCorrections as sent with each message.
  final applyFlags = <bool>[];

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
    bool applyCorrections = false,
  }) {
    sent.add('$content | ${attachmentIds.join(',')}');
    applyFlags.add(applyCorrections);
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

Future<(ProviderContainer, _FakeApi)> _setup({bool developerMode = false}) async {
  SharedPreferences.setMockInitialValues({'developerMode': developerMode});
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

  test('a queued message whose attachment fails is held, not sent, until sent anyway', () async {
    final (c, api) = await _setup();
    final screenFiles = c.listen(attachmentsProvider('c1'), (_, _) {});
    addTearDown(screenFiles.close);
    await c.read(chatProvider('c1').future);
    await c.read(attachmentsProvider('c1').future);

    await c.read(chatProvider('c1').notifier).sendWhenReady('which song fits this picture?');
    api.events.add(SseEvent('status', {'status': 'failed', 'error': 'The image could not be converted'}));
    await api.events.close();
    await _settle();

    final s = c.read(chatProvider('c1')).value!;
    expect(api.sent, isEmpty);
    expect(s.queued, 'which song fits this picture?');
    expect(s.queuedFor, isEmpty);
    expect(s.queuedFailed, ['d1.mp3 (The image could not be converted)']);

    await c.read(chatProvider('c1').notifier).sendAnyway();
    expect(api.sent, ['which song fits this picture? | d1']);
    expect(c.read(chatProvider('c1')).value?.queued, isNull);
    expect(c.read(chatProvider('c1')).value?.queuedFailed, isEmpty);
  });

  test('an attachment that already failed holds the message at once; cancel hands it back', () async {
    final (c, api) = await _setup();
    api.attached = [
      Document.fromJson({
        'id': 'img',
        'filename': 'DSCF0521.JPG',
        'modality': 'image',
        'scope': 'conversation',
        'status': 'failed',
        'error': 'The image could not be converted',
        'createdAt': '2026-11-29T00:00:00Z',
      }),
    ];
    await c.read(chatProvider('c1').future);
    await c.read(attachmentsProvider('c1').future);

    await c.read(chatProvider('c1').notifier).sendWhenReady('what is in this photo?');
    expect(api.sent, isEmpty);
    expect(c.read(chatProvider('c1')).value?.queuedFailed, ['DSCF0521.JPG (The image could not be converted)']);
    expect(c.read(chatProvider('c1').notifier).cancelQueued(), 'what is in this photo?');
    expect(c.read(chatProvider('c1')).value?.queuedFailed, isEmpty);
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

  test('Normal mode asks the server to apply corrections; Developer mode does not', () async {
    for (final dev in [false, true]) {
      final (c, api) = await _setup(developerMode: dev);
      api.attached = [];
      await c.read(chatProvider('c1').future);
      await c.read(chatProvider('c1').notifier).sendWhenReady('q');
      expect(api.applyFlags, [!dev], reason: 'developerMode: $dev');
    }
  });

  test('an applied correction is kept on the answer, for undo', () async {
    final (c, api) = await _setup();
    api.attached = [];
    api.answer = Stream.fromIterable([
      SseEvent('done', {
        'message': {'id': 'a1', 'role': 'assistant', 'content': 'ok', 'citations': []},
        'usage': {'estimatedPromptTokens': 0},
      }),
      SseEvent('correction-applied', {
        'edits': [
          {'chunkId': 'k1', 'documentId': 'd1', 'before': 'the color', 'after': 'the cover'},
        ],
        'note': null,
      }),
    ]);
    await c.read(chatProvider('c1').future);
    await c.read(chatProvider('c1').notifier).sendWhenReady('it is cover, not color');
    final applied = c.read(chatProvider('c1')).value!.messages.last.appliedCorrection;
    expect(applied?.edits.single.after, 'the cover');
    expect(applied?.edits.single.before, 'the color');
  });

  group('starterPrompts', () {
    test('a new chat gets generic starters, never an archive file', () {
      expect(starterPrompts(referenced: const [], personality: Personality.vision), [
        'What can you help me with?',
        'What are the key points?',
        Personality.vision.starter,
      ]);
    });

    test('files the chat referenced appear, newest first, two at most', () {
      final out = starterPrompts(referenced: ['song.mp3', 'policy.txt', 'old.wav'], personality: Personality.edith);
      expect(out, [
        'Summarize song.mp3',
        'Summarize policy.txt',
        'What are the key points?',
        Personality.edith.starter,
      ]);
    });

    test('leaves out what this chat already asked, however it was typed, and duplicates', () {
      // Standard Core's starter is "What are the key points?": listed once.
      final out = starterPrompts(
        referenced: ['song.mp3'],
        personality: Personality.neutral,
        asked: ['summarize SONG.mp3'],
      );
      expect(out, ['What are the key points?']);
    });

    test('never asks about the archive list', () {
      for (final p in Personality.values) {
        expect(starterPrompts(referenced: ['a.mp3'], personality: p), isNot(contains('What have I shared?')));
      }
    });
  });

  group('referencedFiles', () {
    Message answer(List<(String, bool)> cites) => Message(
      id: 'a',
      role: 'assistant',
      content: 'x',
      citations: [
        for (final (f, cited) in cites)
          Citation(
            n: 1,
            chunkId: 'k',
            documentId: f,
            filename: f,
            modality: 'audio',
            startMs: 0,
            endMs: 1,
            similarity: 0.5,
            snippet: '',
            hasFrame: false,
            cited: cited,
          ),
      ],
    );

    test('ready attachments first, then files answers cited (newest answer first)', () {
      final out = referencedFiles(
        attached: [_doc('mine', day: 3), _doc('wip', status: 'embedding', day: 9)],
        messages: [
          answer([('old.txt', true)]),
          answer([('new.mp3', true), ('given-not-cited.mp3', false), ('mine.mp3', true)]),
        ],
      );
      expect(out, ['mine.mp3', 'new.mp3', 'old.txt']);
    });
  });

}
