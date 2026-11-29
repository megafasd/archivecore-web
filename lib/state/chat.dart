import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import 'documents.dart';
import 'settings.dart';

class ConversationsNotifier extends AsyncNotifier<List<Conversation>> {
  @override
  Future<List<Conversation>> build() => ref.read(apiProvider).conversations();

  Future<Conversation> create() async {
    final c = await ref.read(apiProvider).createConversation();
    state = AsyncData([c, ...?state.value]);
    return c;
  }

  Future<void> delete(String id) async {
    await ref.read(apiProvider).deleteConversation(id);
    state = AsyncData([...?state.value?.where((c) => c.id != id)]);
  }

  /// Titles are set by the server from the first message.
  Future<void> refresh() async {
    state = AsyncData(await ref.read(apiProvider).conversations());
  }
}

final conversationsProvider =
    AsyncNotifierProvider<ConversationsNotifier, List<Conversation>>(ConversationsNotifier.new);

class ChatState {
  const ChatState({this.messages = const [], this.sending = false, this.selectedId});

  final List<Message> messages;
  final bool sending;

  /// The assistant message whose retrieval is shown in the context panel.
  final String? selectedId;

  Message? get selected {
    final assistants = messages.where((m) => !m.isUser);
    if (assistants.isEmpty) return null;
    return assistants.firstWhere((m) => m.id == selectedId, orElse: () => assistants.last);
  }

  ChatState copyWith({List<Message>? messages, bool? sending, String? selectedId}) => ChatState(
    messages: messages ?? this.messages,
    sending: sending ?? this.sending,
    selectedId: selectedId ?? this.selectedId,
  );
}

class ChatNotifier extends AsyncNotifier<ChatState> {
  ChatNotifier(this.conversationId);
  final String conversationId;

  @override
  Future<ChatState> build() async =>
      ChatState(messages: await ref.read(apiProvider).messages(conversationId));

  void select(String messageId) {
    final s = state.value;
    if (s != null) state = AsyncData(s.copyWith(selectedId: messageId));
  }

  /// Sends a message and streams the answer into the message list.
  /// Sends a message, with the chat attachments not yet sent on any message.
  Future<void> send(String text, {List<Document> attachments = const []}) async {
    final s = state.value ?? const ChatState();
    if (s.sending) return;
    final isFirst = s.messages.isEmpty;
    // The answer keeps this personality even if the user switches mid-stream.
    final personality = ref.read(settingsProvider).personality.id;
    final now = DateTime.now().microsecondsSinceEpoch;
    final user = Message(
      id: 'local-user-$now',
      role: 'user',
      content: text,
      attachments: attachments.map(MessageAttachment.of).toList(),
      createdAt: DateTime.now(),
    );
    var answer = Message(
      id: 'local-answer-$now',
      role: 'assistant',
      content: '',
      streaming: true,
      createdAt: DateTime.now(),
      personality: personality,
    );
    var messages = [...s.messages, user, answer];

    void emit() {
      if (!ref.mounted) return;
      messages = [...messages.take(messages.length - 1), answer];
      state = AsyncData(ChatState(messages: messages, sending: answer.streaming, selectedId: answer.id));
    }

    emit();
    ref.read(streamingProvider.notifier).set(true);
    final buffer = StringBuffer();
    try {
      final stream = ref.read(apiProvider).sendMessage(
        conversationId,
        text,
        attachmentIds: [for (final d in attachments) d.id],
        personality: personality,
      );
      await for (final e in stream) {
        switch (e.event) {
          case 'retrieval':
            answer = answer.copyWith(retrieval: Retrieval.fromJson(e.data));
          case 'correction':
            final c = Correction.fromJson(e.data);
            if (!c.isEmpty) answer = answer.copyWith(correction: c);
          case 'token':
            buffer.write(e.data['text'] as String);
            answer = answer.copyWith(content: buffer.toString());
          case 'done':
            final saved = Message.fromJson(e.data['message'] as Map<String, dynamic>);
            final usage = e.data['usage'] as Map<String, dynamic>;
            answer = answer.copyWith(
              id: saved.id,
              content: saved.content,
              citations: saved.citations,
              promptTokens: saved.promptTokens,
              completionTokens: saved.completionTokens,
              estimatedPromptTokens: (usage['estimatedPromptTokens'] as num?)?.toInt(),
              correction: answer.correction,
              streaming: false,
              createdAt: saved.createdAt,
              personality: saved.personality,
            );
          case 'error':
            answer = answer.copyWith(streaming: false, error: e.data['message'] as String?);
        }
        emit();
      }
      if (answer.streaming) {
        answer = answer.copyWith(streaming: false, error: 'The stream ended unexpectedly');
      }
    } catch (e) {
      answer = answer.copyWith(streaming: false, error: '$e');
    }
    emit();
    if (ref.mounted) ref.read(streamingProvider.notifier).set(false);
    if (isFirst) unawaited(ref.read(conversationsProvider.notifier).refresh());
  }
}

final chatProvider =
    AsyncNotifierProvider.family<ChatNotifier, ChatState, String>(ChatNotifier.new);

/// Attachments of a chat that no message has been sent with yet: they show
/// above the input box and go out with the next message. Derived from the
/// server's data, so the split survives a reload.
final pendingAttachmentsProvider = Provider.autoDispose.family<List<Document>, String>((ref, conversationId) {
  final attachments = ref.watch(attachmentsProvider(conversationId)).value ?? const <Document>[];
  final messages = ref.watch(chatProvider(conversationId)).value?.messages ?? const <Message>[];
  final sent = {for (final m in messages) for (final a in m.attachments) a.documentId};
  return [for (final d in attachments) if (!sent.contains(d.id)) d];
});

/// Whether any answer is streaming right now (drives the header, the
/// waveform and the chat status badge).
class StreamingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final streamingProvider = NotifierProvider<StreamingNotifier, bool>(StreamingNotifier.new);

/// A message to send from outside the composer (quick prompts, memory
/// fragments). The composer picks it up and sends it through its normal path,
/// so pending attachments are respected.
class PromptOutbox extends Notifier<String?> {
  @override
  String? build() => null;

  void send(String text) => state = text;

  String? take() {
    final text = state;
    state = null;
    return text;
  }
}

final promptOutboxProvider = NotifierProvider<PromptOutbox, String?>(PromptOutbox.new);
