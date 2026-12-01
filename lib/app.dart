import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'api/api_client.dart';
import 'api/models.dart';
import 'screens/chat_screen.dart';
import 'screens/chunk_inspector_screen.dart';
import 'screens/library_screen.dart';
import 'screens/matrix_sidebar.dart';
import 'state/documents.dart';
import 'state/last_chat.dart';
import 'state/settings.dart';
import 'theme/app_theme.dart';
import 'theme/fonts.dart';
import 'theme/tokens.dart';
import 'widgets/hud/hud.dart';
import 'widgets/hud/hud_header.dart';

final _router = GoRouter(
  initialLocation: '/chat',
  routes: [
    ShellRoute(
      builder: (context, state, child) => _Shell(
        location: state.uri.path,
        conversationId: state.uri.path.startsWith('/chat/') ? state.pathParameters['id'] : null,
        child: child,
      ),
      routes: [
        GoRoute(path: '/chat', pageBuilder: (_, _) => chatPage(null)),
        GoRoute(path: '/chat/:id', pageBuilder: (_, s) => chatPage(s.pathParameters['id'])),
        GoRoute(path: '/library', pageBuilder: (_, s) => fadePage(s, const LibraryScreen())),
        GoRoute(
          path: '/library/:id',
          pageBuilder: (_, s) => fadePage(s, ChunkInspectorScreen(documentId: s.pathParameters['id']!)),
        ),
      ],
    ),
  ],
);

/// Both chat routes are one page (same key): the Navigator updates it in place,
/// so opening a chat, or the first message moving `/chat` to `/chat/:id`, plays no
/// transition and keeps the composer, sidebar and sessions state.
Page<void> chatPage(String? conversationId) =>
    NoTransitionPage(key: const ValueKey('chat-page'), child: ChatScreen(conversationId: conversationId));

/// Other pages change with a short fade only (Flutter's default zooms on Windows).
Page<void> fadePage(GoRouterState state, Widget child) => CustomTransitionPage(
  key: state.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 150),
  reverseTransitionDuration: const Duration(milliseconds: 150),
  transitionsBuilder: (_, animation, _, child) =>
      FadeTransition(opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut), child: child),
);

class RagApp extends ConsumerWidget {
  const RagApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp.router(
      title: 'Archive Core',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      themeAnimationDuration: const Duration(milliseconds: 350),
      routerConfig: _router,
    );
  }
}

/// Header on every route, the grid background, and the sessions / matrix
/// drawers on narrow screens.
class _Shell extends ConsumerStatefulWidget {
  const _Shell({required this.location, required this.conversationId, required this.child});
  final String location;
  final String? conversationId;
  final Widget child;

  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  @override
  void initState() {
    super.initState();
    _rememberChat();
  }

  @override
  void didUpdateWidget(_Shell old) {
    super.didUpdateWidget(old);
    if (old.location != widget.location) _rememberChat();
  }

  /// An open chat becomes the "last chat"; a new empty chat clears it; other
  /// pages (archive, inspector) leave it, so CHAT can return to it.
  void _rememberChat() {
    final location = widget.location;
    if (!location.startsWith('/chat')) return;
    final id = widget.conversationId;
    // After this frame: providers must not change while the tree builds.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(lastChatProvider.notifier).set(id);
    });
  }

  final _scaffold = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final onChat = widget.location.startsWith('/chat');
    final sessionsInDrawer = onChat && width < Breakpoints.sessionsInline;
    final matrixInDrawer = onChat && width < Breakpoints.sidebarInline;

    return Scaffold(
      key: _scaffold,
      drawer: sessionsInDrawer
          ? Drawer(
              width: Widths.sessions + 40,
              child: GridBackground(
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.lg),
                    child: SessionsPanel(selectedId: widget.conversationId),
                  ),
                ),
              ),
            )
          : null,
      endDrawer: matrixInDrawer
          ? Drawer(
              width: Widths.sidebar + 32,
              child: GridBackground(
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(Gap.lg),
                    child: MatrixSidebar(conversationId: widget.conversationId),
                  ),
                ),
              ),
            )
          : null,
      body: Column(
        children: [
          HudHeader(
            location: widget.location,
            conversationId: widget.conversationId,
            onOpenSessions: sessionsInDrawer ? () => _scaffold.currentState?.openDrawer() : null,
            onOpenMatrix: matrixInDrawer ? () => _scaffold.currentState?.openEndDrawer() : null,
            onShowHealth: () => showDialog<void>(context: context, builder: (_) => const HealthDialog()),
          ),
          Expanded(child: GridBackground(child: widget.child)),
        ],
      ),
    );
  }
}

class HealthDialog extends ConsumerWidget {
  const HealthDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);
    final scheme = Theme.of(context).colorScheme;
    final hud = VisionHud.of(context);
    Widget row(String name, bool ok, String? detail) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(ok ? Icons.check_circle_outline : Icons.error_outline, color: ok ? hud.okText : scheme.error),
      title: Text(name.toUpperCase(), style: hudLabel(size: 12, weight: FontWeight.w600, color: scheme.onSurface)),
      subtitle: detail == null ? null : Text(detail, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
    );
    Widget info(String title, String body) => Padding(
      padding: const EdgeInsets.only(top: Gap.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title.toUpperCase(), style: hudLabel(size: 10, color: scheme.outline)),
          const SizedBox(height: 2),
          Text(body, style: hudLabel(size: 12, color: scheme.onSurface, spacing: 0)),
        ],
      ),
    );
    return AlertDialog(
      title: const Text('SYSTEM STATUS'),
      content: SizedBox(
        width: 440,
        child: switch (health) {
          AsyncValue(value: final Health h?) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              row('Business Layer', true, apiBase),
              for (final (key, label) in [
                ('database', 'Postgres + pgvector (via gRPC)'),
                ('ollama', 'Ollama'),
                ('whisper', 'Whisper'),
              ])
                row(label, h.check(key), (h.json[key] as Map?)?['detail'] as String?),
              const Divider(height: Gap.xl),
              info(
                'Models',
                'chat ${h.models['chat']} · embeddings ${h.models['embed']} (${h.models['embedDim']}-d)\n'
                    'speech ${h.models['whisper']} · context ${h.models['numCtx']} tokens',
              ),
              info(
                'Retrieval',
                'chunks ~${h.rag['chunkTokens']} tokens, ${h.rag['chunkOverlap']} overlap · '
                    'top ${h.rag['topK']} · min similarity ${h.rag['minSimilarity']}',
              ),
            ],
          ),
          AsyncValue(:final error?) => row('Business Layer', false, '$error'),
          _ => const LinearProgressIndicator(),
        },
      ),
      actions: [
        TextButton(onPressed: () => ref.invalidate(healthProvider), child: const Text('RECHECK')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('CLOSE')),
      ],
    );
  }
}
