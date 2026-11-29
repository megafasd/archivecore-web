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
  const ChatState({
    this.messages = const [],
    this.sending = false,
    this.selectedId,
    this.queued,
    this.queuedFor = const [],
    this.queuedFailed = const [],
    this.suggestions = const [],
    this.suggesting = false,
  });

  final List<Message> messages;
  final bool sending;

  /// The assistant message whose retrieval is shown in the context panel.
  final String? selectedId;

  /// A message waiting for its attachments to finish processing; sent then,
  /// whichever chat is open.
  final String? queued;

  /// Filenames [queued] is still waiting for.
  final List<String> queuedFor;

  /// Files of [queued] that could not be processed ("name (error)"). The
  /// message is then held, not sent: sent anyway, it reached the model with no
  /// trace of the file, and a failed photo was answered with "you haven't
  /// shared an image". The user sends it anyway or takes it back.
  final List<String> queuedFailed;

  /// Follow-up questions offered after the latest answer (not saved).
  final List<String> suggestions;

  /// The answer is complete and its follow-ups are being worked out: the quick
  /// prompts show a placeholder rather than stale starters (no flash).
  final bool suggesting;

  Message? get selected {
    final assistants = messages.where((m) => !m.isUser);
    if (assistants.isEmpty) return null;
    return assistants.firstWhere((m) => m.id == selectedId, orElse: () => assistants.last);
  }

  static const _keep = Object();

  ChatState copyWith({
    List<Message>? messages,
    bool? sending,
    String? selectedId,
    Object? queued = _keep,
    List<String>? queuedFor,
    List<String>? queuedFailed,
    List<String>? suggestions,
    bool? suggesting,
  }) => ChatState(
    messages: messages ?? this.messages,
    sending: sending ?? this.sending,
    selectedId: selectedId ?? this.selectedId,
    queued: identical(queued, _keep) ? this.queued : queued as String?,
    queuedFor: queuedFor ?? this.queuedFor,
    queuedFailed: queuedFailed ?? this.queuedFailed,
    suggestions: suggestions ?? this.suggestions,
    suggesting: suggesting ?? this.suggesting,
  );
}

class ChatNotifier extends AsyncNotifier<ChatState> {
  ChatNotifier(this.conversationId);
  final String conversationId;

  /// Attachments the queued message waits for, and the subscription that
  /// follows their processing. Held by this notifier, so it outlives the screen.
  List<String> _queuedIds = const [];
  ProviderSubscription<AsyncValue<List<Document>>>? _queueSub;

  @override
  Future<ChatState> build() async {
    ref.onDispose(() => _queueSub?.close());
    return ChatState(messages: await ref.read(apiProvider).messages(conversationId));
  }

  ChatState get _current => state.value ?? const ChatState();

  /// A chat created for its first message is still loading its (empty) history
  /// when that message is sent. Wait for it: a load that finishes mid-send would
  /// replace the message being answered, which then vanished for seconds.
  Future<void> _loaded() async {
    if (!state.isLoading) return;
    try {
      await future;
    } catch (_) {
      // Sending works without the history; the error shows on the chat.
    }
  }

  void _set(ChatState s) {
    if (ref.mounted) state = AsyncData(s);
  }

  void select(String messageId) {
    final s = state.value;
    if (s != null) state = AsyncData(s.copyWith(selectedId: messageId));
  }

  /// Sends now, or, while an attachment sent with it is still processing, queues
  /// the message and sends it when processing ends; held instead (see
  /// [ChatState.queuedFailed]) when an attachment could not be processed. The queue
  /// lives here, not in the composer, so switching chats does not lose it and the
  /// file keeps being followed while another chat is open.
  Future<void> sendWhenReady(String text) async {
    await _loaded();
    final s = _current;
    if (s.sending || s.queued != null) return;
    // Not pendingAttachmentsProvider: it watches this provider (a cycle).
    final pending = pendingOf(ref.read(attachmentsProvider(conversationId)).value ?? const [], s.messages);
    _queuedIds = [for (final d in pending) d.id];
    if (pending.every((d) => d.isDone)) {
      if (_hold(text, pending)) return;
      _queuedIds = const [];
      return send(text, attachments: pending);
    }

    _set(s.copyWith(queued: text, queuedFor: [for (final d in pending) if (!d.isDone) d.filename]));
    _queueSub?.close();
    // Listening (not reading) keeps the chat's autoDispose attachment list alive,
    // so its processing events keep arriving while the chat is off screen.
    _queueSub = ref.listen(attachmentsProvider(conversationId), (_, next) {
      final docs = next.value;
      if (docs != null) _checkQueue(docs);
    });
  }

  void _checkQueue(List<Document> docs) {
    final text = _current.queued;
    if (text == null) return;
    // A queued attachment deleted meanwhile no longer holds the message back.
    final mine = [
      for (final id in _queuedIds)
        ?docs.where((d) => d.id == id).firstOrNull,
    ];
    final waiting = [for (final d in mine) if (!d.isDone) d.filename];
    if (waiting.isNotEmpty) {
      _set(_current.copyWith(queuedFor: waiting));
      return;
    }
    if (_hold(text, mine)) return;
    _clearQueue();
    unawaited(send(text, attachments: mine));
  }

  /// Holds [text] when any of [docs] could not be processed; whether it did.
  bool _hold(String text, List<Document> docs) {
    final failed = [
      for (final d in docs)
        if (d.status == 'failed') d.error.isEmpty ? d.filename : '${d.filename} (${d.error})',
    ];
    if (failed.isEmpty) return false;
    _queueSub?.close();
    _queueSub = null;
    _set(_current.copyWith(queued: text, queuedFor: const [], queuedFailed: failed));
    return true;
  }

  /// Sends a held message as it is; the model is told which file could not be read.
  Future<void> sendAnyway() async {
    final text = _current.queued;
    if (text == null) return;
    final docs = ref.read(attachmentsProvider(conversationId)).value ?? const <Document>[];
    final mine = [for (final id in _queuedIds) ?docs.where((d) => d.id == id).firstOrNull];
    _clearQueue();
    await send(text, attachments: mine);
  }

  void _clearQueue() {
    _queueSub?.close();
    _queueSub = null;
    _queuedIds = const [];
    _set(_current.copyWith(queued: null, queuedFor: const [], queuedFailed: const []));
  }

  /// Takes the queued message back (to put it in the input box).
  String? cancelQueued() {
    final text = _current.queued;
    _clearQueue();
    return text;
  }

  /// Sends a message, with the chat attachments not yet sent on any message,
  /// and streams the answer (then any follow-up suggestions) into the state.
  Future<void> send(String text, {List<Document> attachments = const []}) async {
    await _loaded();
    final s = _current;
    if (s.sending) return;
    final isFirst = s.messages.isEmpty;
    // The answer keeps this personality even if the user switches mid-stream.
    final personality = ref.read(settingsProvider).personality.id;
    // Normal mode: confident corrections are applied without asking.
    final applyCorrections = !ref.read(settingsProvider).developerMode;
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
    var suggestions = const <String>[];
    var suggesting = false;

    void emit() {
      if (!ref.mounted) return;
      messages = [...messages.take(messages.length - 1), answer];
      state = AsyncData(
        _current.copyWith(
          messages: messages,
          sending: answer.streaming,
          selectedId: answer.id,
          suggestions: suggestions,
          suggesting: suggesting,
        ),
      );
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
        applyCorrections: applyCorrections,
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
            // The answer is complete; suggestions may still follow.
            if (ref.mounted) ref.read(streamingProvider.notifier).set(false);
            suggesting = true;
          case 'correction-applied':
            final applied = AppliedCorrection.fromJson(e.data);
            if (!applied.isEmpty) answer = answer.copyWith(appliedCorrection: applied);
          case 'suggestions':
            suggestions = [for (final s in (e.data['items'] as List? ?? const [])) '$s'];
            suggesting = false;
          case 'error':
            answer = answer.copyWith(streaming: false, error: e.data['message'] as String?);
            suggesting = false;
        }
        emit();
      }
      if (answer.streaming) {
        answer = answer.copyWith(streaming: false, error: 'The stream ended unexpectedly');
      }
    } catch (e) {
      answer = answer.copyWith(streaming: false, error: '$e');
    }
    // The stream is over: whatever suggestions there are have arrived.
    suggesting = false;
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
  return pendingOf(attachments, messages);
});

/// Attachments no message has been sent with yet.
List<Document> pendingOf(List<Document> attachments, List<Message> messages) {
  final sent = {for (final m in messages) for (final a in m.attachments) a.documentId};
  return [for (final d in attachments) if (!sent.contains(d.id)) d];
}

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
