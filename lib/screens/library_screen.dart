import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../state/documents.dart';
import '../theme/app_theme.dart';
import '../theme/fonts.dart';
import '../theme/tokens.dart';
import '../widgets/common.dart';
import '../widgets/hud/hud.dart';
import '../widgets/upload_drop_zone.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final docs = ref.watch(libraryProvider);

    final hud = VisionHud.of(context);
    final small = MediaQuery.sizeOf(context).width < Breakpoints.small;
    final count = docs.value?.length ?? 0;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1040),
        child: Padding(
          padding: EdgeInsets.all(small ? Gap.md : Gap.xxl),
          child: HudFrame(
            clip: true,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(small ? Gap.lg : Gap.xxl, Gap.xl, small ? Gap.lg : Gap.xxl, Gap.sm),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        HudSectionTitle(
                          'Archive // knowledge base',
                          diamond: hud.dark ? Tw.amber400 : Tw.cyan400,
                          trailing: hudTrailing(context, '$count item${count == 1 ? '' : 's'}'),
                        ),
                        Text(
                          'Files here are split into chunks, embedded as vectors and searched for every chat. '
                          'Open a file to inspect its chunks.',
                          style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: Gap.lg),
                        UploadDropZone(
                          onFiles: (files) {
                            final messenger = ScaffoldMessenger.of(context);
                            ref.read(libraryProvider.notifier).upload(files).catchError((Object e) {
                              messenger.showSnackBar(
                                SnackBar(content: Text('$e'), backgroundColor: t.colorScheme.error),
                              );
                            });
                          },
                        ),
                        const SizedBox(height: Gap.xl),
                      ],
                    ),
                  ),
                ),
                switch (docs) {
                  AsyncValue(:final value?) when value.isEmpty => const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No files yet',
                      body: 'Upload a document, a recording or a video to start.',
                    ),
                  ),
                  AsyncValue(:final value?) => SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: small ? Gap.lg : Gap.xxl),
                    sliver: SliverList.separated(
                      itemCount: value.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => DocumentTile(value[i]),
                    ),
                  ),
                  AsyncValue(:final error?) => SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(icon: Icons.cloud_off, title: 'Cannot reach the API', body: '$error'),
                  ),
                  _ => const SliverFillRemaining(child: Center(child: CircularProgressIndicator(strokeWidth: 2))),
                },
                const SliverToBoxAdapter(child: SizedBox(height: Gap.xxl)),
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

    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    // On a phone the chip and two icon buttons left the name about ten
    // characters: there the actions go behind a menu and the name may wrap.
    final small = MediaQuery.sizeOf(context).width < Breakpoints.small;
    final canReindex = doc.status == 'ready' || doc.status == 'failed';

    Future<void> reindex() async {
      try {
        await ref.read(apiProvider).reindexDocument(doc.id);
        ref.invalidate(libraryProvider);
      } catch (e) {
        if (context.mounted) showError(context, e);
      }
    }

    Future<void> delete() async {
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
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        dense: compact,
        leading: Icon(modalityIcon(doc.modality), color: hud.accentText),
        title: Text(
          doc.filename,
          maxLines: small ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: hudLabel(size: 13, weight: FontWeight.w600, color: scheme.onSurface, spacing: 0),
        ),
        subtitle: Text(details.toUpperCase(), style: hudLabel(size: 10, color: scheme.onSurfaceVariant)),
        onTap: () => context.go('/library/${doc.id}'),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusChip(doc),
            if (small)
              PopupMenuButton<VoidCallback>(
                tooltip: 'Actions',
                icon: const Icon(Icons.more_vert),
                onSelected: (action) => action(),
                itemBuilder: (_) => [
                  if (canReindex)
                    PopupMenuItem(
                      value: reindex,
                      child: const ListTile(leading: Icon(Icons.refresh), title: Text('Reindex')),
                    ),
                  PopupMenuItem(
                    value: delete,
                    child: const ListTile(leading: Icon(Icons.delete_outline), title: Text('Delete')),
                  ),
                ],
              )
            else ...[
              if (canReindex)
                IconButton(
                  tooltip: 'Reindex (picks up page numbers, OCR and better search)',
                  icon: const Icon(Icons.refresh),
                  onPressed: reindex,
                ),
              IconButton(tooltip: 'Delete', icon: const Icon(Icons.delete_outline), onPressed: delete),
            ],
          ],
        ),
      ),
    );
  }
}
