import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/models.dart';

void main() {
  test('formatMs formats minutes and hours', () {
    expect(formatMs(0), '0:00');
    expect(formatMs(65000), '1:05');
    expect(formatMs(3726000), '1:02:06');
  });

  test('Message parses citations and token usage', () {
    final m = Message.fromJson({
      'id': 'm1',
      'role': 'assistant',
      'content': 'Answer [1]',
      'citations': [
        {
          'n': 1,
          'chunkId': 'c1',
          'documentId': 'd1',
          'filename': 'talk.mp4',
          'modality': 'video',
          'startMs': 90000,
          'endMs': 130000,
          'similarity': 0.71,
          'snippet': 'hello',
          'hasFrame': true,
          'cited': true,
        },
      ],
      'promptTokens': 550,
      'completionTokens': 82,
    });
    expect(m.citations.single.startMs, 90000);
    expect(m.citations.single.cited, isTrue);
    expect(m.promptTokens, 550);
    expect(RetrievalHit.fromCitation(m.citations.single).used, isTrue);
    expect(m.attachments, isEmpty);
  });

  test('Message parses the files sent with it', () {
    final m = Message.fromJson({
      'id': 'm2',
      'role': 'user',
      'content': 'what is this song about?',
      'citations': [],
      'attachments': [
        {'documentId': 'd1', 'filename': 'band.mp3', 'modality': 'audio'},
      ],
    });
    expect(m.attachments.single.filename, 'band.mp3');
    expect(m.copyWith(content: 'x').attachments.single.documentId, 'd1');
  });

  test('Document note and Chunk edited default sensibly', () {
    final base = {
      'id': 'd1',
      'filename': 'band.mp3',
      'modality': 'audio',
      'scope': 'library',
      'status': 'ready',
      'createdAt': '2026-11-28T00:00:00Z',
    };
    expect(Document.fromJson(base).note, '');
    expect(Document.fromJson({...base, 'note': 'Artist: Ivo Brandt'}).note, 'Artist: Ivo Brandt');
    final chunk = {'id': 'c1', 'documentId': 'd1', 'content': 'top of my lip'};
    expect(Chunk.fromJson(chunk).edited, isFalse);
    expect(Chunk.fromJson({...chunk, 'edited': true}).edited, isTrue);
  });

  test('Correction parses edits and note, and survives copyWith', () {
    final c = Correction.fromJson({
      'wrong': 'top of my mind',
      'right': 'top of my lip',
      'edits': [
        {
          'chunkId': 'c1',
          'documentId': 'd1',
          'filename': 'band.mp3',
          'modality': 'audio',
          'startMs': 29000,
          'endMs': 59000,
          'before': 'top of my mind',
          'after': 'top of my lip',
          'context': '…on the top of my mind…',
          'occurrences': 1,
        },
      ],
      'note': null,
    });
    expect(c.isEmpty, isFalse);
    expect(c.edits.single.startMs, 29000);
    expect(c.note, isNull);
    final m = Message(id: 'a', role: 'assistant', content: '', correction: c);
    expect(m.copyWith(content: 'x').correction, same(c));

    final noteOnly = Correction.fromJson({
      'wrong': '',
      'right': '',
      'edits': [],
      'note': {'documentId': 'd1', 'filename': 'band.mp3', 'text': 'Artist: Ivo Brandt'},
    });
    expect(noteOnly.note?.text, 'Artist: Ivo Brandt');
    expect(Correction.fromJson({'edits': [], 'note': null}).isEmpty, isTrue);
  });
}
