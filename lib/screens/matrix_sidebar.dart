import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../api/models.dart';
import '../models/personality.dart';
import '../state/chat.dart';
import '../state/documents.dart';
import '../state/settings.dart';
import '../theme/app_theme.dart';
import '../theme/fonts.dart';
import '../theme/tokens.dart';
import '../widgets/hud/hud.dart';
import '../widgets/hud/waveform.dart';
import 'context_panel.dart';

/// The right-hand column: construct matrix, neural pulse, context budget and
/// memory fragments; in Developer mode also the retrieved-context tab.
class MatrixSidebar extends ConsumerStatefulWidget {
  const MatrixSidebar({super.key, this.conversationId});
  final String? conversationId;

  @override
  ConsumerState<MatrixSidebar> createState() => _MatrixSidebarState();
}

class _MatrixSidebarState extends ConsumerState<MatrixSidebar> {
  bool _context = false;

  @override
  Widget build(BuildContext context) {
    final dev = ref.watch(settingsProvider.select((s) => s.developerMode));
    final id = widget.conversationId;
    final showContext = dev && _context && id != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (dev) ...[
          Row(
            children: [
              Expanded(
                child: HudPill(icon: Icons.memory, label: 'Matrix', active: !_context, onPressed: () => setState(() => _context = false)),
              ),
              const SizedBox(width: Gap.sm),
              Expanded(
                child: HudPill(
                  icon: Icons.manage_search,
                  label: 'Context',
                  active: _context,
                  onPressed: () => setState(() => _context = true),
                ),
              ),
            ],
          ),
          const SizedBox(height: Gap.xl),
        ],
        Expanded(
          child: showContext
              ? HudFrame(clip: true, child: ContextPanel(conversationId: id))
              : dev && _context
              ? HudFrame(
                  padding: const EdgeInsets.all(Gap.lg),
                  child: Center(
                    child: Text(
                      'OPEN A SESSION TO INSPECT ITS CONTEXT',
                      textAlign: TextAlign.center,
                      style: hudLabel(size: 10, color: Theme.of(context).colorScheme.outline),
                    ),
                  ),
                )
              : ScrollConfiguration(
                  behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                  child: ListView(
                    children: [
                      const _ConstructMatrix(),
                      const SizedBox(height: Gap.xl),
                      const _NeuralPulse(),
                      const SizedBox(height: Gap.xl),
                      _ContextBudget(conversationId: id),
                      const SizedBox(height: Gap.xl),
                      _MemoryFragments(conversationId: id),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

void _closeEndDrawer(BuildContext context) {
  final s = Scaffold.maybeOf(context);
  if (s?.isEndDrawerOpen ?? false) s!.closeEndDrawer();
}

// ---------------------------------------------------------------------------
// Module 0: construct (personality) matrix

class _ConstructMatrix extends ConsumerWidget {
  const _ConstructMatrix();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final current = ref.watch(settingsProvider.select((s) => s.personality));
    void pick(Personality p) {
      if (p == current) return;
      ref.read(settingsProvider.notifier).setPersonality(p);
      showHudToast(context, 'Neural link switched: ${p.displayName}');
      _closeEndDrawer(context);
    }

    final others = Personality.values.where((p) => p != Personality.neutral).toList();
    return HudFrame(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HudSectionTitle(
            'Construct matrix',
            diamond: hud.dark ? Tw.amber400 : Tw.cyan400,
            trailing: hudTrailing(context, 'Select AI'),
          ),
          _ConstructTile(Personality.neutral, active: current == Personality.neutral, onTap: () => pick(Personality.neutral)),
          for (var i = 0; i < others.length; i += 2) ...[
            const SizedBox(height: Gap.sm),
            Row(
              children: [
                Expanded(child: _ConstructTile(others[i], active: current == others[i], onTap: () => pick(others[i]))),
                const SizedBox(width: Gap.sm),
                Expanded(
                  child: i + 1 < others.length
                      ? _ConstructTile(others[i + 1], active: current == others[i + 1], onTap: () => pick(others[i + 1]))
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ConstructTile extends StatefulWidget {
  const _ConstructTile(this.p, {required this.active, required this.onTap});
  final Personality p;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_ConstructTile> createState() => _ConstructTileState();
}

class _ConstructTileState extends State<_ConstructTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final p = widget.p;
    final active = widget.active;
    final activeBorder = hud.dark ? Tw.amber400 : Tw.cyan500;
    final activeFill = hud.dark ? Tw.amber500.withValues(alpha: 0.15) : Tw.cyan500.withValues(alpha: 0.10);
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: active ? activeFill : scheme.surface,
            borderRadius: BorderRadius.circular(Radii.xs),
            border: Border.all(
              color: active
                  ? activeBorder
                  : _hover
                  ? p.dotColor(context).withValues(alpha: 0.8)
                  : scheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      p.displayName.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: hudTitle(
                        size: 12,
                        weight: FontWeight.w700,
                        spacing: 0.6,
                        color: active ? p.nameColor(context) : scheme.onSurface,
                      ),
                    ),
                  ),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.dotColor(context).withValues(alpha: active ? 1 : 0.6),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                p == Personality.neutral ? 'Neutral assistant // general purpose' : p.tagline,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hudLabel(size: 10, color: scheme.onSurfaceVariant, spacing: 0),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Module 1: neural pulse (decorative)

class _NeuralPulse extends ConsumerWidget {
  const _NeuralPulse();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final streaming = ref.watch(streamingProvider);
    return HudFrame(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HudSectionTitle(
            'Neural pulse',
            diamond: hud.dark ? Tw.emerald400 : Tw.cyan400,
            trailing: Text(
              streaming ? 'SYNTHESIZING' : 'IDLE',
              style: hudLabel(size: 11, color: hud.dark ? Tw.emerald400 : Tw.cyan600),
            ),
          ),
          Container(
            height: 96,
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(Radii.xs),
              border: Border.all(color: scheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Waveform(active: streaming),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Module 2: context budget (the mock's two-tone balance bar, with real data)

class _ContextBudget extends ConsumerWidget {
  const _ContextBudget({required this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final dev = ref.watch(settingsProvider.select((s) => s.developerMode));
    final numCtx = (ref.watch(healthProvider).value?.models['numCtx'] as num?)?.toInt();
    final m = conversationId == null
        ? null
        : ref.watch(chatProvider(conversationId!).select((s) => s.value?.selected));
    final used = m == null || m.streaming ? null : m.promptTokens + m.completionTokens;
    final has = used != null && used > 0 && numCtx != null && numCtx > 0;
    final share = has ? (used / numCtx).clamp(0.0, 1.0) : 0.0;
    final free = has ? (numCtx - used).clamp(0, numCtx) : null;

    Widget tile(String label, String value, String note, Color color, Color border) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(Radii.xs),
          border: Border.all(color: border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: hudLabel(size: 10, color: scheme.outline)),
            const SizedBox(height: 2),
            Text(value, style: hudLabel(size: 12, weight: FontWeight.w600, color: color, spacing: 0)),
            const SizedBox(height: 2),
            Text(note, maxLines: 1, overflow: TextOverflow.ellipsis, style: hudLabel(size: 10, color: scheme.onSurfaceVariant, spacing: 0)),
          ],
        ),
      ),
    );

    return HudFrame(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HudSectionTitle(
            'Context budget',
            diamond: hud.dark ? Tw.amber400 : Tw.cyan400,
            trailing: Text(
              has ? '${(share * 100).round()} / ${100 - (share * 100).round()}' : '— / —',
              style: hudLabel(size: 11, weight: FontWeight.w600, color: hud.dark ? Tw.amber400 : Tw.cyan600),
            ),
          ),
          Container(
            height: 12,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: hud.barTrack,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: scheme.outlineVariant),
            ),
            child: LayoutBuilder(
              builder: (_, box) {
                final a = box.maxWidth * share;
                return Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 700),
                      curve: Curves.easeInOut,
                      width: a,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: hud.barA),
                        borderRadius: const BorderRadius.horizontal(left: Radius.circular(999)),
                      ),
                    ),
                    if (has)
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: hud.barB),
                            borderRadius: const BorderRadius.horizontal(right: Radius.circular(999)),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: Gap.md),
          Row(
            children: [
              tile(
                dev ? 'PROMPT + REPLY' : 'CONTEXT USED',
                has ? '$used TOKENS' : '—',
                'Selected answer',
                hud.valueA,
                hud.dark ? Mock.crimson.withValues(alpha: 0.4) : scheme.outlineVariant,
              ),
              const SizedBox(width: Gap.sm),
              tile(
                dev ? 'HEADROOM' : 'FREE',
                has ? '$free TOKENS' : '—',
                numCtx == null ? 'Window unknown' : 'Window $numCtx',
                hud.valueB,
                hud.dark ? Tw.emerald900.withValues(alpha: 0.5) : scheme.outlineVariant,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Module 3: memory fragments (recent items from the archive; tap to query)

class _MemoryFragments extends ConsumerWidget {
  const _MemoryFragments({required this.conversationId});
  final String? conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final library = ref.watch(libraryProvider).value ?? const <Document>[];
    final attached = conversationId == null
        ? const <Document>[]
        : ref.watch(attachmentsProvider(conversationId!)).value ?? const <Document>[];
    final fragments = recentFragments(attached: attached, library: library);
    final ingesting = [...library, ...attached].where((d) => !d.isDone).length;
    final sending = conversationId != null && (ref.watch(chatProvider(conversationId!)).value?.sending ?? false);

    return HudFrame(
      padding: const EdgeInsets.all(Gap.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HudSectionTitle(
            'Memory fragments',
            diamond: hud.dark ? Tw.rose500 : Tw.cyan400,
            trailing: hudTrailing(context, 'Click to query'),
          ),
          if (fragments.isEmpty)
            InkWell(
              borderRadius: BorderRadius.circular(Radii.xs),
              onTap: () => context.go('/library'),
              child: _DashedBox(
                child: Text(
                  'NO FRAGMENTS — ADD MATERIAL IN ARCHIVE',
                  textAlign: TextAlign.center,
                  style: hudLabel(size: 11, color: scheme.onSurfaceVariant),
                ),
              ),
            )
          else
            for (var i = 0; i < fragments.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _FragmentNode(
                index: i + 1,
                doc: fragments[i],
                onTap: sending
                    ? null
                    : () {
                        ref.read(promptOutboxProvider.notifier).send('Summarize ${cleanTitle(fragments[i].filename)}.');
                        _closeEndDrawer(context);
                      },
              ),
            ],
          const SizedBox(height: Gap.md),
          _DashedBox(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    'ARCHIVE STATUS:',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: hudLabel(size: 11, color: scheme.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: Gap.sm),
                const Spacer(),
                Flexible(
                  flex: 2,
                  child: Text(
                    ingesting > 0 ? 'INGESTING $ingesting' : 'READY FOR SYNTHESIS',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: hudLabel(size: 11, color: ingesting > 0 ? scheme.tertiary : (hud.dark ? Tw.emerald400 : Tw.cyan600)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The 4 most recent ready items: this chat's attachments first, then the library.
List<Document> recentFragments({required List<Document> attached, required List<Document> library, int max = 4}) {
  List<Document> ready(List<Document> l) =>
      [for (final d in l) if (d.status == 'ready') d]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  final seen = <String>{};
  return [
    for (final d in [...ready(attached), ...ready(library)])
      if (seen.add(d.id)) d,
  ].take(max).toList();
}

class _FragmentNode extends StatefulWidget {
  const _FragmentNode({required this.index, required this.doc, required this.onTap});
  final int index;
  final Document doc;
  final VoidCallback? onTap;

  @override
  State<_FragmentNode> createState() => _FragmentNodeState();
}

class _FragmentNodeState extends State<_FragmentNode> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final d = widget.doc;
    final (tag, tagColor) = switch (d.modality) {
      'audio' => ('AUDIO', hud.dark ? Tw.emerald400 : Tw.cyan600),
      'video' => ('VIDEO', hud.dark ? Tw.rose300 : Tw.amber600),
      _ => ('TEXT', hud.dark ? Tw.teal300 : scheme.onSurfaceVariant),
    };
    final details = [
      if (d.durationMs > 0) formatMs(d.durationMs) else formatBytes(d.sizeBytes),
      '${d.chunkCount} chunk${d.chunkCount == 1 ? '' : 's'}',
      if (d.scope != 'library') 'this chat only',
    ].join(' · ');
    final hot = _hover && widget.onTap != null;

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(Gap.md),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(Radii.xs),
            border: Border.all(color: hot ? hud.accentHover : scheme.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${widget.index.toString().padLeft(2, '0')} // ${cleanTitle(d.filename).toUpperCase()}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: hudLabel(
                        size: 12,
                        weight: FontWeight.w600,
                        spacing: 0.2,
                        color: hot ? (hud.dark ? Tw.amber200 : Tw.cyan500) : (hud.dark ? Tw.amber300 : Tw.cyan700),
                      ),
                    ),
                  ),
                  const SizedBox(width: Gap.sm),
                  HudTag(tag, color: tagColor, fill: tagColor.withValues(alpha: 0.12)),
                ],
              ),
              const SizedBox(height: Gap.xs),
              Text(details, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashedBox extends StatelessWidget {
  const _DashedBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final color = hud.dark ? Tw.emerald800.withValues(alpha: 0.6) : Theme.of(context).colorScheme.outlineVariant;
    return CustomPaint(
      painter: _DashedBorderPainter(color),
      child: Padding(padding: const EdgeInsets.all(10), child: child),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  _DashedBorderPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(Radii.xs)));
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
