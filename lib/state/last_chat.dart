import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import 'settings.dart';

const _kLastConversationId = 'lastConversationId';

/// The chat the user was last in, so CHAT (from the archive, after a reload)
/// returns to it. Kept in step with the chat route by the shell: an open chat
/// sets it, a new empty chat (`/chat`) clears it, other pages leave it alone.
class LastChatNotifier extends Notifier<String?> {
  @override
  String? build() => ref.watch(sharedPreferencesProvider).getString(_kLastConversationId);

  void set(String? conversationId) {
    if (state == conversationId) return;
    state = conversationId;
    final prefs = ref.read(sharedPreferencesProvider);
    if (conversationId == null) {
      prefs.remove(_kLastConversationId);
    } else {
      prefs.setString(_kLastConversationId, conversationId);
    }
  }
}

final lastChatProvider = NotifierProvider<LastChatNotifier, String?>(LastChatNotifier.new);

/// Where CHAT should go: the last chat if it still exists, else a new chat.
/// While the chat list is still loading, the last chat is trusted.
String chatLocation(String? last, List<Conversation>? conversations) {
  if (last == null) return '/chat';
  if (conversations != null && !conversations.any((c) => c.id == last)) return '/chat';
  return '/chat/$last';
}
