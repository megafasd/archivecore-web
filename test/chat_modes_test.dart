import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rag_chat/api/models.dart';
import 'package:rag_chat/screens/chat_screen.dart';
import 'package:rag_chat/state/chat.dart';
import 'package:rag_chat/state/settings.dart';
import 'package:rag_chat/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// No network: the chat starts empty.
class _FakeChat extends ChatNotifier {
  _FakeChat(super.conversationId);

  @override
  Future<ChatState> build() async => const ChatState();
}

final _answer = Message(
  id: 'a1',
  role: 'assistant',
  content: 'Paris [1].',
  citations: [
    Citation(
      n: 1,
      chunkId: 'c1',
      documentId: 'd1',
      filename: 'q3_kickoff-call.mp4',
      modality: 'video',
      startMs: 5000,
      endMs: 9000,
      similarity: 0.8,
      snippet: 'Paris',
      hasFrame: false,
      cited: true,
    ),
  ],
);

Future<void> _pump(
  WidgetTester tester, {
  required bool developerMode,
  Message? message,
  String personality = 'neutral',
}) async {
  SharedPreferences.setMockInitialValues({'developerMode': developerMode, 'personality': personality});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        chatProvider('conv').overrideWith(() => _FakeChat('conv')),
      ],
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: MessageBubble(conversationId: 'conv', message: message ?? _answer)),
      ),
    ),
  );
  await tester.pump();
}

/// All visible text, including what MarkdownBody renders as rich text.
String _allText(WidgetTester tester) => [
  for (final w in tester.widgetList(
    find.byWidgetPredicate((w) => w is RichText || w is Text || w is SelectableText),
  ))
    switch (w) {
      RichText() => w.text.toPlainText(),
      Text() => w.data ?? w.textSpan?.toPlainText() ?? '',
      SelectableText() => w.data ?? w.textSpan?.toPlainText() ?? '',
      _ => '',
    },
].join('\n');

void main() {
  testWidgets('Normal mode hides markers and shows clean references', (tester) async {
    await _pump(tester, developerMode: false);
    final text = _allText(tester);
    expect(text, contains('Paris.'));
    expect(find.text('References'), findsOneWidget);
    expect(find.text('q3_kickoff-call.mp4'), findsOneWidget);
    expect(text, isNot(contains('[1]')));
    expect(text, isNot(contains('0:05')));
  });

  testWidgets('Developer mode shows markers and numbered source chips', (tester) async {
    await _pump(tester, developerMode: true);
    expect(find.text('[1] q3_kickoff-call.mp4 @ 0:05'), findsOneWidget);
    expect(find.text('References'), findsNothing);
    expect(_allText(tester), contains('[1]'));
  });

  group('a file attached twice (two documents, one name)', () {
    Citation cite(int n, String doc) => Citation(
      n: n,
      chunkId: 'c$n',
      documentId: doc,
      filename: 'touch - alice phoebe lou.mp3',
      modality: 'audio',
      startMs: 21000,
      endMs: 25000,
      similarity: 0.7,
      snippet: 'touch',
      hasFrame: false,
      cited: true,
    );
    final twice = Message(
      id: 'a2',
      role: 'assistant',
      content: 'A love song [1][2].',
      citations: [cite(1, 'doc-a'), cite(2, 'doc-b')],
    );

    testWidgets('Normal mode lists it once, by its real filename', (tester) async {
      await _pump(tester, developerMode: false, message: twice);
      expect(find.text('touch - alice phoebe lou.mp3'), findsOneWidget);
      expect(find.text('Touch alice phoebe lou'), findsNothing);
    });

    testWidgets('Developer mode keeps one chip per cited passage', (tester) async {
      await _pump(tester, developerMode: true, message: twice);
      expect(find.text('[1] touch - alice phoebe lou.mp3 @ 0:21'), findsOneWidget);
      expect(find.text('[2] touch - alice phoebe lou.mp3 @ 0:21'), findsOneWidget);
    });
  });

  group('a correction', () {
    final correction = Correction(
      wrong: 'color',
      right: "don't wanna touch the cover",
      edits: [
        CorrectionEdit(
          chunkId: 'k1',
          documentId: 'd1',
          filename: 'Paper Lantern.mp3',
          modality: 'audio',
          startMs: 57000,
          endMs: 82000,
          before: "don't wanna touch the color",
          after: "don't wanna touch the cover",
          context: '…',
          occurrences: 1,
          confident: true,
        ),
      ],
    );
    final applied = AppliedCorrection(
      edits: [
        AppliedEdit(
          kind: 'edit',
          chunkId: 'k1',
          documentId: 'd1',
          before: "don't wanna touch the color",
          after: "don't wanna touch the cover",
          starts: [12],
        ),
      ],
    );

    testWidgets('Normal mode: applied without asking, no inner workings', (tester) async {
      await _pump(
        tester,
        developerMode: false,
        message: _answer.copyWith(correction: correction, appliedCorrection: applied),
      );
      expect(find.text('REMEMBERED'), findsOneWidget);
      expect(find.text('UNDO'), findsOneWidget);
      expect(find.textContaining('Fix the wording'), findsNothing);
      expect(find.textContaining('0:57'), findsNothing);
    });

    testWidgets('Normal mode: not confident, asks in plain words', (tester) async {
      final unsure = Correction(
        wrong: correction.wrong,
        right: correction.right,
        edits: [
          CorrectionEdit(
            chunkId: 'k1',
            documentId: 'd1',
            filename: 'Paper Lantern.mp3',
            modality: 'audio',
            startMs: 0,
            endMs: 1,
            before: 'x',
            after: 'y',
            context: '',
            occurrences: 1,
          ),
        ],
      );
      await _pump(tester, developerMode: false, message: _answer.copyWith(correction: unsure));
      expect(find.text('Should I remember “don\'t wanna touch the cover” for Paper Lantern.mp3?'), findsOneWidget);
      expect(find.text('YES'), findsOneWidget);
      expect(find.textContaining('Fix the wording'), findsNothing);
    });

    testWidgets('Developer mode: the card, with the applied edit shown as saved', (tester) async {
      await _pump(
        tester,
        developerMode: true,
        message: _answer.copyWith(correction: correction, appliedCorrection: applied),
      );
      expect(find.textContaining('Fix the wording'), findsOneWidget);
      expect(find.text('REMEMBERED'), findsNothing);
    });
  });

  testWidgets('an answer keeps the personality that wrote it after a switch', (tester) async {
    await _pump(
      tester,
      developerMode: false,
      personality: 'vision',
      message: _answer.copyWith(personality: 'ultron'),
    );
    expect(find.text('ULTRON'), findsOneWidget);
    expect(find.text('VISION'), findsNothing);
  });

  testWidgets('an answer without a stored personality follows the current one', (tester) async {
    await _pump(tester, developerMode: false, personality: 'vision');
    expect(find.text('VISION'), findsOneWidget);
  });
}
