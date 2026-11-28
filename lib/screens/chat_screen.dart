import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/models.dart';
import '../state/chat.dart';
import '../state/documents.dart';
import '../widgets/common.dart';
import '../widgets/source_viewer.dart';
import '../widgets/upload_drop_zone.dart';
import 'context_panel.dart';

class ChatScreen extends ConsumerWidget {
  const ChatScreen({super.key, this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 1200;
        final medium = box.maxWidth >= 800;
        final sidebar = _ConversationSidebar(selectedId: conversationId);
        final context_ = conversationId == null ? null : ContextPanel(conversationId: conversationId!);
        return Scaffold(
          drawer: medium ? null : Drawer(child: sidebar),
          endDrawer: wide || context_ == null ? null : Drawer(width: 420, child: context_),
          appBar: medium && wide
              ? null
              : AppBar(
                  title: const Text('Chat'),
                  automaticallyImplyLeading: !medium,
                  actions: [
                    if (context_ != null)
                      Builder(
                        builder: (c) => IconButton(
                          tooltip: 'Retrieved context',
                          icon: const Icon(Icons.manage_search),
                          onPressed: () => Scaffold.of(c).openEndDrawer(),
                        ),
                      ),
                  ],
                ),
          body: Row(
            children: [
              if (medium) SizedBox(width: 260, child: sidebar),
              if (medium) const VerticalDivider(width: 1),
              Expanded(child: _ChatPane(conversationId: conversationId)),
              if (wide && context_ != null) ...[
                const VerticalDivider(width: 1),
                SizedBox(width: 400, child: context_),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ConversationSidebar extends ConsumerWidget {
  const _ConversationSidebar({this.selectedId});
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('New chat'),
            onPressed: () => context.go('/chat'),
          ),
        ),
        Expanded(
          child: switch (conversations) {
            AsyncValue(:final value?) => ListView(
              children: [
                for (final c in value)
                  ListTile(
                    selected: c.id == selectedId,
                    title: Text(c.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => context.go('/chat/${c.id}'),
                    trailing: IconButton(
                      tooltip: 'Delete chat',
                      icon: const Icon(Icons.delete_outline, size: 18),
                      onPressed: () async {
                        await ref.read(conversationsProvider.notifier).delete(c.id);
                        if (c.id == selectedId && context.mounted) context.go('/chat');
                      },
                    ),
                  ),
              ],
            ),
            AsyncValue(:final error?) => Padding(padding: const EdgeInsets.all(12), child: Text('$error')),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ],
    );
  }
}

class _ChatPane extends ConsumerWidget {
  const _ChatPane({this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = conversationId;
    final chat = id == null ? null : ref.watch(chatProvider(id));
    final messages = chat?.value?.messages ?? const <Message>[];

    return Column(
      children: [
        Expanded(
          child: switch (chat) {
            null || AsyncValue(value: ChatState(messages: [])) => const EmptyState(
              icon: Icons.forum_outlined,
              title: 'Ask anything',
              body: 'Answers draw on your knowledge base and on files attached to this chat, '
                  'but only when they are relevant.',
            ),
            AsyncValue(:final error?) when !chat.hasValue =>
              EmptyState(icon: Icons.error_outline, title: 'Could not load this chat', body: '$error'),
            AsyncValue(hasValue: true) => _MessageList(conversationId: id!, messages: messages),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
        _Composer(conversationId: id, sending: chat?.value?.sending ?? false),
      ],
    );
  }
}

class _MessageList extends StatelessWidget {
  const _MessageList({required this.conversationId, required this.messages});
  final String conversationId;
  final List<Message> messages;

  @override
  Widget build(BuildContext context) {
    // Reversed so the view stays pinned to the newest message while tokens stream in.
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: messages.length,
      itemBuilder: (_, i) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: _MessageBubble(conversationId: conversationId, message: messages[messages.length - 1 - i]),
        ),
      ),
    );
  }
}

final _citeRef = RegExp(r'\[(\d+)\](?!\()');

class _MessageBubble extends ConsumerWidget {
  const _MessageBubble({required this.conversationId, required this.message});
  final String conversationId;
  final Message message;

  RetrievalHit? _hitFor(int n) {
    final live = message.retrieval?.hits.where((h) => h.n == n).firstOrNull;
    if (live != null) return live;
    final c = message.citations.where((c) => c.n == n).firstOrNull;
    return c == null ? null : RetrievalHit.fromCitation(c);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;

    if (message.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: const BoxConstraints(maxWidth: 600),
          decoration: BoxDecoration(color: scheme.primaryContainer, borderRadius: BorderRadius.circular(16)),
          child: SelectableText(message.content, style: TextStyle(color: scheme.onPrimaryContainer)),
        ),
      );
    }

    final selected = ref.watch(chatProvider(conversationId).select((s) => s.value?.selected?.id)) == message.id;
    // Chunks the answer cites; if the model cited none, every chunk it was given.
    final explicit = message.citations.where((c) => c.cited).toList();
    final cited = explicit.isNotEmpty ? explicit : message.citations;
    // Make [n] markers tappable links that open the source.
    final markdown = message.content.replaceAllMapped(_citeRef, (m) => '[[${m[1]}]](cite:${m[1]})');

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => ref.read(chatProvider(conversationId).notifier).select(message.id),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: selected ? scheme.primary.withValues(alpha: 0.5) : Colors.transparent),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message.content.isEmpty && message.streaming)
              Row(children: [
                const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                const SizedBox(width: 8),
                Text(message.retrieval == null ? 'Searching your files…' : 'Thinking…'),
              ])
            else
              MarkdownBody(
                data: markdown,
                selectable: true,
                onTapLink: (text, href, title) {
                  final n = int.tryParse(href?.replaceFirst('cite:', '') ?? '');
                  final hit = n == null ? null : _hitFor(n);
                  if (hit != null) showSource(context, hit);
                },
              ),
            if (message.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(message.error!, style: TextStyle(color: scheme.error)),
              ),
            if (cited.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in cited)
                    ActionChip(
                      avatar: Icon(modalityIcon(c.modality), size: 16),
                      label: Text(
                        '[${c.n}] ${c.filename}${c.startMs >= 0 ? ' @ ${formatMs(c.startMs)}' : ''}',
                        overflow: TextOverflow.ellipsis,
                      ),
                      onPressed: () => showSource(context, _hitFor(c.n)!),
                    ),
                ],
              ),
            ],
            if (!message.streaming && message.promptTokens > 0) ...[
              const SizedBox(height: 6),
              Text(
                '${message.promptTokens} prompt + ${message.completionTokens} completion tokens'
                '${message.citations.isEmpty ? ' · answered without your files' : ' · ${message.citations.length} chunk(s) in context'}',
                style: t.textTheme.labelSmall?.copyWith(color: scheme.outline),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer({this.conversationId, required this.sending});
  final String? conversationId;
  final bool sending;

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Chats are created lazily, on the first message or attachment.
  Future<String> _ensureConversation() async {
    if (widget.conversationId != null) return widget.conversationId!;
    final c = await ref.read(conversationsProvider.notifier).create();
    if (mounted) context.go('/chat/${c.id}');
    return c.id;
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || widget.sending) return;
    _text.clear();
    try {
      final id = await _ensureConversation();
      await ref.read(chatProvider(id).notifier).send(text);
    } catch (e) {
      if (mounted) showError(context, e);
    }
    _focus.requestFocus();
  }

  Future<void> _attach() async {
    final files = await pickUploads();
    if (files.isEmpty) return;
    try {
      final id = await _ensureConversation();
      await ref.read(attachmentsProvider(id).notifier).upload(files);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final id = widget.conversationId;
    final attachments = id == null ? const <Document>[] : ref.watch(attachmentsProvider(id)).value ?? const [];

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 852),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (attachments.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final d in attachments)
                        InputChip(
                          avatar: d.isDone
                              ? Icon(modalityIcon(d.modality), size: 16)
                              : const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                          label: Text(
                            d.isDone ? d.filename : '${d.filename} · ${pipelineLabels[d.status]}',
                            overflow: TextOverflow.ellipsis,
                          ),
                          tooltip: d.status == 'failed' ? d.error : 'Only searchable in this chat',
                          onPressed: () => context.go('/library/${d.id}'),
                          onDeleted: () => ref.read(attachmentsProvider(id!).notifier).delete(d.id),
                        ),
                    ],
                  ),
                ),
              Container(
                decoration: BoxDecoration(
                  color: t.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(24),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Attach a file to this chat only',
                      icon: const Icon(Icons.attach_file),
                      onPressed: _attach,
                    ),
                    Expanded(
                      child: CallbackShortcuts(
                        bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                        child: TextField(
                          controller: _text,
                          focusNode: _focus,
                          autofocus: true,
                          minLines: 1,
                          maxLines: 6,
                          decoration: const InputDecoration(
                            hintText: 'Message (Enter to send, Shift+Enter for a new line)',
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ),
                    ),
                    IconButton.filled(
                      tooltip: 'Send',
                      icon: widget.sending
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.arrow_upward),
                      onPressed: widget.sending ? null : _send,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
