import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'api/api_client.dart';
import 'api/models.dart';
import 'screens/chat_screen.dart';
import 'screens/chunk_inspector_screen.dart';
import 'screens/library_screen.dart';
import 'state/documents.dart';

final _router = GoRouter(
  initialLocation: '/chat',
  routes: [
    ShellRoute(
      builder: (context, state, child) => _Shell(location: state.uri.path, child: child),
      routes: [
        GoRoute(path: '/chat', builder: (_, _) => const ChatScreen()),
        GoRoute(path: '/chat/:id', builder: (_, s) => ChatScreen(conversationId: s.pathParameters['id'])),
        GoRoute(path: '/library', builder: (_, _) => const LibraryScreen()),
        GoRoute(
          path: '/library/:id',
          builder: (_, s) => ChunkInspectorScreen(documentId: s.pathParameters['id']!),
        ),
      ],
    ),
  ],
);

class RagApp extends StatelessWidget {
  const RagApp({super.key});

  @override
  Widget build(BuildContext context) {
    ThemeData theme(Brightness b) => ThemeData(
      colorSchemeSeed: const Color(0xFF3B6EF5),
      brightness: b,
      useMaterial3: true,
      visualDensity: VisualDensity.standard,
    );
    return MaterialApp.router(
      title: 'RAG Chat',
      debugShowCheckedModeBanner: false,
      theme: theme(Brightness.light),
      darkTheme: theme(Brightness.dark),
      routerConfig: _router,
    );
  }
}

/// Navigation rail plus a live health indicator for every backend dependency.
class _Shell extends StatelessWidget {
  const _Shell({required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final index = location.startsWith('/library') ? 1 : 0;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    void go(int i) => context.go(i == 0 ? '/chat' : '/library');

    if (narrow) {
      return Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: go,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.chat_bubble_outline), label: 'Chat'),
            NavigationDestination(icon: Icon(Icons.folder_outlined), label: 'Knowledge base'),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: index,
            onDestinationSelected: go,
            labelType: NavigationRailLabelType.all,
            leading: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Icon(Icons.hub_outlined, size: 32),
            ),
            trailing: const Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(padding: EdgeInsets.only(bottom: 16), child: _HealthButton()),
              ),
            ),
            destinations: const [
              NavigationRailDestination(icon: Icon(Icons.chat_bubble_outline), label: Text('Chat')),
              NavigationRailDestination(icon: Icon(Icons.folder_outlined), label: Text('Knowledge\nbase', textAlign: TextAlign.center)),
            ],
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _HealthButton extends ConsumerWidget {
  const _HealthButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);
    final scheme = Theme.of(context).colorScheme;
    final color = switch (health) {
      AsyncValue(:final value?) => value.ok ? Colors.green : Colors.orange,
      AsyncValue(hasError: true) => scheme.error,
      _ => scheme.outline,
    };
    return IconButton(
      tooltip: 'System status',
      icon: Icon(Icons.circle, color: color, size: 14),
      onPressed: () {
        ref.invalidate(healthProvider);
        showDialog(context: context, builder: (_) => const _HealthDialog());
      },
    );
  }
}

class _HealthDialog extends ConsumerWidget {
  const _HealthDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(healthProvider);
    Widget row(String name, bool ok, String? detail) => ListTile(
      dense: true,
      leading: Icon(ok ? Icons.check_circle : Icons.error, color: ok ? Colors.green : Colors.red),
      title: Text(name),
      subtitle: detail == null ? null : Text(detail),
    );
    return AlertDialog(
      title: const Text('System status'),
      content: SizedBox(
        width: 420,
        child: switch (health) {
          AsyncValue(value: final Health h?) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              row('Business Layer', true, apiBase),
              for (final (key, label) in [('database', 'Postgres + pgvector (via gRPC)'), ('ollama', 'Ollama'), ('whisper', 'Whisper')])
                row(label, h.check(key), (h.json[key] as Map?)?['detail'] as String?),
              const Divider(),
              ListTile(
                dense: true,
                title: const Text('Models'),
                subtitle: Text(
                  'chat ${h.models['chat']} · embeddings ${h.models['embed']} (${h.models['embedDim']}-d)\n'
                  'speech ${h.models['whisper']} · context ${h.models['numCtx']} tokens',
                ),
              ),
              ListTile(
                dense: true,
                title: const Text('Retrieval'),
                subtitle: Text(
                  'chunks ~${h.rag['chunkTokens']} tokens, ${h.rag['chunkOverlap']} overlap · '
                  'top ${h.rag['topK']} · min similarity ${h.rag['minSimilarity']}',
                ),
              ),
            ],
          ),
          AsyncValue(:final error?) => row('Business Layer', false, '$error'),
          _ => const LinearProgressIndicator(),
        },
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    );
  }
}
