import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/models.dart';
import '../state/documents.dart';
import '../theme/app_theme.dart';
import '../theme/fonts.dart';
import '../theme/tokens.dart';
import 'chunk_edit.dart';

/// Normal mode's answer to a correction or a stated fact, with no inner
/// workings: no transcripts, chunks, places or timestamps.
/// - Applied by the server (confident): "✓ Remembered · Undo".
/// - Not confident: one plain question, "Should I remember …?" Yes / No.
/// - [pending]: the server may still apply it (the answer just finished), so
///   nothing is shown yet.
class NormalCorrection extends ConsumerStatefulWidget {
  const NormalCorrection({super.key, required this.message, this.pending = false});
  final Message message;
  final bool pending;

  @override
  ConsumerState<NormalCorrection> createState() => _NormalCorrectionState();
}

enum _Step { ask, applying, remembered, undoing, undone, dismissed, failed }

class _NormalCorrectionState extends ConsumerState<NormalCorrection> with AutomaticKeepAliveClientMixin {
  /// Applied here after "Yes" (the server's record is on the message instead).
  AppliedCorrection? _appliedHere;
  _Step? _step;
  String? _error;

  // Keeps the state while the message scrolls out of view.
  @override
  bool get wantKeepAlive => true;

  AppliedCorrection? get _applied => _appliedHere ?? widget.message.appliedCorrection;

  _Step get _current {
    if (_step != null) return _step!;
    return _applied != null ? _Step.remembered : _Step.ask;
  }

  void _refresh(Iterable<String> documentIds) {
    for (final id in documentIds.toSet()) {
      ref.invalidate(chunksProvider(id));
      ref.invalidate(documentProvider(id));
    }
  }

  /// "Yes": apply every edit and the note, as Developer mode's "Fix all" does.
  Future<void> _apply() async {
    final c = widget.message.correction!;
    final api = ref.read(apiProvider);
    setState(() => _step = _Step.applying);
    final edits = <({String chunkId, String documentId, String before, String after})>[];
    ({String documentId, String previous, String text})? note;
    try {
      for (final e in c.edits) {
        try {
          await api.replaceInChunk(e.chunkId, e.before, e.after);
          edits.add((chunkId: e.chunkId, documentId: e.documentId, before: e.before, after: e.after));
        } on ApiException catch (err) {
          if (err.status != 409) rethrow; // 409: that wording is already gone
        }
      }
      if (c.note != null) {
        final previous = (await api.document(c.note!.documentId)).note;
        final doc = await appendToNote(api, c.note!.documentId, c.note!.text);
        note = (documentId: c.note!.documentId, previous: previous, text: doc.note);
      }
      _refresh([...edits.map((e) => e.documentId), ?note?.documentId]);
      if (mounted) {
        setState(() {
          _appliedHere = AppliedCorrection(edits: edits, note: note);
          _step = _Step.remembered;
        });
      }
    } catch (err) {
      if (mounted) {
        setState(() {
          _step = _Step.failed;
          _error = '$err';
        });
      }
    }
  }

  /// Puts the old wording and note back. If the corrected wording already
  /// appeared elsewhere in a chunk before the change, that occurrence changes
  /// back too (the database keeps no copy of the original text); the chunk
  /// inspector in Developer mode can fix such a case by hand.
  Future<void> _undo() async {
    final a = _applied;
    if (a == null) return;
    final api = ref.read(apiProvider);
    setState(() => _step = _Step.undoing);
    try {
      for (final e in a.edits) {
        try {
          await api.replaceInChunk(e.chunkId, e.after, e.before);
        } on ApiException catch (err) {
          if (err.status != 409) rethrow; // already changed back or edited since
        }
      }
      if (a.note != null) await api.updateNote(a.note!.documentId, a.note!.previous);
      _refresh([...a.edits.map((e) => e.documentId), ?a.note?.documentId]);
      if (mounted) setState(() => _step = _Step.undone);
    } catch (err) {
      if (mounted) {
        setState(() {
          _step = _Step.failed;
          _error = '$err';
        });
      }
    }
  }

  /// The question, in plain words.
  String _question(Correction c) {
    final files = c.edits.map((e) => e.filename).toSet();
    final what = c.edits.isNotEmpty ? '“${c.right}”' : c.note!.text;
    final where = files.length == 1 ? ' for ${files.first}' : (c.note != null && c.edits.isEmpty ? ' for ${c.note!.filename}' : '');
    return 'Should I remember $what$where?';
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final c = widget.message.correction;
    final step = _current;
    // Nothing to say, or the server is about to apply a confident one.
    if (step == _Step.ask && (c == null || c.isEmpty || (widget.pending && c.isConfident))) {
      return const SizedBox.shrink();
    }
    if (step == _Step.dismissed) return const SizedBox.shrink();

    final label = hudLabel(size: 11, color: scheme.onSurfaceVariant, spacing: 0.4);
    final Widget row = switch (step) {
      _Step.ask => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Gap.sm,
        runSpacing: Gap.xs,
        children: [
          Text(_question(c!), style: TextStyle(fontSize: 13, color: scheme.onSurface)),
          TextButton(onPressed: _apply, child: const Text('YES')),
          TextButton(onPressed: () => setState(() => _step = _Step.dismissed), child: const Text('NO')),
        ],
      ),
      _Step.applying || _Step.undoing => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 12, height: 12, child: CircularProgressIndicator(strokeWidth: 1.5)),
          const SizedBox(width: Gap.sm),
          Text(step == _Step.applying ? 'REMEMBERING…' : 'UNDOING…', style: label),
        ],
      ),
      _Step.remembered => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check, size: 14, color: hud.okText),
          const SizedBox(width: 6),
          Text('REMEMBERED', style: label.copyWith(color: hud.okText)),
          const SizedBox(width: Gap.sm),
          TextButton(
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
              minimumSize: const Size(0, 28),
            ),
            onPressed: _undo,
            child: const Text('UNDO'),
          ),
        ],
      ),
      _Step.undone => Text('UNDONE', style: label),
      _Step.failed => Text(
        'Could not do that: $_error',
        style: TextStyle(fontSize: 12, color: scheme.error),
      ),
      _Step.dismissed => const SizedBox.shrink(),
    };
    return Padding(padding: const EdgeInsets.only(top: Gap.md), child: row);
  }
}
