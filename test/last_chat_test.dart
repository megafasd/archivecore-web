import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/state/last_chat.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container([Map<String, Object> saved = const {}]) async {
  SharedPreferences.setMockInitialValues(saved);
  final prefs = await SharedPreferences.getInstance();
  final c = ProviderContainer(overrides: [sharedPreferencesProvider.overrideWithValue(prefs)]);
  addTearDown(c.dispose);
  return c;
}

Conversation _conv(String id) => Conversation(id: id, title: id, createdAt: DateTime(2026, 11, 29));

void main() {
  test('remembers the open chat across a reload, and forgets it for a new chat', () async {
    final c = await _container();
    expect(c.read(lastChatProvider), isNull);
    c.read(lastChatProvider.notifier).set('chat-1');
    expect(c.read(lastChatProvider), 'chat-1');
    expect((await SharedPreferences.getInstance()).getString('lastConversationId'), 'chat-1');

    final reloaded = await _container({'lastConversationId': 'chat-1'});
    expect(reloaded.read(lastChatProvider), 'chat-1');

    reloaded.read(lastChatProvider.notifier).set(null);
    expect(reloaded.read(lastChatProvider), isNull);
    expect((await SharedPreferences.getInstance()).getString('lastConversationId'), isNull);
  });

  test('CHAT goes to the last chat, unless it was deleted', () {
    expect(chatLocation(null, [_conv('a')]), '/chat');
    expect(chatLocation('a', [_conv('a'), _conv('b')]), '/chat/a');
    expect(chatLocation('gone', [_conv('a')]), '/chat');
    // Chat list not loaded yet: trust it.
    expect(chatLocation('a', null), '/chat/a');
  });
}
