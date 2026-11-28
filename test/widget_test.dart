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
  });
}
