import '../api/models.dart';
import '../models/personality.dart';

/// The most recent ready items: this chat's attachments first, then the library,
/// newest first. Feeds the memory fragments and the starter prompts.
List<Document> recentFragments({required List<Document> attached, required List<Document> library, int max = 4}) {
  List<Document> ready(List<Document> l) =>
      [for (final d in l) if (d.status == 'ready') d]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final seen = <String>{};
  return [
    for (final d in [...ready(attached), ...ready(library)])
      if (seen.add(d.id)) d,
  ].take(max).toList();
}

/// Lowercase words only, so "Summarize band.mp3" matches "summarize band mp3".
String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ').trim();

/// Starter prompts built from what has been shared (no model call), about the
/// items' content, never about the archive list itself. Anything in [asked] (this
/// chat's questions so far) is left out, so a chat never offers back what it
/// already asked.
List<String> starterPrompts({
  required List<Document> attached,
  required List<Document> library,
  required Personality personality,
  List<String> asked = const [],
}) {
  final items = recentFragments(attached: attached, library: library, max: 2);
  final all = items.isEmpty
      ? ['What can you help me with?', personality.starter]
      : [
          'Summarize ${items[0].filename}',
          if (items.length > 1) 'What are the key points of ${items[1].filename}?',
          personality.starter,
        ];
  final seen = {for (final q in asked) _norm(q)};
  return [for (final q in all) if (!seen.contains(_norm(q))) q];
}
