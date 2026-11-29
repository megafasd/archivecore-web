import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/models.dart';

/// A list of documents that keeps itself up to date: each document still in the
/// pipeline is followed over server-sent events until it is ready or failed.
abstract class LiveDocumentsNotifier extends AsyncNotifier<List<Document>> {
  final _watching = <String, StreamSubscription<SseEvent>>{};

  ApiClient get api => ref.read(apiProvider);

  Future<List<Document>> load();
  Future<Document> uploadOne(UploadSource file);

  @override
  Future<List<Document>> build() async {
    ref.onDispose(() {
      for (final s in _watching.values) {
        s.cancel();
      }
      _watching.clear();
    });
    final docs = await load();
    for (final d in docs.where((d) => !d.isDone)) {
      _watch(d.id);
    }
    return docs;
  }

  List<Document> get _current => state.value ?? const [];

  /// Uploads files one after another and starts following each one.
  /// Throws after the batch if any file was rejected, so the caller can show why.
  ///
  /// The provider stays alive for the whole batch, so an upload started by a
  /// widget that goes away (e.g. the first attachment of a new chat, which
  /// navigates) still lands in the list.
  Future<void> upload(List<UploadSource> files) async {
    final link = ref.keepAlive();
    final errors = <String>[];
    try {
      for (final f in files) {
        try {
          final doc = await uploadOne(f);
          if (!ref.mounted) continue;
          state = AsyncData([doc, ..._current]);
          _watch(doc.id);
        } catch (e) {
          errors.add('${f.name}: $e');
        }
      }
    } finally {
      link.close();
    }
    if (errors.isNotEmpty) throw Exception(errors.join('\n'));
  }

  Future<void> delete(String id) async {
    await _watching.remove(id)?.cancel();
    await api.deleteDocument(id);
    state = AsyncData(_current.where((d) => d.id != id).toList());
  }

  Future<void> refresh() async {
    state = AsyncData(await load());
  }

  void _watch(String id) {
    if (_watching.containsKey(id)) return;
    _watching[id] = api.documentEvents(id).listen(
      (e) {
        final status = e.data['status'] as String;
        _replace(id, (d) => d.withProgress(
          status: status,
          error: e.data['error'] as String?,
          progress: (e.data['progress'] as num?)?.toDouble(),
          message: e.data['message'] as String?,
        ));
      },
      onDone: () async {
        _watching.remove(id);
        // Re-read for the final chunk count and duration.
        try {
          final fresh = await api.document(id);
          _replace(id, (_) => fresh);
        } catch (_) {}
      },
      onError: (_) => _watching.remove(id),
      cancelOnError: true,
    );
  }

  void _replace(String id, Document Function(Document) update) {
    if (!ref.mounted) return;
    state = AsyncData([for (final d in _current) d.id == id ? update(d) : d]);
  }
}

class LibraryNotifier extends LiveDocumentsNotifier {
  @override
  Future<List<Document>> load() => api.libraryDocuments();

  @override
  Future<Document> uploadOne(UploadSource file) => api.uploadToLibrary(file);
}

final libraryProvider = AsyncNotifierProvider<LibraryNotifier, List<Document>>(LibraryNotifier.new);

/// Files attached to one conversation: searchable only inside it.
class AttachmentsNotifier extends LiveDocumentsNotifier {
  AttachmentsNotifier(this.conversationId);
  final String conversationId;

  @override
  Future<List<Document>> load() => api.attachments(conversationId);

  @override
  Future<Document> uploadOne(UploadSource file) => api.attach(conversationId, file);
}

final attachmentsProvider = AsyncNotifierProvider.autoDispose
    .family<AttachmentsNotifier, List<Document>, String>(AttachmentsNotifier.new);

final chunksProvider = FutureProvider.autoDispose.family<List<Chunk>, String>(
  (ref, documentId) => ref.read(apiProvider).chunks(documentId),
);

final documentProvider = FutureProvider.autoDispose.family<Document, String>(
  (ref, id) => ref.read(apiProvider).document(id),
);

/// Backend health, refreshed every 30s while something watches it.
final healthProvider = FutureProvider<Health>((ref) {
  final timer = Timer(const Duration(seconds: 30), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
  return ref.read(apiProvider).health();
});
