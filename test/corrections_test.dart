import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/corrections.dart';
import 'package:rag_chat/api/models.dart';

/// Records the calls apply/undo make; everything else is unused.
class _FakeApi implements ApiClient {
  final calls = <String>[];
  Object? failWith;

  @override
  Future<({Chunk chunk, List<int> starts})> replaceInChunk(
    String id,
    String before,
    String after, {
    List<int> starts = const [],
  }) async {
    if (failWith != null) throw failWith!;
    calls.add('replace $id "$before"→"$after" at $starts');
    return (chunk: _chunk, starts: [for (final s in starts) s + 1]);
  }

  @override
  Future<String> createOverride(String conversationId, String chunkId, String before, String after) async {
    if (failWith != null) throw failWith!;
    calls.add('override $conversationId $chunkId "$before"→"$after"');
    return 'ov-1';
  }

  @override
  Future<void> deleteOverride(String conversationId, String overrideId) async {
    if (failWith != null) throw failWith!;
    calls.add('delete $conversationId $overrideId');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _chunk = Chunk.fromJson({
  'id': 'k1',
  'documentId': 'd1',
  'chunkIndex': 0,
  'content': 'x',
  'tokenCount': 1,
  'startMs': -1,
  'endMs': -1,
  'embeddingDim': 2,
  'embeddingPreview': <double>[],
});

CorrectionEdit _edit(String scope) => CorrectionEdit.fromJson({
  'chunkId': 'k1',
  'documentId': 'd1',
  'filename': 'song.mp3',
  'modality': 'audio',
  'startMs': 0,
  'endMs': 30000,
  'before': 'top of my lip',
  'after': 'top of my mind',
  'context': '…',
  'occurrences': 2,
  'confident': true,
  'starts': [4, 40],
  'scope': scope,
});

void main() {
  test('parses where an edit goes and which occurrences it changes', () {
    final e = _edit('library');
    expect(e.isLibrary, isTrue);
    expect(e.starts, [4, 40]);
    // Older events have neither: an attachment edit with no offsets.
    final old = CorrectionEdit.fromJson({
      'chunkId': 'k',
      'documentId': 'd',
      'filename': 'f',
      'modality': 'text',
      'startMs': -1,
      'endMs': -1,
      'before': 'a',
      'after': 'b',
      'occurrences': 1,
    });
    expect(old.isLibrary, isFalse);
    expect(old.starts, isEmpty);
  });

  test('a library edit becomes an override for this chat, and undo deletes it', () async {
    final api = _FakeApi();
    final applied = await applyEdit(api, 'conv-1', _edit('library'));
    expect(applied.isOverride, isTrue);
    expect(applied.overrideId, 'ov-1');
    await undoEdit(api, 'conv-1', applied);
    expect(api.calls, [
      'override conv-1 k1 "top of my lip"→"top of my mind"',
      'delete conv-1 ov-1',
    ]);
  });

  test("an attachment edit changes exactly the matched occurrences, and undo puts them back", () async {
    final api = _FakeApi();
    final applied = await applyEdit(api, 'conv-1', _edit('conversation'));
    expect(applied.isOverride, isFalse);
    expect(applied.starts, [5, 41]);
    await undoEdit(api, 'conv-1', applied);
    expect(api.calls, [
      'replace k1 "top of my lip"→"top of my mind" at [4, 40]',
      'replace k1 "top of my mind"→"top of my lip" at [5, 41]',
    ]);
  });

  test('undo treats "already gone" as done, but not other errors', () async {
    final api = _FakeApi()..failWith = ApiException(409, 'changed');
    final applied = AppliedEdit(kind: 'edit', chunkId: 'k1', documentId: 'd1', before: 'a', after: 'b');
    await undoEdit(api, 'conv-1', applied);
    api.failWith = ApiException(500, 'boom');
    expect(() => undoEdit(api, 'conv-1', applied), throwsA(isA<ApiException>()));
  });

  test('parses the retrieval fields for reranking, keyword matches, overrides and pages', () {
    final r = Retrieval.fromJson({
      'query': 'q',
      'threshold': 0.45,
      'rerankThreshold': 0.2,
      'estimatedPromptTokens': 10,
      'historyTurns': 0,
      'hits': [
        {
          'chunkId': 'k1',
          'documentId': 'd1',
          'filename': 'a.pdf',
          'modality': 'text',
          'content': 'x',
          'startMs': -1,
          'endMs': -1,
          'similarity': 0.3,
          'vectorRank': 2,
          'textRank': 1,
          'rrfScore': 0.03,
          'rerankScore': 0.81,
          'tokenCount': 5,
          'hasFrame': false,
          'page': 3,
          'n': 1,
          'focus': false,
          'keptBy': 'rerank',
          'overridden': true,
          'reason': 'used',
        },
      ],
    });
    expect(r.rerankThreshold, 0.2);
    final h = r.hits.single;
    expect([h.rerankScore, h.keptBy, h.overridden, h.page], [0.81, 'rerank', true, 3]);
  });

  test('parses an applied override and an applied edit from the server', () {
    final a = AppliedCorrection.fromJson({
      'edits': [
        {'kind': 'override', 'chunkId': 'k1', 'documentId': 'd1', 'before': 'a', 'after': 'b', 'starts': [], 'overrideId': 'ov-9'},
        {'kind': 'edit', 'chunkId': 'k2', 'documentId': 'd2', 'before': 'a', 'after': 'b', 'starts': [7]},
      ],
      'note': null,
    });
    expect(a.edits.map((e) => [e.isOverride, e.overrideId, e.starts]).toList(), [
      [true, 'ov-9', <int>[]],
      [false, null, [7]],
    ]);
  });
}
