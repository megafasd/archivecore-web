import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/corrections.dart';
import '../api/models.dart';
import '../state/documents.dart';
import 'chunk_edit.dart';
import 'common.dart';

enum _Status { pending, saving, saved, dismissed, failed }

/// Shown under an answer when the user's message corrected a transcript or
/// stated a fact about a file. Nothing changes until the user confirms here.
class CorrectionCard extends ConsumerStatefulWidget {
  const CorrectionCard(this.correction, {super.key, this.applied, required this.conversationId});
  final Correction correction;

  /// Where a library edit's override belongs.
  final String conversationId;

  /// Already applied without asking (answer sent in Normal mode): shown as saved.
  final AppliedCorrection? applied;

  @override
  ConsumerState<CorrectionCard> createState() => _CorrectionCardState();
}

class _CorrectionCardState extends ConsumerState<CorrectionCard> with AutomaticKeepAliveClientMixin {
  late final List<_Status> _edits = [
    for (final e in widget.correction.edits)
      (widget.applied?.edits.any((a) => a.chunkId == e.chunkId && a.before == e.before) ?? false)
          ? _Status.saved
          : _Status.pending,
  ];
  final Map<int, String> _errors = {};
  late _Status _note = widget.applied?.note != null ? _Status.saved : _Status.pending;
  String? _noteError;

  // Keeps the choices while the message scrolls out of view.
  @override
  bool get wantKeepAlive => true;

  Correction get c => widget.correction;

  Future<void> _save(int i) async {
    final e = c.edits[i];
    setState(() => _edits[i] = _Status.saving);
    try {
      await applyEdit(ref.read(apiProvider), widget.conversationId, e);
      ref.invalidate(chunksProvider(e.documentId));
      if (mounted) setState(() => _edits[i] = _Status.saved);
    } catch (err) {
      if (!mounted) return;
      setState(() {
        _edits[i] = _Status.failed;
        _errors[i] = err is ApiException && err.status == 409
            ? 'Already changed: this wording is no longer there.'
            : '$err';
      });
    }
  }

  Future<void> _saveAll() async {
    for (var i = 0; i < c.edits.length; i++) {
      if (_edits[i] == _Status.pending) await _save(i);
    }
  }

  Future<void> _saveNote() async {
    final n = c.note!;
    setState(() => _note = _Status.saving);
    try {
      await appendToNote(ref.read(apiProvider), n.documentId, n.text);
      ref.invalidate(documentProvider(n.documentId));
      if (mounted) setState(() => _note = _Status.saved);
    } catch (err) {
      if (mounted) {
        setState(() {
          _note = _Status.failed;
          _noteError = '$err';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final pending = _edits.where((s) => s == _Status.pending).length;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.secondary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (c.edits.isNotEmpty) ...[
            Row(children: [
              Icon(Icons.spellcheck, size: 18, color: scheme.secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  c.edits.length == 1 ? 'Fix the wording?' : 'Fix the wording in ${c.edits.length} places?',
                  style: t.textTheme.titleSmall,
                ),
              ),
              if (pending > 1)
                FilledButton.tonal(onPressed: _saveAll, child: Text('Fix all $pending')),
            ]),
            const SizedBox(height: 4),
            Text(
              'Saving changes the stored text, so new chats use it too. '
              'This answer already uses your correction.',
              style: t.textTheme.bodySmall?.copyWith(color: scheme.outline),
            ),
            for (var i = 0; i < c.edits.length; i++)
              _EditRow(
                edit: c.edits[i],
                status: _edits[i],
                error: _errors[i],
                onSave: () => _save(i),
                onDismiss: () => setState(() => _edits[i] = _Status.dismissed),
              ),
          ],
          if (c.note != null) ...[
            if (c.edits.isNotEmpty) const Divider(height: 20),
            Row(children: [
              Icon(Icons.sticky_note_2_outlined, size: 18, color: scheme.secondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(TextSpan(children: [
                  const TextSpan(text: 'Add to the note of '),
                  TextSpan(text: c.note!.filename, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const TextSpan(text: ': '),
                  TextSpan(text: '"${c.note!.text}"', style: const TextStyle(fontStyle: FontStyle.italic)),
                ])),
              ),
            ]),
            const SizedBox(height: 6),
            _Actions(
              status: _note,
              error: _noteError,
              saveLabel: 'Save as note',
              onSave: _saveNote,
              onDismiss: () => setState(() => _note = _Status.dismissed),
            ),
          ],
        ],
      ),
    );
  }
}

class _EditRow extends StatelessWidget {
  const _EditRow({
    required this.edit,
    required this.status,
    required this.error,
    required this.onSave,
    required this.onDismiss,
  });
  final CorrectionEdit edit;
  final _Status status;
  final String? error;
  final VoidCallback onSave;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final struck = TextStyle(
      decoration: TextDecoration.lineThrough,
      color: scheme.error,
      backgroundColor: scheme.errorContainer.withValues(alpha: 0.4),
    );
    final added = TextStyle(fontWeight: FontWeight.w700, color: scheme.primary);

    // The excerpt with the change marked in place; just "before → after" if
    // the context does not contain it.
    final at = edit.context.indexOf(edit.before);
    final spans = at < 0
        ? [TextSpan(text: edit.before, style: struck), const TextSpan(text: ' → '), TextSpan(text: edit.after, style: added)]
        : [
            TextSpan(text: edit.context.substring(0, at)),
            TextSpan(text: edit.before, style: struck),
            const TextSpan(text: ' '),
            TextSpan(text: edit.after, style: added),
            TextSpan(text: edit.context.substring(at + edit.before.length)),
          ];

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(modalityIcon(edit.modality), size: 14, color: scheme.outline),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                '${edit.filename}${edit.startMs >= 0 ? ' @ ${formatMs(edit.startMs)}–${formatMs(edit.endMs)}' : ''}'
                '${edit.starts.length > 1 ? ' · ${edit.starts.length} places in this section' : ''}'
                // A library item is shared by every chat: the fix stays in this one.
                '${edit.isLibrary ? ' · library: this chat only' : ''}',
                style: t.textTheme.labelMedium?.copyWith(color: scheme.outline),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Opacity(
            opacity: status == _Status.dismissed ? 0.5 : 1,
            child: Text.rich(TextSpan(style: t.textTheme.bodyMedium, children: spans)),
          ),
          const SizedBox(height: 6),
          _Actions(
            status: status,
            error: error,
            saveLabel: edit.isLibrary ? 'Use in this chat' : 'Save correction',
            onSave: onSave,
            onDismiss: onDismiss,
          ),
        ],
      ),
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({
    required this.status,
    required this.error,
    required this.saveLabel,
    required this.onSave,
    required this.onDismiss,
  });
  final _Status status;
  final String? error;
  final String saveLabel;
  final VoidCallback onSave;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      _Status.pending => Wrap(spacing: 8, children: [
          FilledButton.icon(
            icon: const Icon(Icons.check, size: 16),
            label: Text(saveLabel),
            onPressed: onSave,
          ),
          TextButton(onPressed: onDismiss, child: const Text('Not this')),
        ]),
      _Status.saving => const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
      _Status.saved => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.check_circle, size: 16, color: scheme.primary),
          const SizedBox(width: 4),
          Text('Saved', style: TextStyle(color: scheme.primary)),
        ]),
      _Status.dismissed => Text('Skipped', style: TextStyle(color: scheme.outline)),
      _Status.failed => Text(error ?? 'Failed', style: TextStyle(color: scheme.error)),
    };
  }
}
