import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../models/personality.dart';
import '../state/chat.dart';
import '../state/documents.dart';
import '../state/last_chat.dart';
import '../state/prompts.dart';
import '../state/settings.dart';
import '../theme/app_theme.dart';
import '../theme/fonts.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import '../widgets/correction_card.dart';
import '../widgets/remembered.dart';
import '../widgets/hud/hud.dart';
import '../widgets/hud/hud_header.dart';
import '../widgets/hud/persona_gem.dart';
import '../widgets/source_viewer.dart';
import '../widgets/upload_drop_zone.dart';
import 'matrix_sidebar.dart';

String _clock(DateTime? t) {
  final d = t ?? DateTime.now();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
}

class ChatScreen extends StatelessWidget {
  const ChatScreen({super.key, this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final small = width < Breakpoints.small;
    final sessionsInline = width >= Breakpoints.sessionsInline;
    final sidebarInline = width >= Breakpoints.sidebarInline;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Widths.contentMax),
        child: Padding(
          padding: EdgeInsets.all(small ? Gap.md : Gap.xxl),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sessionsInline) ...[
                SizedBox(
                  width: Widths.sessions,
                  child: SessionsPanel(selectedId: conversationId),
                ),
                const SizedBox(width: Gap.xl),
              ],
              Expanded(child: _ChatFrame(conversationId: conversationId)),
              if (sidebarInline) ...[
                const SizedBox(width: Gap.xl),
                SizedBox(
                  width: width >= Breakpoints.sessionsInline ? Widths.sidebar : Widths.sidebarCompact,
                  child: MatrixSidebar(conversationId: conversationId),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Past chats: a HUD panel inline on wide screens, the drawer on narrow ones.
class SessionsPanel extends ConsumerWidget {
  const SessionsPanel({super.key, this.selectedId});
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final conversations = ref.watch(conversationsProvider);
    void close() {
      final s = Scaffold.maybeOf(context);
      if (s?.isDrawerOpen ?? false) s!.closeDrawer();
    }

    return HudFrame(
      padding: const EdgeInsets.all(Gap.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HudSectionTitle(
            'Sessions',
            diamond: hud.dark ? Tw.amber400 : Tw.cyan400,
            trailing: hudTrailing(context, '${conversations.value?.length ?? 0} logs'),
          ),
          SizedBox(
            height: 40,
            child: OutlinedButton.icon(
              icon: Icon(Icons.add, size: 16, color: hud.accentText),
              label: Text('NEW SESSION', style: hudTitle(size: 11, color: hud.accentText)),
              onPressed: () {
                close();
                context.go('/chat');
              },
            ),
          ),
          const SizedBox(height: Gap.md),
          Expanded(
            child: switch (conversations) {
              AsyncValue(:final value?) when value.isEmpty => Center(
                child: Text('NO SESSIONS YET', style: hudLabel(size: 10, color: scheme.outline)),
              ),
              AsyncValue(:final value?) => ListView.separated(
                itemCount: value.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _SessionTile(
                  conversation: value[i],
                  selected: value[i].id == selectedId,
                  onOpen: () {
                    close();
                    context.go('/chat/${value[i].id}');
                  },
                  onDelete: () async {
                    await ref.read(conversationsProvider.notifier).delete(value[i].id);
                    if (value[i].id == selectedId && context.mounted) context.go('/chat');
                  },
                ),
              ),
              AsyncValue(:final error?) => Text('$error', style: TextStyle(color: scheme.error, fontSize: 12)),
              _ => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            },
          ),
        ],
      ),
    );
  }
}

class _SessionTile extends StatefulWidget {
  const _SessionTile({
    required this.conversation,
    required this.selected,
    required this.onOpen,
    required this.onDelete,
  });
  final Conversation conversation;
  final bool selected;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  State<_SessionTile> createState() => _SessionTileState();
}

class _SessionTileState extends State<_SessionTile> {
  bool _hover = false;

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t.toLocal());
    if (d.inMinutes < 1) return 'NOW';
    if (d.inHours < 1) return '${d.inMinutes}M AGO';
    if (d.inDays < 1) return '${d.inHours}H AGO';
    return '${d.inDays}D AGO';
  }

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final sel = widget.selected;
    final touch = MediaQuery.sizeOf(context).width < Breakpoints.sidebarInline;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            color: sel ? scheme.primaryContainer : scheme.surface,
            borderRadius: BorderRadius.circular(Radii.xs),
            border: Border.all(color: sel || _hover ? hud.accentHover : scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Two lines show about 40 characters of the (up to 60)
                    // opening words; one line made similar chats look the same.
                    Tooltip(
                      message: widget.conversation.title,
                      waitDuration: const Duration(milliseconds: 600),
                      child: Text(
                        widget.conversation.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: sel ? hud.accentText : scheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(_ago(widget.conversation.createdAt), style: hudLabel(size: 10, color: scheme.outline)),
                  ],
                ),
              ),
              if (_hover || touch || sel)
                IconButton(
                  tooltip: 'Delete chat',
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  color: scheme.outline,
                  hoverColor: scheme.error.withValues(alpha: 0.1),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: widget.onDelete,
                )
              else
                const SizedBox(width: 40),
            ],
          ),
        ),
      ),
    );
  }
}

/// The main chat panel: status strip, messages, typing strip, quick prompts, composer.
class _ChatFrame extends ConsumerWidget {
  const _ChatFrame({this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = conversationId;
    final chat = id == null ? null : ref.watch(chatProvider(id));
    final messages = chat?.value?.messages ?? const <Message>[];
    final sending = chat?.value?.sending ?? false;
    // A chat that could not be loaded has nothing to send to: no composer or
    // quick prompts (a message would only get a 404), just a way out.
    final failed = chat != null && chat.hasError && !chat.hasValue;

    return HudFrame(
      clip: true,
      child: Column(
        children: [
          _StatusStrip(conversationId: id, sending: sending),
          Expanded(
            child: switch (chat) {
              null || AsyncValue(value: ChatState(messages: [])) => const _Greeting(),
              AsyncValue(:final error?) when !chat.hasValue => _ChatLoadError(conversationId: id!, error: error),
              AsyncValue(hasValue: true) => _MessageList(conversationId: id!, messages: messages),
              _ => const Center(child: CircularProgressIndicator(strokeWidth: 2)),
            },
          ),
          if (sending) _TypingStrip(messages: messages),
          if (!failed) ...[
            _QuickPrompts(conversationId: id),
            _Composer(conversationId: id, sending: sending),
          ],
        ],
      ),
    );
  }
}

/// A chat that could not be loaded. Gone (404): it was deleted or the link is
/// wrong, so offer a new session. Anything else (server down) may pass, so
/// offer to try again rather than leave no way to continue.
class _ChatLoadError extends ConsumerWidget {
  const _ChatLoadError({required this.conversationId, required this.error});
  final String conversationId;
  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = error;
    final gone = e is ApiException && e.status == 404;
    if (gone) {
      return EmptyState(
        icon: Icons.search_off,
        title: 'This chat no longer exists',
        body: 'It may have been deleted, or the link is wrong.',
        action: FilledButton.icon(
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New session'),
          onPressed: () {
            // Forget it, or CHAT would bring the user straight back here.
            ref.read(lastChatProvider.notifier).set(null);
            context.go('/chat');
          },
        ),
      );
    }
    return EmptyState(
      icon: Icons.error_outline,
      title: 'Could not load this chat',
      body: '$error',
      action: OutlinedButton.icon(
        icon: const Icon(Icons.refresh, size: 18),
        label: const Text('Retry'),
        onPressed: () => ref.invalidate(chatProvider(conversationId)),
      ),
    );
  }
}

/// "DIRECT NEURAL LINK // NAME" with the personality tagline and channel state.
class _StatusStrip extends ConsumerWidget {
  const _StatusStrip({required this.conversationId, required this.sending});
  final String? conversationId;
  final bool sending;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final p = ref.watch(settingsProvider.select((s) => s.personality));
    final link = linkState(ref.watch(healthProvider));
    final files = conversationId == null
        ? const <Document>[]
        : ref.watch(attachmentsProvider(conversationId!)).value ?? const <Document>[];
    final accent = hud.dark ? Tw.amber400 : Tw.cyan500;

    final (statusText, statusColor) = switch ((sending, link)) {
      (true, _) => ('TRANSMITTING', hud.accentText),
      (_, LinkState.offline) => ('LINK OFFLINE', scheme.error),
      (_, LinkState.degraded) => ('LINK DEGRADED', scheme.tertiary),
      _ => ('CHANNEL SECURE', hud.okText),
    };
    final narrow = MediaQuery.sizeOf(context).width < Breakpoints.small;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: 10),
      decoration: BoxDecoration(
        color: hud.strip,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          PingDot(color: accent, ping: sending),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              'DIRECT NEURAL LINK // ${p.displayName.toUpperCase()}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: hudLabel(size: 11, color: scheme.onSurfaceVariant, spacing: 1.4),
            ),
          ),
          if (files.isNotEmpty) ...[
            InkWell(
              borderRadius: BorderRadius.circular(4),
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => _ChatFilesDialog(conversationId: conversationId!),
              ),
              child: HudTag(
                '${files.length} file${files.length == 1 ? '' : 's'}',
                color: scheme.onSurfaceVariant,
                fill: hud.elevated,
                border: scheme.outlineVariant,
              ),
            ),
            const SizedBox(width: Gap.sm),
          ],
          if (!narrow) ...[
            HudTag(
              p.tagline,
              color: hud.dark ? Tw.amber300 : Tw.cyan700,
              fill: hud.dark ? Tw.amber500.withValues(alpha: 0.15) : Tw.cyan500.withValues(alpha: 0.10),
              border: hud.dark ? Tw.amber500.withValues(alpha: 0.30) : Tw.cyan500.withValues(alpha: 0.30),
            ),
            const SizedBox(width: Gap.sm),
          ],
          HudTag(
            statusText,
            color: statusColor,
            fill: statusColor.withValues(alpha: 0.10),
            border: statusColor.withValues(alpha: 0.30),
          ),
        ],
      ),
    );
  }
}

/// An empty chat opens with the personality's greeting (local; never sent).
class _Greeting extends ConsumerWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(settingsProvider.select((s) => s.personality));
    return ListView(
      padding: _listPadding(context),
      children: [
        FadeSlideIn(
          key: ValueKey(p),
          child: MessageBubble(
            message: Message(id: 'greeting', role: 'assistant', content: p.greeting, createdAt: DateTime.now()),
            interactive: false,
          ),
        ),
      ],
    );
  }
}

EdgeInsets _listPadding(BuildContext context) =>
    MediaQuery.sizeOf(context).width < Breakpoints.small ? const EdgeInsets.all(Gap.lg) : const EdgeInsets.all(Gap.xxl);

/// "N files" dialog: every file attached to this chat, to open or delete.
class _ChatFilesDialog extends ConsumerWidget {
  const _ChatFilesDialog({required this.conversationId});
  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final files = ref.watch(attachmentsProvider(conversationId)).value ?? const <Document>[];
    return AlertDialog(
      title: const Text('FILES IN THIS CHAT'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Only searchable in this chat.', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.outline)),
            const SizedBox(height: Gap.sm),
            if (files.isEmpty) const Text('No files left.'),
            for (final d in files)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(modalityIcon(d.modality)),
                title: Text(d.filename, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  d.isDone
                      ? (d.status == 'failed' ? d.error : '${d.chunkCount} chunks')
                      : pipelineLabels[d.status] ?? d.status,
                ),
                onTap: () {
                  Navigator.pop(context);
                  context.go('/library/${d.id}');
                },
                trailing: IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    try {
                      await ref.read(attachmentsProvider(conversationId).notifier).delete(d.id);
                    } catch (e) {
                      if (context.mounted) showError(context, e);
                    }
                  },
                ),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('CLOSE'))],
    );
  }
}

class _MessageList extends StatefulWidget {
  const _MessageList({required this.conversationId, required this.messages});
  final String conversationId;
  final List<Message> messages;

  @override
  State<_MessageList> createState() => _MessageListState();
}

class _MessageListState extends State<_MessageList> {
  /// Messages present when the chat opened do not replay the entry animation.
  late Set<String> _initial = {for (final m in widget.messages) m.id};
  late String _forConversation = widget.conversationId;

  @override
  Widget build(BuildContext context) {
    if (_forConversation != widget.conversationId) {
      _forConversation = widget.conversationId;
      _initial = {for (final m in widget.messages) m.id};
    }
    final messages = widget.messages;
    // Reversed so the view stays pinned to the newest message while tokens stream in.
    return ListView.builder(
      reverse: true,
      padding: _listPadding(context),
      itemCount: messages.length,
      itemBuilder: (_, i) {
        final m = messages[messages.length - 1 - i];
        // Local ids change to server ids when the answer is saved; key on position
        // within the chat so the bubble is not rebuilt (and re-animated) then.
        return Padding(
          padding: EdgeInsets.only(top: i == messages.length - 1 ? 0 : Gap.xl),
          child: FadeSlideIn(
            key: ValueKey('${widget.conversationId}-${messages.length - 1 - i}'),
            animate: !_initial.contains(m.id),
            child: MessageBubble(conversationId: widget.conversationId, message: m),
          ),
        );
      },
    );
  }
}

final _citeRef = RegExp(r'\[(\d+)\](?!\()');

/// One chat message. Assistant answers show retrieval details in Developer
/// mode, and plain references by name in Normal mode.
class MessageBubble extends ConsumerWidget {
  const MessageBubble({super.key, this.conversationId, required this.message, this.interactive = true});
  final String? conversationId;
  final Message message;

  /// False for the local greeting: no selection, no sources.
  final bool interactive;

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
    final hud = VisionHud.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final bodySize = width < Breakpoints.small ? 14.0 : 15.0;
    final meta = hudLabel(size: 11, color: scheme.onSurfaceVariant, spacing: 0.4);

    if (message.isUser) {
      // Files still in the chat; a sent file deleted since then is shown greyed out.
      final present = conversationId == null
          ? const <String>{}
          : {for (final d in ref.watch(attachmentsProvider(conversationId!)).value ?? const <Document>[]) d.id};
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Widths.userBubble + 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _clock(message.createdAt),
                    style: meta.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
                  ),
                  Text('  •  ', style: meta.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.5))),
                  Text('YOU', style: meta.copyWith(fontWeight: FontWeight.w600, letterSpacing: 1.4)),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
                decoration: BoxDecoration(
                  color: hud.userBubble,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(Radii.sm),
                    bottomLeft: Radius.circular(Radii.sm),
                    bottomRight: Radius.circular(Radii.sm),
                  ),
                  border: Border.all(color: hud.dark ? hud.edgeStrong : scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (message.attachments.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        alignment: WrapAlignment.end,
                        children: [
                          for (final a in message.attachments)
                            ActionChip(
                              avatar: Icon(modalityIcon(a.modality), size: 16),
                              label: Text(a.filename, overflow: TextOverflow.ellipsis),
                              tooltip: present.contains(a.documentId)
                                  ? 'Open in chunk inspector'
                                  : 'This file was deleted',
                              onPressed: present.contains(a.documentId)
                                  ? () => context.go('/library/${a.documentId}')
                                  : null,
                            ),
                        ],
                      ),
                      const SizedBox(height: Gap.sm),
                    ],
                    SelectableText(
                      message.content,
                      style: TextStyle(fontSize: bodySize, height: 1.6, color: scheme.onSurface),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final settings = ref.watch(settingsProvider);
    final dev = settings.developerMode && interactive;
    // Who wrote this answer; only the local greeting follows the current setting.
    final personality = message.personality == null ? settings.personality : Personality.fromId(message.personality);

    // Developer mode: [n] markers become tappable links that open the source.
    // Normal mode: the markers are hidden; the stored message keeps them.
    final text = dev
        ? message.content.replaceAllMapped(_citeRef, (m) => '[[${m[1]}]](cite:${m[1]})')
        : stripCitations(message.content, streaming: message.streaming);
    // Until text arrives, the typing strip below the messages stands in for the bubble.
    if (message.streaming && text.trim().isEmpty && message.error == null) return const SizedBox.shrink();

    final extras = <Widget>[
      if (message.error != null)
        Padding(
          padding: const EdgeInsets.only(top: Gap.sm),
          child: Text(message.error!, style: TextStyle(color: scheme.error)),
        ),
      if (conversationId != null &&
          !message.streaming &&
          (message.correction != null || message.appliedCorrection != null))
        dev
            ? (message.correction == null
                  ? const SizedBox.shrink()
                  : CorrectionCard(
                      message.correction!,
                      applied: message.appliedCorrection,
                      conversationId: conversationId!,
                    ))
            : NormalCorrection(
                message: message,
                conversationId: conversationId!,
                // The server applies a confident correction right after the answer;
                // until the stream ends, wait for it instead of asking.
                pending: conversationId != null &&
                    (ref.watch(chatProvider(conversationId!).select((s) => s.value?.suggesting)) ?? false),
              ),
      if (interactive)
        ...(dev ? _developerFooter(context) : (message.streaming ? const <Widget>[] : _references(context))),
    ];

    final selected = dev && conversationId != null
        ? ref.watch(chatProvider(conversationId!).select((s) => s.value?.selected?.id)) == message.id
        : false;
    final shape = const BorderRadius.only(
      topRight: Radius.circular(Radii.sm),
      bottomLeft: Radius.circular(Radii.sm),
      bottomRight: Radius.circular(Radii.sm),
    );

    final bubble = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: hud.botBubble,
        borderRadius: shape,
        border: Border.all(
          color: selected ? hud.corner.withValues(alpha: 0.7) : (hud.dark ? hud.edge : scheme.outlineVariant),
        ),
        boxShadow: [
          if (selected) BoxShadow(color: hud.buttonGlow, blurRadius: 16),
          if (!hud.dark) const BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: shape,
          onTap: dev && conversationId != null
              ? () => ref.read(chatProvider(conversationId!).notifier).select(message.id)
              : null,
          child: Padding(
            padding: EdgeInsets.all(width < Breakpoints.small ? Gap.lg : Gap.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                MarkdownBody(
                  data: text,
                  selectable: true,
                  styleSheet: markdownStyle(t).copyWith(
                    p: TextStyle(fontSize: bodySize, height: 1.6, color: scheme.onSurface),
                  ),
                  onTapLink: (text, href, title) {
                    if (!dev) return;
                    final n = int.tryParse(href?.replaceFirst('cite:', '') ?? '');
                    final hit = n == null ? null : _hitFor(n);
                    if (hit != null) showSource(context, hit);
                  },
                ),
                ...extras,
              ],
            ),
          ),
        ),
      ),
    );

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: Widths.messageColumn + 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PersonaGem(personality, size: 14),
                const SizedBox(width: 6),
                Text(
                  personality.displayName.toUpperCase(),
                  style: meta.copyWith(
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.4,
                    color: personality.nameColor(context),
                  ),
                ),
                Text('  •  ', style: meta.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.5))),
                Text(
                  _clock(message.createdAt),
                  style: meta.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.7)),
                ),
              ],
            ),
            const SizedBox(height: 6),
            bubble,
          ],
        ),
      ),
    );
  }

  Widget _divider(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Gap.lg, bottom: Gap.md),
    child: Divider(height: 1, color: VisionHud.of(context).dark ? VisionHud.of(context).edge : null),
  );

  /// Source chips with numbers and times, plus token usage.
  List<Widget> _developerFooter(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Chunks the answer cites; if the model cited none, every chunk it was given.
    final explicit = message.citations.where((c) => c.cited).toList();
    final cited = explicit.isNotEmpty ? explicit : message.citations;
    final tokens = !message.streaming && message.promptTokens > 0;
    if (cited.isEmpty && !tokens) return const [];
    return [
      _divider(context),
      if (cited.isNotEmpty)
        Wrap(
          spacing: Gap.sm,
          runSpacing: Gap.sm,
          children: [
            for (final c in cited)
              ActionChip(
                avatar: Icon(modalityIcon(c.modality), size: 16),
                label: Text(
                  '[${c.n}] ${c.filename}${c.startMs >= 0 ? ' @ ${formatMs(c.startMs)}' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: hudLabel(size: 11, color: scheme.onSurface, spacing: 0),
                ),
                onPressed: () => showSource(context, _hitFor(c.n)!),
              ),
          ],
        ),
      if (tokens) ...[
        if (cited.isNotEmpty) const SizedBox(height: Gap.sm),
        Text(
          '${message.promptTokens} PROMPT + ${message.completionTokens} COMPLETION TOKENS'
          ' · ${switch (message.retrieval?.route) {
            'inventory' => 'ANSWERED FROM THE ITEM LIST',
            'general' => 'NO RETRIEVAL',
            _ when message.citations.isEmpty => 'ANSWERED WITHOUT YOUR FILES',
            _ => '${message.citations.length} CHUNK(S) IN CONTEXT',
          }}',
          style: hudLabel(size: 10, color: scheme.outline),
        ),
      ],
    ];
  }

  /// Normal mode: each source once, by the filename the user uploaded, as a
  /// chip that opens it at its best excerpt (its time in the tooltip).
  /// The cited sources; when the model wrote no [n] (small models often do
  /// not), every source it was given, as Developer mode does. Without that,
  /// such an answer showed no source at all and nothing could be opened.
  List<Widget> _references(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final explicit = message.citations.where((c) => c.cited).toList();
    final given = explicit.isNotEmpty ? explicit : message.citations;
    final seen = <String>{};
    final refs = [
      for (final c in [...given]..sort((a, b) => a.n.compareTo(b.n)))
        if (seen.add(c.filename)) c,
    ];
    if (refs.isEmpty) return const [];
    return [
      _divider(context),
      Text('References', style: hudLabel(size: 10, color: scheme.outline, spacing: 1.4)),
      const SizedBox(height: Gap.sm),
      Wrap(
        spacing: Gap.sm,
        runSpacing: Gap.sm,
        children: [
          for (final c in refs)
            Builder(
              builder: (context) {
                final hit = _hitFor(c.n);
                // The label stays the plain filename (Normal mode shows no
                // numbers or times); the time is in the tooltip.
                return ActionChip(
                  tooltip: c.startMs >= 0 ? 'Open at ${formatMs(c.startMs)}' : 'Open the source',
                  avatar: Icon(modalityIcon(c.modality), size: 15, color: VisionHud.of(context).accentText),
                  label: Text(c.filename, overflow: TextOverflow.ellipsis),
                  onPressed: hit == null ? null : () => showSource(context, hit),
                );
              },
            ),
        ],
      ),
    ];
  }
}

/// Three bouncing dots and what the assistant is doing, while it answers.
class _TypingStrip extends ConsumerWidget {
  const _TypingStrip({required this.messages});
  final List<Message> messages;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final settings = ref.watch(settingsProvider);
    final name = settings.personality.displayName.toUpperCase();
    final answer = messages.isEmpty ? null : messages.last;
    final started = answer != null && !answer.isUser && answer.content.isNotEmpty;
    final label = started
        ? '$name // TRANSMITTING...'
        : settings.developerMode && answer?.retrieval == null
        ? '$name // SEARCHING ARCHIVE...'
        : '$name // PROCESSING NEURAL PATHWAYS...';
    final dots = hud.dark ? const [Tw.amber400, Tw.emerald400, Tw.rose500] : const [Tw.cyan400, Tw.cyan400, Tw.cyan400];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: 10),
      decoration: BoxDecoration(
        color: hud.typingStrip,
        border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
      ),
      child: Row(
        children: [
          TypingDots(colors: dots),
          const SizedBox(width: Gap.md),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: hudLabel(size: 12, color: hud.typingText, spacing: 2),
            ),
          ),
        ],
      ),
    );
  }
}

/// The quick prompts row.
/// - Empty chat: starters built from what has been shared.
/// - After an answer: a placeholder while its follow-ups are worked out, then
///   the follow-ups (faded in; never the starters in between).
/// - No follow-ups (nothing to ground them in, small talk, or a reopened chat):
///   the starters not asked yet in this chat, or nothing.
/// Chips wrap instead of scrolling, so every one is visible; hidden while an
/// answer is written.
class _QuickPrompts extends ConsumerWidget {
  const _QuickPrompts({required this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final id = conversationId;
    final chat = id == null ? null : ref.watch(chatProvider(id)).value;
    if (chat != null && (chat.sending || chat.queued != null)) return const SizedBox.shrink();

    final suggested = chat?.suggestions ?? const <String>[];
    final suggesting = chat?.suggesting ?? false;
    final messages = chat?.messages ?? const <Message>[];
    final prompts = suggested.isNotEmpty
        ? suggested
        : starterPrompts(
            referenced: referencedFiles(
              attached: id == null ? const [] : ref.watch(attachmentsProvider(id)).value ?? const [],
              messages: messages,
            ),
            personality: ref.watch(settingsProvider.select((s) => s.personality)),
            asked: [for (final m in messages) if (m.isUser) m.content],
          );
    if (!suggesting && prompts.isEmpty) return const SizedBox.shrink();

    final follow = suggesting || suggested.isNotEmpty;
    final Widget content = suggesting
        ? Row(
            key: const ValueKey('suggesting'),
            children: [
              TypingDots(colors: hud.dark ? const [Tw.amber400, Tw.emerald400, Tw.rose500] : const [Tw.cyan400, Tw.cyan400, Tw.cyan400]),
              const SizedBox(width: Gap.md),
              Text('FINDING FOLLOW-UPS…', style: hudLabel(size: 11, color: hud.typingText, spacing: 1.6)),
            ],
          )
        : Wrap(
            key: ValueKey(prompts.join('|')),
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            children: [
              for (final q in prompts) _PromptChip(text: q, onTap: () => ref.read(promptOutboxProvider.notifier).send(q)),
            ],
          );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
      decoration: BoxDecoration(
        color: hud.elevated.withValues(alpha: 0.6),
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Same height as a chip, so the label lines up with the first row.
          SizedBox(
            height: 32,
            child: Center(
              child: Text(follow ? 'FOLLOW UP:' : 'QUERIES:', style: hudLabel(size: 10, color: scheme.outline)),
            ),
          ),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 32),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...previous, ?current],
                ),
                child: content,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PromptChip extends StatefulWidget {
  const _PromptChip({required this.text, required this.onTap});
  final String text;
  final VoidCallback? onTap;

  @override
  State<_PromptChip> createState() => _PromptChipState();
}

class _PromptChipState extends State<_PromptChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final hot = _hover && widget.onTap != null;
    return Tooltip(
      message: widget.text,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: 6),
            decoration: BoxDecoration(
              color: hud.elevated,
              borderRadius: BorderRadius.circular(Radii.xs),
              border: Border.all(color: hot ? hud.accentHover : scheme.outlineVariant),
            ),
            constraints: const BoxConstraints(maxWidth: 360),
            child: Text(
              widget.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: hot ? (hud.dark ? Tw.amber300 : Tw.cyan600) : scheme.onSurface,
              ),
            ),
          ),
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
  void didUpdateWidget(_Composer old) {
    super.didUpdateWidget(old);
    // The chat page is reused across conversations. Switching from one existing
    // chat to another starts with an empty draft; a new chat getting its id
    // (null -> id, on the first message or attachment) keeps everything.
    // A queued message belongs to its chat's state (ChatNotifier), not to this
    // widget, so it is kept and still sent while another chat is open.
    if (old.conversationId != null && old.conversationId != widget.conversationId) {
      _text.clear();
    }
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Errors are reported through the messenger captured before the first await:
  /// creating a chat navigates, and this state may be gone by the time it fails.
  void _report(ScaffoldMessengerState messenger, Object e) {
    messenger.showSnackBar(
      SnackBar(content: Text('$e'), backgroundColor: Theme.of(messenger.context).colorScheme.error),
    );
  }

  /// Chats are created lazily, on the first message or attachment.
  Future<String> _ensureConversation() async {
    if (widget.conversationId != null) return widget.conversationId!;
    final c = await ref.read(conversationsProvider.notifier).create();
    if (mounted) context.go('/chat/${c.id}');
    return c.id;
  }

  bool _queuedIn(String? id) => id != null && ref.read(chatProvider(id)).value?.queued != null;

  Future<void> _send([String? override]) async {
    final text = (override ?? _text.text).trim();
    if (text.isEmpty || widget.sending || _queuedIn(widget.conversationId)) return;
    if (override == null) _text.clear();
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    try {
      final id = await _ensureConversation();
      // Files attached since the last message go out with this one; the chat waits
      // for them to finish processing (and keeps waiting if the user switches chats).
      await container.read(chatProvider(id).notifier).sendWhenReady(text);
    } catch (e) {
      _report(messenger, e);
    }
    if (mounted) _focus.requestFocus();
  }

  /// Takes a queued message back into the input box.
  void _cancelQueued(String id) {
    final text = ref.read(chatProvider(id).notifier).cancelQueued();
    if (text == null) return;
    _text.text = text;
    _focus.requestFocus();
  }

  Future<void> _attach() async {
    final messenger = ScaffoldMessenger.of(context);
    // Through the container, not this state's ref: the upload must finish even if
    // this widget is rebuilt meanwhile (the provider keeps itself alive).
    final container = ProviderScope.containerOf(context, listen: false);
    final files = await pickUploads();
    if (files.isEmpty) return;
    try {
      final id = await _ensureConversation();
      await container.read(attachmentsProvider(id).notifier).upload(files);
    } catch (e) {
      _report(messenger, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final hud = VisionHud.of(context);
    final scheme = t.colorScheme;
    final id = widget.conversationId;
    final personality = ref.watch(settingsProvider.select((s) => s.personality));
    final small = MediaQuery.sizeOf(context).width < Breakpoints.small;
    // Only files not yet sent with a message; sent ones show on their message.
    final attachments = id == null ? const <Document>[] : ref.watch(pendingAttachmentsProvider(id));
    final chat = id == null ? null : ref.watch(chatProvider(id)).value;
    final queued = chat?.queued;
    // Quick prompts and memory fragments arrive here.
    ref.listen(promptOutboxProvider, (_, next) {
      if (next == null) return;
      final text = ref.read(promptOutboxProvider.notifier).take();
      if (text != null) _send(text);
    });
    final waitingFor = queued != null
        ? chat!.queuedFor
        : [
            for (final d in attachments)
              if (!d.isDone) d.filename,
          ];
    final busy = widget.sending || queued != null;

    return Container(
      padding: EdgeInsets.all(small ? Gap.md : Gap.lg),
      decoration: BoxDecoration(
        color: hud.elevated,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (attachments.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final d in attachments)
                    InputChip(
                      avatar: d.status == 'failed'
                          ? Icon(Icons.error_outline, size: 16, color: scheme.error)
                          : d.isDone
                          ? Icon(modalityIcon(d.modality), size: 16)
                          : const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                      label: Text(
                        d.status == 'failed'
                            ? '${d.filename} · could not be processed'
                            : d.isDone
                            ? d.filename
                            : '${d.filename} · ${pipelineLabels[d.status]}',
                        overflow: TextOverflow.ellipsis,
                        style: d.status == 'failed' ? TextStyle(color: scheme.error) : null,
                      ),
                      tooltip: d.status == 'failed' ? d.error : 'Only searchable in this chat',
                      onPressed: () => context.go('/library/${d.id}'),
                      onDeleted: () => ref.read(attachmentsProvider(id!).notifier).delete(d.id),
                    ),
                ],
              ),
            ),
          if (queued != null && chat!.queuedFailed.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Row(
                children: [
                  Icon(Icons.error_outline, size: 18, color: scheme.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Could not process ${chat.queuedFailed.join(', ')}, so the message was not sent: '
                      '"$queued"',
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(color: scheme.error),
                    ),
                  ),
                  TextButton(
                    onPressed: () => ref.read(chatProvider(id!).notifier).sendAnyway(),
                    child: const Text('SEND ANYWAY'),
                  ),
                  TextButton(onPressed: () => _cancelQueued(id!), child: const Text('CANCEL')),
                ],
              ),
            )
          else if (queued != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.sm),
              child: Row(
                children: [
                  const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Will send when ${waitingFor.join(', ')} ${waitingFor.length > 1 ? 'are' : 'is'} ready: '
                      '"$queued"',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall,
                    ),
                  ),
                  TextButton(onPressed: () => _cancelQueued(id!), child: const Text('CANCEL')),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: CallbackShortcuts(
                  bindings: {const SingleActivator(LogicalKeyboardKey.enter): _send},
                  child: TextField(
                    controller: _text,
                    focusNode: _focus,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 5,
                    // The server's limit (MAX_MESSAGE_CHARS); longer would not fit the prompt.
                    maxLength: maxMessageChars,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                        currentLength > maxMessageChars - 500 ? Text('$currentLength / $maxLength') : null,
                    style: const TextStyle(fontSize: 14, height: 1.4),
                    decoration: InputDecoration(
                      hintText: personality.placeholder,
                      prefixIcon: IconButton(
                        tooltip: 'Attach a file to this chat only',
                        icon: Icon(Icons.attach_file, size: 18, color: scheme.outline),
                        onPressed: _attach,
                      ),
                      suffixIcon: small
                          ? null
                          : Padding(
                              padding: const EdgeInsets.only(right: Gap.md, top: 14),
                              child: Text('ENTER ↵', style: hudLabel(size: 10, color: scheme.outline)),
                            ),
                      suffixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              _TransmitButton(compact: small, busy: busy, waitingFor: waitingFor, onPressed: busy ? null : _send),
            ],
          ),
        ],
      ),
    );
  }
}

/// The glowing TRANSMIT button (cyan in light mode, gold gradient in dark).
class _TransmitButton extends StatefulWidget {
  const _TransmitButton({required this.compact, required this.busy, required this.waitingFor, required this.onPressed});
  final bool compact;
  final bool busy;
  final List<String> waitingFor;
  final VoidCallback? onPressed;

  @override
  State<_TransmitButton> createState() => _TransmitButtonState();
}

class _TransmitButtonState extends State<_TransmitButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final enabled = widget.onPressed != null;
    final colors = _hover && enabled
        ? (hud.dark ? const [Tw.amber400, Tw.amber300] : const [Tw.cyan400, Tw.cyan400])
        : hud.buttonGradient;
    return Tooltip(
      message: widget.waitingFor.isEmpty ? 'Send' : 'Send (waits for ${widget.waitingFor.join(', ')} to finish)',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.forbidden,
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 150),
            opacity: enabled ? 1 : 0.5,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 48,
              padding: EdgeInsets.symmetric(horizontal: widget.compact ? Gap.md : Gap.xl),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors),
                borderRadius: BorderRadius.circular(Radii.sm),
                boxShadow: [
                  BoxShadow(
                    color: hud.buttonGlow.withValues(alpha: _hover && enabled ? 0.55 : hud.buttonGlow.a),
                    blurRadius: _hover && enabled ? 22 : 15,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.busy)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Tw.slate950),
                    )
                  else if (!widget.compact)
                    Text('TRANSMIT', style: hudTitle(size: 13, color: Tw.slate950, spacing: 2)),
                  if (!widget.busy) ...[
                    if (!widget.compact) const SizedBox(width: Gap.sm),
                    const Icon(Icons.keyboard_double_arrow_right, size: 18, color: Tw.slate950),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
