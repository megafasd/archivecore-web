import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../state/documents.dart';
import 'common.dart';

/// The longest note the server accepts.
const maxNoteLength = 500;

/// Lets the user correct a chunk's text, e.g. a misheard lyric. The server
/// re-embeds it. Used by the chunk inspector and the source viewer.
/// Returns true when the text was saved.
Future<bool> editChunkText(BuildContext context, WidgetRef ref, Chunk chunk) async {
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
  if (saved == null || saved.trim() == chunk.content.trim()) return false;
  try {
    await ref.read(apiProvider).updateChunk(chunk.id, saved);
    ref.invalidate(chunksProvider(chunk.documentId));
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// Edits what the user knows about a file (artist, speaker, a correction).
/// Loads the current note first. Returns true when the note was saved.
Future<bool> editNote(BuildContext context, WidgetRef ref, String documentId) async {
  final Document doc;
  try {
    doc = await ref.read(apiProvider).document(documentId);
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
  if (!context.mounted) return false;
  final controller = TextEditingController(text: doc.note);
  final saved = await showDialog<String>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Note about ${doc.filename}'),
      content: SizedBox(
        width: 560,
        child: TextField(
          controller: controller,
          autofocus: true,
          maxLength: maxNoteLength,
          minLines: 2,
          maxLines: 5,
          decoration: const InputDecoration(
            hintText: 'e.g. Artist: Ivo Brandt. Song: I\'m in the Band.',
            helperText: 'The chatbot treats this as true for this file.',
            border: OutlineInputBorder(),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(c, controller.text), child: const Text('Save')),
      ],
    ),
  );
  controller.dispose();
  if (saved == null || saved.trim() == doc.note.trim()) return false;
  try {
    await ref.read(apiProvider).updateNote(documentId, saved.trim());
    ref.invalidate(documentProvider(documentId));
    return true;
  } catch (e) {
    if (context.mounted) showError(context, e);
    return false;
  }
}

/// Adds [text] to a file's note (as its own sentence), unless it is already
/// there. Throws when the result would be longer than the server allows.
Future<Document> appendToNote(ApiClient api, String documentId, String text) async {
  final doc = await api.document(documentId);
  final current = doc.note.trim();
  final addition = text.trim();
  if (current.toLowerCase().contains(addition.toLowerCase())) return doc;
  final sentence = RegExp(r'[.!?]$').hasMatch(addition) ? addition : '$addition.';
  final note = current.isEmpty
      ? sentence
      : '${RegExp(r'[.!?]$').hasMatch(current) ? current : '$current.'} $sentence';
  if (note.length > maxNoteLength) {
    throw ApiException(400, 'The note would be longer than $maxNoteLength characters; edit it in the chunk inspector.');
  }
  return api.updateNote(documentId, note);
}
