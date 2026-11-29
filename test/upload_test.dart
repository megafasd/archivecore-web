import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/app.dart';
import 'package:rag_chat/state/documents.dart';

/// The server side of attachments, without HTTP. (Implements rather than extends:
/// ApiClient's constructor creates a browser-only HTTP client.)
class _FakeApi implements ApiClient {
  final uploaded = <Document>[];

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');

  @override
  Future<List<Document>> attachments(String conversationId) async => const [];

  /// Processing is already done: the event stream ends at once.
  @override
  Stream<SseEvent> documentEvents(String id) => const Stream.empty();

  @override
  Future<Document> document(String id) async => uploaded.firstWhere((d) => d.id == id);

  @override
  Future<Document> attach(String conversationId, UploadSource file) async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final doc = Document.fromJson({
      'id': 'd${uploaded.length + 1}',
      'filename': file.name,
      'modality': 'audio',
      'scope': 'conversation',
      'status': 'ready',
      'createdAt': '2026-11-29T00:00:00Z',
    });
    uploaded.add(doc);
    return doc;
  }
}

UploadSource _file(String name) => UploadSource(name: name, size: 3, open: () => Stream.value([1, 2, 3]));

void main() {
  test('an upload started with no listener still lands in the list', () async {
    final api = _FakeApi();
    final c = ProviderContainer(overrides: [apiProvider.overrideWithValue(api)]);
    addTearDown(c.dispose);

    // As in a new chat: the notifier is only read, never watched, when the upload starts.
    final upload = c.read(attachmentsProvider('c1').notifier).upload([_file('touch - alice phoebe lou.mp3')]);
    // Let Riverpod run its dispose check for the unwatched provider.
    await Future<void>.delayed(const Duration(milliseconds: 10));

    // The chat's page starts watching mid-upload; it must get the same instance.
    final sub = c.listen(attachmentsProvider('c1'), (_, _) {});
    addTearDown(sub.close);
    await upload; // must not throw

    expect(api.uploaded, hasLength(1));
    expect(sub.read().value?.map((d) => d.filename), ['touch - alice phoebe lou.mp3']);
  });

  test('both chat routes are one page with no transition', () {
    final a = chatPage(null);
    final b = chatPage('x');
    expect(a, isA<NoTransitionPage<void>>());
    expect(a.key, b.key);
  });
}
