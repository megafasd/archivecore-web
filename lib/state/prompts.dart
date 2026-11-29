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

/// Filenames this chat has referenced, newest first: files sent with it (ready
/// ones, attached or already sent) and files its answers cited. Starters may
/// name only these; the rest of the archive is never suggested.
List<String> referencedFiles({required List<Document> attached, required List<Message> messages}) {
  final out = <String>[];
  void add(String f) {
    if (!out.contains(f)) out.add(f);
  }

  for (final d in [...attached]..sort((a, b) => b.createdAt.compareTo(a.createdAt))) {
    if (d.status == 'ready') add(d.filename);
  }
  for (final m in messages.reversed) {
    for (final c in m.citations) {
      if (c.cited) add(c.filename);
    }
  }
  return out;
}

/// Starter prompts (no model call). A new chat gets generic ones; files appear
/// only once the chat has referenced them ([referenced], see [referencedFiles]).
/// Never about the archive list itself. Anything in [asked] (this chat's
/// questions so far) is left out, so a chat never offers back what it asked.
List<String> starterPrompts({
  required List<String> referenced,
  required Personality personality,
  List<String> asked = const [],
}) {
  final all = <String>[
    for (final f in referenced.take(2)) 'Summarize $f',
    if (referenced.isEmpty) 'What can you help me with?',
    'What are the key points?',
    personality.starter,
  ];
  final seen = {for (final q in asked) _norm(q)};
  final out = <String>[];
  for (final q in all) {
    if (seen.add(_norm(q))) out.add(q);
  }
  return out;
}
