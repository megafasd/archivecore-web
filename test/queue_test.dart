import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/state/chat.dart';
import 'package:rag_chat/state/documents.dart';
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

  @override
  Future<List<Conversation>> conversations() async => const [];

  @override
  Future<List<Message>> messages(String conversationId) async => const [];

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

}
