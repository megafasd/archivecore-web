import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/models.dart';

void main() {
  test('formatMs formats minutes and hours', () {
    expect(formatMs(0), '0:00');
    expect(formatMs(65000), '1:05');
    expect(formatMs(3726000), '1:02:06');
  });

  test('stripCitations removes [n] markers but keeps links', () {
    expect(stripCitations('a [1] b'), 'a b');
    expect(stripCitations('Paris [1].'), 'Paris.');
    expect(stripCitations('x[2][3]'), 'x');
    expect(stripCitations('see [1](x)'), 'see [1](x)');
    expect(stripCitations('foo [1', streaming: true), 'foo');
    expect(stripCitations('foo [', streaming: true), 'foo');
    expect(stripCitations('foo [', streaming: false), 'foo [');
  });

  test('stripCitations leaves no empty brackets or copied picture labels', () {
    expect(stripCitations('The first image ([1]), with its window, is calm.'), 'The first image, with its window, is calm.');
    expect(stripCitations('Both photos ([2][3]) are warm.'), 'Both photos are warm.');
    expect(stripCitations('Looking at DSCF0973.JPG ([image 1 attached]), the mood is quiet.'), 'Looking at DSCF0973.JPG, the mood is quiet.');
    expect(stripCitations('The photo [Image 2 attached] shows a street.'), 'The photo shows a street.');
    expect(stripCitations('DSCF0973.JPG — picture attached (1) shows a window.'), 'DSCF0973.JPG shows a window.');
    // Ordinary brackets and their contents stay.
    expect(stripCitations('Call print() then (see notes) [1].'), 'Call print() then (see notes).');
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

  test('Message parses the personality that wrote it', () {
    final m = Message.fromJson({'id': 'm5', 'role': 'assistant', 'content': 'a', 'personality': 'edith'});
    expect(m.personality, 'edith');
    expect(m.copyWith(content: 'b').personality, 'edith');
    expect(Message.fromJson({'id': 'm6', 'role': 'user', 'content': 'q'}).personality, isNull);
  });

  test('Message parses createdAt and keeps it through copyWith', () {
    final m = Message.fromJson({
      'id': 'm3',
      'role': 'assistant',
      'content': 'hi',
      'citations': [],
      'createdAt': '2026-11-29T04:43:13.194Z',
    });
    expect(m.createdAt, DateTime.utc(2026, 11, 29, 4, 43, 13, 194).toLocal());
    expect(m.copyWith(content: 'x').createdAt, m.createdAt);
    expect(Message.fromJson({'id': 'm4', 'role': 'user', 'content': 'q'}).createdAt, isNull);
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
