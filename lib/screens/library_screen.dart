import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/models.dart';
import '../state/documents.dart';
import '../widgets/common.dart';
import '../widgets/upload_drop_zone.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final docs = ref.watch(libraryProvider);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Knowledge base', style: t.textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        Text(
                          'Files here are split into chunks, embedded as vectors and searched for every chat. '
                          'Open a file to inspect its chunks.',
                          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.outline),
                        ),
                        const SizedBox(height: 16),
                        UploadDropZone(
                          onFiles: (files) => ref
                              .read(libraryProvider.notifier)
                              .upload(files)
                              .catchError((Object e) {
                                if (context.mounted) showError(context, e);
                              }),
                        ),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
                switch (docs) {
                  AsyncValue(:final value?) when value.isEmpty => const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.folder_open,
                      title: 'No files yet',
                      body: 'Upload a document, a recording or a video to start.',
                    ),
                  ),
                  AsyncValue(:final value?) => SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.separated(
                      itemCount: value.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => DocumentTile(value[i]),
                    ),
                  ),
                  AsyncValue(:final error?) => SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(icon: Icons.cloud_off, title: 'Cannot reach the API', body: '$error'),
                  ),
                  _ => const SliverFillRemaining(child: Center(child: CircularProgressIndicator())),
                },
                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class DocumentTile extends ConsumerWidget {
  const DocumentTile(this.doc, {super.key, this.compact = false, this.onDelete});
  final Document doc;
  final bool compact;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final details = [
      formatBytes(doc.sizeBytes),
      if (doc.durationMs > 0) formatMs(doc.durationMs),
      if (doc.status == 'ready') '${doc.chunkCount} chunk${doc.chunkCount == 1 ? '' : 's'}',
    ].join(' · ');

    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        dense: compact,
        leading: Icon(modalityIcon(doc.modality)),
        title: Text(doc.filename, overflow: TextOverflow.ellipsis),
        subtitle: Text(details),
        onTap: () => context.go('/library/${doc.id}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusChip(doc),
            IconButton(
              tooltip: 'Delete',
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (c) => AlertDialog(
                    title: Text('Delete ${doc.filename}?'),
                    content: const Text('Its chunks and vectors are removed too.'),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                      FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
                    ],
                  ),
                );
                if (ok != true) return;
                try {
                  if (onDelete != null) {
                    onDelete!();
                  } else {
                    await ref.read(libraryProvider.notifier).delete(doc.id);
                  }
                } catch (e) {
                  if (context.mounted) showError(context, e);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
