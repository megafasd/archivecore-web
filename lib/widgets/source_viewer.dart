import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../state/documents.dart';
import 'chunk_edit.dart';
import 'common.dart';
import 'media_player.dart';

/// Opens the source of a citation or retrieved chunk: plays audio/video from
/// the chunk's timestamp and shows its keyframe and full text.
Future<void> showSource(BuildContext context, RetrievalHit hit) {
  return showDialog(context: context, builder: (_) => _SourceDialog(hit));
}

class _SourceDialog extends ConsumerWidget {
  const _SourceDialog(this.hit);
  final RetrievalHit hit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    // Citations from earlier sessions only store a snippet; load the full chunk.
    final chunks = ref.watch(chunksProvider(hit.documentId));
    final chunk = chunks.value?.where((c) => c.id == hit.chunkId).firstOrNull;
    final text = chunk?.content ?? hit.content;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760, maxHeight: 820),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(modalityIcon(hit.modality)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(hit.filename, style: t.textTheme.titleMedium, overflow: TextOverflow.ellipsis)),
                  if (hit.startMs >= 0)
                    Chip(label: Text('${formatMs(hit.startMs)} – ${formatMs(hit.endMs)}')),
                  if (hit.page > 0) Chip(label: Text('p. ${hit.page}')),
                  IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
                ],
              ),
              Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('similarity ', style: t.textTheme.labelMedium),
                  SimilarityBar(hit.similarity),
                  const SizedBox(width: 12),
                ]),
                // Fallback when the chat did not catch a correction.
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Correct this text'),
                  onPressed: chunk == null ? null : () => editChunkText(context, ref, chunk),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.sticky_note_2_outlined, size: 18),
                  label: const Text('Edit note'),
                  onPressed: () => editNote(context, ref, hit.documentId),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.manage_search, size: 18),
                  label: const Text('Open in chunk inspector'),
                  onPressed: () {
                    Navigator.pop(context);
                    context.go('/library/${hit.documentId}');
                  },
                ),
              ]),
              const SizedBox(height: 12),
              if (hit.modality == 'audio' || hit.modality == 'video')
                MediaPlayer(documentId: hit.documentId, isVideo: hit.modality == 'video', startMs: hit.startMs),
              if (hit.hasFrame) ...[
                const SizedBox(height: 12),
                Text(
                  hit.modality == 'image' ? 'The image (sent to the vision model)' : 'Keyframe sent to the vision model',
                  style: t.textTheme.labelMedium,
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    '$apiBase/frames/${hit.chunkId}',
                    // An image item is the whole source, so it gets more room than a keyframe.
                    height: hit.modality == 'image' ? 320 : 180,
                    fit: BoxFit.contain,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: t.colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SingleChildScrollView(child: SelectableText(text)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
