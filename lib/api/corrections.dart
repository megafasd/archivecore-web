import 'api_client.dart';
import 'models.dart';

/// Applies one proposed edit the way the server does in Normal mode: a
/// library item, which every chat searches, gets an override for this chat
/// only; this chat's own attachment is edited at exactly the matched offsets.
Future<AppliedEdit> applyEdit(ApiClient api, String conversationId, CorrectionEdit e) async {
  if (e.isLibrary) {
    final id = await api.createOverride(conversationId, e.chunkId, e.before, e.after);
    return AppliedEdit(
      kind: 'override',
      chunkId: e.chunkId,
      documentId: e.documentId,
      before: e.before,
      after: e.after,
      overrideId: id,
    );
  }
  final r = await api.replaceInChunk(e.chunkId, e.before, e.after, starts: e.starts);
  return AppliedEdit(
    kind: 'edit',
    chunkId: e.chunkId,
    documentId: e.documentId,
    before: e.before,
    after: e.after,
    starts: r.starts,
  );
}

/// Undoes [applyEdit]: deletes the override, or puts the old wording back at
/// exactly the replaced occurrences. A 404/409 means it is already undone or
/// was edited since, which counts as done.
Future<void> undoEdit(ApiClient api, String conversationId, AppliedEdit e) async {
  try {
    if (e.isOverride) {
      if (e.overrideId != null) await api.deleteOverride(conversationId, e.overrideId!);
    } else {
      await api.replaceInChunk(e.chunkId, e.after, e.before, starts: e.starts);
    }
  } on ApiException catch (err) {
    if (err.status != 404 && err.status != 409) rethrow;
  }
}
