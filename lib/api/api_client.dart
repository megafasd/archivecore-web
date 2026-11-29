import 'dart:async';
import 'dart:convert';

import 'package:fetch_client/fetch_client.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';

import 'models.dart';

/// Business Layer base URL including /{API_PREFIX}/v1, set at build time: --dart-define=API_BASE=http://host:3000/rag/v1
const apiBase = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:3000/rag/v1');

final apiProvider = Provider<ApiClient>((ref) => ApiClient(apiBase));

class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;
  @override
  String toString() => message;
}

/// A file to upload, from the picker or a drag-and-drop.
class UploadSource {
  UploadSource({required this.name, required this.size, required this.open, this.mime});
  final String name;
  final int size;
  final Stream<List<int>> Function() open;
  final String? mime;
}

/// One server-sent event.
class SseEvent {
  SseEvent(this.event, this.data);
  final String event;
  final Map<String, dynamic> data;
}

class ApiClient {
  ApiClient(this.base);
  final String base;

  /// fetch() rather than XHR: the default browser client buffers the whole
  /// response, which would hold back a token stream until it finished.
  final http.Client _client = FetchClient(mode: RequestMode.cors);

  Uri url(String path) => Uri.parse('$base$path');

  Future<dynamic> _send(String method, String path, [Object? body]) async {
    final req = http.Request(method, url(path));
    if (body != null) {
      req.headers['content-type'] = 'application/json';
      req.body = jsonEncode(body);
    }
    final res = await http.Response.fromStream(await _client.send(req));
    if (res.statusCode >= 400) throw _error(res.statusCode, res.body);
    if (res.statusCode == 204 || res.body.isEmpty) return null;
    return jsonDecode(utf8.decode(res.bodyBytes));
  }

  ApiException _error(int status, String body) {
    try {
      final msg = (jsonDecode(body) as Map)['message'];
      return ApiException(status, msg is List ? msg.join(', ') : '$msg');
    } catch (_) {
      return ApiException(status, 'HTTP $status');
    }
  }

  Future<Health> health() async => Health(await _send('GET', '/health') as Map<String, dynamic>);

  // ---------- Documents ----------

  Future<List<Document>> libraryDocuments() async => _docs(await _send('GET', '/documents?scope=library'));

  Future<List<Document>> attachments(String conversationId) async =>
      _docs(await _send('GET', '/conversations/$conversationId/attachments'));

  Future<Document> document(String id) async =>
      Document.fromJson(await _send('GET', '/documents/$id') as Map<String, dynamic>);

  Future<List<Chunk>> chunks(String documentId) async =>
      ((await _send('GET', '/documents/$documentId/chunks')) as List)
          .map((c) => Chunk.fromJson(c as Map<String, dynamic>))
          .toList();

  Future<void> deleteDocument(String id) => _send('DELETE', '/documents/$id');

  /// Sets what the user knows about a file (artist, speaker, a correction); empty clears it.
  Future<Document> updateNote(String id, String note) async =>
      Document.fromJson(await _send('PATCH', '/documents/$id', {'note': note}) as Map<String, dynamic>);

  /// Replaces a chunk's text with the user's correction; the server re-embeds it.
  Future<Chunk> updateChunk(String id, String content) async =>
      Chunk.fromJson(await _send('PATCH', '/chunks/$id', {'content': content}) as Map<String, dynamic>);

  /// Applies a correction to this chat's attachment: replaces [before] with
  /// [after] at exactly [starts] (without them, [before] must occur once).
  /// Returns where the replacements now start, for an exact undo. 409 when the
  /// text is gone, ambiguous, or the chunk changed meanwhile.
  Future<({Chunk chunk, List<int> starts})> replaceInChunk(
    String id,
    String before,
    String after, {
    List<int> starts = const [],
  }) async {
    final j = await _send('POST', '/chunks/$id/replace', {
      'before': before,
      'after': after,
      if (starts.isNotEmpty) 'starts': starts,
    }) as Map<String, dynamic>;
    return (
      chunk: Chunk.fromJson(j),
      starts: [for (final n in (j['starts'] as List?) ?? const []) (n as num).toInt()],
    );
  }

  /// A correction to a library chunk that only this conversation reads in
  /// (the shared chunk is unchanged). Returns the override's id, for undo.
  Future<String> createOverride(String conversationId, String chunkId, String before, String after) async {
    final j = await _send('POST', '/conversations/$conversationId/overrides', {
      'chunkId': chunkId,
      'before': before,
      'after': after,
    }) as Map<String, dynamic>;
    return j['id'] as String;
  }

  Future<void> deleteOverride(String conversationId, String overrideId) =>
      _send('DELETE', '/conversations/$conversationId/overrides/$overrideId');

  /// Runs ingestion again on a stored document (page numbers, OCR, how it is embedded).
  Future<Document> reindexDocument(String id) async =>
      Document.fromJson(await _send('POST', '/documents/$id/reindex') as Map<String, dynamic>);

  Future<Document> uploadToLibrary(UploadSource file) => _upload('/documents', file);

  Future<Document> attach(String conversationId, UploadSource file) =>
      _upload('/conversations/$conversationId/attachments', file);

  Future<Document> _upload(String path, UploadSource file) async {
    final req = http.MultipartRequest('POST', url(path));
    final mime = file.mime ?? lookupMimeType(file.name) ?? 'application/octet-stream';
    req.files.add(http.MultipartFile(
      'file',
      http.ByteStream(file.open()),
      file.size,
      filename: file.name,
      contentType: MediaType.parse(mime),
    ));
    final res = await http.Response.fromStream(await _client.send(req));
    if (res.statusCode >= 400) throw _error(res.statusCode, res.body);
    return Document.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Pipeline progress for one document until it is ready or failed.
  Stream<SseEvent> documentEvents(String id) => _sse(http.Request('GET', url('/documents/$id/events')));

  List<Document> _docs(dynamic json) =>
      (json as List).map((d) => Document.fromJson(d as Map<String, dynamic>)).toList();

  // ---------- Conversations ----------

  Future<List<Conversation>> conversations() async => ((await _send('GET', '/conversations')) as List)
      .map((c) => Conversation.fromJson(c as Map<String, dynamic>))
      .toList();

  Future<Conversation> createConversation() async =>
      Conversation.fromJson(await _send('POST', '/conversations', {}) as Map<String, dynamic>);

  Future<void> deleteConversation(String id) => _send('DELETE', '/conversations/$id');

  Future<List<Message>> messages(String conversationId) async =>
      ((await _send('GET', '/conversations/$conversationId/messages')) as List)
          .map((m) => Message.fromJson(m as Map<String, dynamic>))
          .toList();

  /// Sends a message, with the ids of the chat attachments sent along with it;
  /// yields `retrieval`, then `token`s, then `done` (or `error`).
  Stream<SseEvent> sendMessage(
    String conversationId,
    String content, {
    List<String> attachmentIds = const [],
    String personality = 'neutral',
    bool applyCorrections = false,
  }) {
    final req = http.Request('POST', url('/conversations/$conversationId/messages'))
      ..headers['content-type'] = 'application/json'
      ..body = jsonEncode({
        'content': content,
        'attachmentIds': attachmentIds,
        'personality': personality,
        'applyCorrections': applyCorrections,
      });
    return _sse(req);
  }

  Stream<SseEvent> _sse(http.BaseRequest req) async* {
    req.headers['accept'] = 'text/event-stream';
    final res = await _client.send(req);
    if (res.statusCode >= 400) {
      throw _error(res.statusCode, await res.stream.bytesToString());
    }
    var event = 'message';
    final data = StringBuffer();
    await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
      if (line.isEmpty) {
        if (data.isNotEmpty) {
          yield SseEvent(event, jsonDecode(data.toString()) as Map<String, dynamic>);
        }
        event = 'message';
        data.clear();
      } else if (line.startsWith('event:')) {
        event = line.substring(6).trim();
      } else if (line.startsWith('data:')) {
        data.write(line.substring(5).trimLeft());
      }
    }
  }
}
