import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/models.dart';
import '../state/chat.dart';
import '../theme/app_theme.dart';
import '../theme/fonts.dart';
import '../theme/tokens.dart';
import '../widgets/hud/hud.dart';
import '../widgets/common.dart';
import '../widgets/source_viewer.dart';

/// What the retriever found for the selected answer, and what it cost in tokens.
class ContextPanel extends ConsumerWidget {
  const ContextPanel({super.key, required this.conversationId});
  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context);
    final message = ref.watch(chatProvider(conversationId).select((s) => s.value?.selected));

    final hud = VisionHud.of(context);
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.all(Gap.lg),
        children: [
          HudSectionTitle(
            'Retrieved context',
            diamond: hud.dark ? Tw.rose500 : Tw.cyan400,
            trailing: hudTrailing(context, 'Tap an answer'),
          ),
          Text(
            'Click an answer to inspect it. Chunks above the similarity threshold are placed in the prompt.',
            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.outline),
          ),
          const SizedBox(height: 16),
          if (message == null)
            const EmptyState(icon: Icons.manage_search, title: 'No answer selected')
          else ...[
            _Usage(message),
            const SizedBox(height: 16),
            ..._hits(context, message),
          ],
        ],
      ),
    );
  }

  List<Widget> _hits(BuildContext context, Message m) {
    final t = Theme.of(context);
    final r = m.retrieval;
    final hits = r?.hits ?? m.citations.map(RetrievalHit.fromCitation).toList();
    return [
      if (r != null) ...[
        Text('SEARCH QUERY', style: hudLabel(size: 10, color: t.colorScheme.outline)),
        const SizedBox(height: 4),
        SelectableText(r.query, style: t.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
        const SizedBox(height: 4),
        Text(
          'Similarity threshold ${r.threshold.toStringAsFixed(2)} · ${r.historyTurns} history turn(s) in prompt',
          style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.outline),
        ),
        const SizedBox(height: 12),
      ] else
        Text(
          'Saved answer: only the chunks that were used are kept.',
          style: t.textTheme.labelSmall?.copyWith(color: t.colorScheme.outline),
        ),
      if (hits.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Text('No chunks retrieved: the answer used no uploaded files.'),
        ),
      for (final h in hits) _HitCard(hit: h, threshold: r?.threshold),
    ];
  }
}

class _Usage extends StatelessWidget {
  const _Usage(this.m);
  final Message m;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget stat(String label, String value, {String? hint}) => Expanded(
      child: Tooltip(
        message: hint ?? '',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: hudLabel(size: 18, weight: FontWeight.w600, color: VisionHud.of(context).accentStrong, spacing: 0)),
            Text(label.toUpperCase(), style: hudLabel(size: 10, color: t.colorScheme.outline)),
          ],
        ),
      ),
    );
    if (m.streaming) return const LinearProgressIndicator();
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            stat('prompt tokens', '${m.promptTokens}', hint: 'Counted by Ollama (prompt_eval_count)'),
            stat('completion tokens', '${m.completionTokens}', hint: 'Counted by Ollama (eval_count)'),
            if (m.estimatedPromptTokens != null)
              stat('our estimate', '~${m.estimatedPromptTokens}',
                  hint: 'Approximate count used to fit the prompt into the context window'),
          ],
        ),
      ),
    );
  }
}

class _HitCard extends StatelessWidget {
  const _HitCard({required this.hit, this.threshold});
  final RetrievalHit hit;
  final double? threshold;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final (label, color) = switch (hit.reason) {
      'used' when hit.focus => ('in prompt [${hit.n}] · from the file you sent', scheme.primary),
      'used' => ('in prompt [${hit.n}]', scheme.primary),
      'over-budget' => ('over token budget', scheme.tertiary),
      _ => ('below threshold', scheme.outline),
    };
    return Opacity(
      opacity: hit.used ? 1 : 0.6,
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => showSource(context, hit),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(modalityIcon(hit.modality), size: 16),
                  const SizedBox(width: 6),
                  Expanded(child: Text(hit.filename, overflow: TextOverflow.ellipsis, style: hudLabel(size: 12, weight: FontWeight.w600, color: scheme.onSurface, spacing: 0))),
                  const SizedBox(width: Gap.sm),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                Row(children: [
                  SimilarityBar(hit.similarity, threshold: threshold),
                  const Spacer(),
                  if (hit.startMs >= 0)
                    Text('${formatMs(hit.startMs)}–${formatMs(hit.endMs)}', style: t.textTheme.labelSmall),
                ]),
                if (hit.vectorRank > 0 || hit.textRank > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'vector #${hit.vectorRank == 0 ? '–' : hit.vectorRank} · '
                    'full-text #${hit.textRank == 0 ? '–' : hit.textRank} · '
                    'RRF ${hit.rrfScore.toStringAsFixed(4)} · ~${hit.tokenCount} tokens',
                    style: t.textTheme.labelSmall?.copyWith(color: scheme.outline),
                  ),
                ],
                const SizedBox(height: 6),
                Text(hit.content, maxLines: 4, overflow: TextOverflow.ellipsis, style: t.textTheme.bodySmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
