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
    if (r != null && r.route != 'content') return [_RouteLine(r), const SizedBox(height: 12), ..._noSearch(context, r)];
    return [
      if (r != null) ...[
        _RouteLine(r),
        const SizedBox(height: 12),
        Text('SEARCH QUERY', style: hudLabel(size: 10, color: t.colorScheme.outline)),
        const SizedBox(height: 4),
        SelectableText(r.query, style: t.textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic)),
        const SizedBox(height: 4),
        Text(
          '${r.rerankThreshold != null ? 'Reranked: score threshold ${r.rerankThreshold!.toStringAsFixed(2)}' : 'Similarity threshold ${r.threshold.toStringAsFixed(2)} (or a top full-text match)'}'
          ' · ${r.historyTurns} history turn(s) in prompt',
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

  /// Inventory and general routes: what was used instead of a similarity search.
  List<Widget> _noSearch(BuildContext context, Retrieval r) {
    final scheme = Theme.of(context).colorScheme;
    if (r.route == 'general') {
      return [
        Text(
          'The router judged this message unrelated to the shared material, so nothing was retrieved.',
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
      ];
    }
    return [
      Text(
        'The router judged this a question about what has been shared, so the item list came from a '
        'database lookup instead of a similarity search.',
        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      ),
      const SizedBox(height: 12),
      if (r.items.isEmpty) Text('NO ITEMS SHARED YET', style: hudLabel(size: 10, color: scheme.outline)),
      for (final i in r.items)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Icon(modalityIcon(i.modality), size: 16, color: VisionHud.of(context).accentText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  i.filename,
                  overflow: TextOverflow.ellipsis,
                  style: hudLabel(size: 12, color: scheme.onSurface, spacing: 0),
                ),
              ),
              Text(
                [
                  i.modality.toUpperCase(),
                  if (i.durationMs > 0) formatMs(i.durationMs),
                  if (i.scope == 'conversation') 'THIS CHAT',
                ].join(' · '),
                style: hudLabel(size: 10, color: scheme.outline),
              ),
            ],
          ),
        ),
    ];
  }
}

/// "ROUTE: INVENTORY · STRUCTURED LOOKUP · 3 ITEMS": which retriever answered.
class _RouteLine extends StatelessWidget {
  const _RouteLine(this.r);
  final Retrieval r;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final detail = switch (r.route) {
      'inventory' => 'STRUCTURED LOOKUP · ${r.items.length} ITEM${r.items.length == 1 ? '' : 'S'}',
      'general' => 'NO RETRIEVAL',
      _ => 'HYBRID SEARCH',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: hud.accentText.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(Radii.xs),
        border: Border.all(color: hud.accentText.withValues(alpha: 0.3)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: 'ROUTE: ', style: TextStyle(color: scheme.onSurfaceVariant)),
            TextSpan(
              text: r.route.toUpperCase(),
              style: TextStyle(color: hud.accentText, fontWeight: FontWeight.w700),
            ),
            TextSpan(text: ' · $detail', style: TextStyle(color: scheme.onSurfaceVariant)),
          ],
        ),
        style: hudLabel(size: 11, spacing: 0.8),
      ),
    );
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
      'used' when hit.keptBy == 'keyword' => ('in prompt [${hit.n}] · exact words match', scheme.primary),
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
                  if (hit.page > 0) Text('p. ${hit.page}', style: t.textTheme.labelSmall),
                ]),
                if (hit.vectorRank > 0 || hit.textRank > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'vector #${hit.vectorRank == 0 ? '–' : hit.vectorRank} · '
                    'full-text #${hit.textRank == 0 ? '–' : hit.textRank} · '
                    'RRF ${hit.rrfScore.toStringAsFixed(4)}'
                    '${hit.rerankScore != null ? ' · rerank ${hit.rerankScore!.toStringAsFixed(2)}' : ''}'
                    ' · ~${hit.tokenCount} tokens'
                    '${hit.overridden ? ' · corrected in this chat' : ''}',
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
