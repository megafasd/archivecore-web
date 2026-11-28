import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../state/documents.dart';
import '../widgets/common.dart';
import '../widgets/media_player.dart';

/// Shows how a file was turned into searchable chunks: text, approximate token
/// count, timestamps, keyframe and the start of each embedding vector.
class ChunkInspectorScreen extends ConsumerStatefulWidget {
  const ChunkInspectorScreen({super.key, required this.documentId});
  final String documentId;

  @override
  ConsumerState<ChunkInspectorScreen> createState() => _ChunkInspectorScreenState();
}

class _ChunkInspectorScreenState extends ConsumerState<ChunkInspectorScreen> {
  VideoPlayerController? _player;

  @override
  Widget build(BuildContext context) {
    final doc = ref.watch(documentProvider(widget.documentId));
    final chunks = ref.watch(chunksProvider(widget.documentId));

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => context.go('/library')),
        title: Text(doc.value?.filename ?? 'Document'),
        actions: [
          IconButton(
            tooltip: 'Reload',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(documentProvider(widget.documentId));
              ref.invalidate(chunksProvider(widget.documentId));
            },
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: switch ((doc, chunks)) {
            (AsyncValue(:final error?), _) || (_, AsyncValue(:final error?)) =>
              EmptyState(icon: Icons.error_outline, title: 'Could not load', body: '$error'),
            (AsyncValue(value: final d?), AsyncValue(value: final cs?)) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Summary(doc: d, chunks: cs),
                const SizedBox(height: 12),
                _NoteField(doc: d),
                if (d.modality != 'text') ...[
                  const SizedBox(height: 12),
                  MediaPlayer(
                    documentId: d.id,
                    isVideo: d.modality == 'video',
                    controllerOut: (c) => _player = c,
                  ),
                ],
                const SizedBox(height: 16),
                if (cs.isEmpty)
                  EmptyState(
                    icon: Icons.hourglass_empty,
                    title: d.isDone ? 'No chunks' : 'Still processing (${pipelineLabels[d.status]})',
                  ),
                for (final c in cs) ...[
                  _ChunkCard(
                    chunk: c,
                    onSeek: _player == null ? null : () => _player!.seekTo(Duration(milliseconds: c.startMs)).then((_) => _player!.play()),
                    onEdit: () => _editChunk(c),
                  ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ),
    );
  }

  /// Lets the user correct a chunk's text, e.g. a misheard lyric. The server re-embeds it.
  Future<void> _editChunk(Chunk chunk) async {
    final controller = TextEditingController(text: chunk.content);
    final saved = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Correct chunk #${chunk.chunkIndex}'),
        content: SizedBox(
          width: 640,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Fix what the transcript got wrong. The text is embedded again, '
                'and the chatbot treats it as corrected by you.',
                style: Theme.of(c).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                minLines: 6,
                maxLines: 16,
                decoration: const InputDecoration(border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || saved.trim() == chunk.content.trim()) return;
    try {
      await ref.read(apiProvider).updateChunk(chunk.id, saved);
      ref.invalidate(chunksProvider(widget.documentId));
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }
}

/// What the user knows about the file (artist, speaker, a correction). The chatbot treats it as authoritative.
class _NoteField extends ConsumerStatefulWidget {
  const _NoteField({required this.doc});
  final Document doc;

  @override
  ConsumerState<_NoteField> createState() => _NoteFieldState();
}

class _NoteFieldState extends ConsumerState<_NoteField> {
  late final _controller = TextEditingController(text: widget.doc.note);
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _changed => _controller.text.trim() != widget.doc.note.trim();

  Future<void> _save() async {
    if (!_changed || _saving) return;
    setState(() => _saving = true);
    try {
      await ref.read(apiProvider).updateNote(widget.doc.id, _controller.text.trim());
      ref.invalidate(documentProvider(widget.doc.id));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Note saved')));
      }
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      maxLength: 500,
      minLines: 1,
      maxLines: 3,
      onChanged: (_) => setState(() {}),
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'Note about this file',
        hintText: 'e.g. Artist: Ivo Brandt. Song: I\'m in the Band.',
        helperText: 'The chatbot treats this as true for this file.',
        border: const OutlineInputBorder(),
        suffixIcon: _saving
            ? const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
            : IconButton(tooltip: 'Save note', icon: const Icon(Icons.check), onPressed: _changed ? _save : null),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.doc, required this.chunks});
  final Document doc;
  final List<Chunk> chunks;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final tokens = chunks.fold<int>(0, (s, c) => s + c.tokenCount);
    final dim = chunks.isEmpty ? 0 : chunks.first.embeddingDim;
    Widget stat(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(value, style: t.textTheme.titleLarge),
        Text(label, style: t.textTheme.labelMedium?.copyWith(color: t.colorScheme.outline)),
      ],
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 32,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StatusChip(doc),
            stat('modality', doc.modality),
            stat('chunks', '${chunks.length}'),
            stat('tokens (approx.)', '$tokens'),
            stat('vector dimensions', '$dim'),
            if (doc.durationMs > 0) stat('duration', formatMs(doc.durationMs)),
            stat('size', formatBytes(doc.sizeBytes)),
          ],
        ),
      ),
    );
  }
}

class _ChunkCard extends StatelessWidget {
  const _ChunkCard({required this.chunk, this.onSeek, this.onEdit});
  final Chunk chunk;
  final VoidCallback? onSeek;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (chunk.frameUrl != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network('$apiBase${chunk.frameUrl}', width: 160, height: 90, fit: BoxFit.cover),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('#${chunk.chunkIndex}', style: t.textTheme.titleSmall),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('~${chunk.tokenCount} tokens'),
                      ),
                      if (chunk.hasTimeline)
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.play_arrow, size: 16),
                          label: Text('${formatMs(chunk.startMs)} – ${formatMs(chunk.endMs)}'),
                          onPressed: onSeek,
                        ),
                      EmbeddingBars(chunk.embeddingPreview, dim: chunk.embeddingDim),
                      if (chunk.edited)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.edit_note, size: 16),
                          label: const Text('edited'),
                          backgroundColor: t.colorScheme.secondaryContainer,
                        ),
                      IconButton(
                        tooltip: 'Correct this text',
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: onEdit,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SelectableText(chunk.content, style: t.textTheme.bodyMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
