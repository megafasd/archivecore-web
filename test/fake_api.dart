import 'package:rag_chat/api/api_client.dart';
import 'package:rag_chat/api/models.dart';

const fakeChatTitle = 'Who speaks in the Pelican standup recording and when is the launch?';

/// Answers the chat calls without a network: one known chat ('c1'), and
/// whatever [messagesError] says for loading a chat's messages. It implements
/// rather than extends ApiClient, whose fetch client exists only in a browser;
/// any other call fails the test.
class FakeApi implements ApiClient {
  FakeApi({this.messagesError, this.history = const []});
  Object? messagesError;

  /// The messages chat c1 loads with.
  List<Message> history;
  int messageLoads = 0;

  @override
  Future<List<Conversation>> conversations() async => [
    Conversation.fromJson({'id': 'c1', 'title': fakeChatTitle, 'createdAt': '2026-11-29T00:00:00Z'}),
  ];

  @override
  Future<List<Message>> messages(String conversationId) async {
    messageLoads++;
    if (messagesError != null) throw messagesError!;
    return history;
  }

  @override
  Future<List<Document>> attachments(String conversationId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('unexpected API call: ${invocation.memberName}');
}
