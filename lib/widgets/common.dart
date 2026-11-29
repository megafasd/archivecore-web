import 'package:flutter/material.dart';

import '../api/models.dart';
import '../theme/tokens.dart';

IconData modalityIcon(String modality) => switch (modality) {
  'audio' => Icons.graphic_eq,
  'video' => Icons.movie_outlined,
  'image' => Icons.image_outlined,
  _ => Icons.description_outlined,
};

const pipelineLabels = {
  'queued': 'Queued',
  'extracting': 'Extracting',
  'transcribing': 'Transcribing',
  // Video keyframes, image items, and scanned PDF pages (OCR).
  'captioning': 'Reading pictures',
  'analyzing': 'Analyzing tone',
  'embedding': 'Embedding',
  'ready': 'Ready',
  'failed': 'Failed',
};

/// Pipeline stage with a progress bar while the document is being processed.
class StatusChip extends StatelessWidget {
  const StatusChip(this.doc, {super.key});
  final Document doc;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = switch (doc.status) {
      'ready' => (scheme.secondaryContainer, scheme.onSecondaryContainer),
      'failed' => (scheme.errorContainer, scheme.onErrorContainer),
      _ => (scheme.tertiaryContainer, scheme.onTertiaryContainer),
    };
    final label = pipelineLabels[doc.status] ?? doc.status;
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(Radii.sm)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!doc.isDone) ...[
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: fg),
            ),
            const SizedBox(width: 6),
          ],
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: fg, fontWeight: FontWeight.w600)),
        ],
      ),
    );
    if (doc.status == 'failed' && doc.error.isNotEmpty) {
      return Tooltip(message: doc.error, child: chip);
    }
    if (doc.isDone || doc.progress == null) return chip;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        chip,
        const SizedBox(height: 4),
        SizedBox(width: 120, child: LinearProgressIndicator(value: doc.progress)),
        if (doc.progressMessage != null)
          Text(doc.progressMessage!, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

/// A cosine similarity as a small bar plus its value.
class SimilarityBar extends StatelessWidget {
  const SimilarityBar(this.value, {super.key, this.threshold});
  final double value;
  final double? threshold;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final passes = threshold == null || value >= threshold!;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 72,
          height: 6,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: value.clamp(0, 1),
              backgroundColor: scheme.surfaceContainerHighest,
              color: passes ? scheme.primary : scheme.outline,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value.toStringAsFixed(3),
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
            color: passes ? null : scheme.outline,
          ),
        ),
      ],
    );
  }
}

/// The first few embedding dimensions, drawn as bars around zero.
class EmbeddingBars extends StatelessWidget {
  const EmbeddingBars(this.values, {super.key, required this.dim});
  final List<double> values;
  final int dim;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxAbs = values.fold<double>(0.0001, (m, v) => v.abs() > m ? v.abs() : m);
    return Tooltip(
      message: 'First ${values.length} of $dim dimensions\n${values.map((v) => v.toStringAsFixed(4)).join(', ')}',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final v in values)
            Container(
              width: 6,
              height: 28,
              margin: const EdgeInsets.only(right: 2),
              decoration: BoxDecoration(color: scheme.surfaceContainerHighest),
              // Positive values grow up from the midline, negative values down.
              child: Column(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: v > 0 ? v / maxAbs : 0,
                        child: Container(color: scheme.primary),
                      ),
                    ),
                  ),
                  Container(height: 1, color: scheme.outline),
                  Expanded(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: FractionallySizedBox(
                        heightFactor: v < 0 ? -v / maxAbs : 0,
                        child: Container(color: scheme.tertiary),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(width: 6),
          Text('$dim-d', style: Theme.of(context).textTheme.labelSmall),
        ],
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.body, this.action});
  final IconData icon;
  final String title;
  final String? body;

  /// A way out, shown under the text (e.g. "New session" on a missing chat).
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: t.colorScheme.outline),
            const SizedBox(height: 12),
            Text(title, style: t.textTheme.titleMedium, textAlign: TextAlign.center),
            if (body != null) ...[
              const SizedBox(height: 6),
              Text(body!, style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.outline), textAlign: TextAlign.center),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text('$error'), backgroundColor: Theme.of(context).colorScheme.error),
  );
}
