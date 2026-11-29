import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/models.dart';
import '../../state/chat.dart';
import '../../state/documents.dart';
import '../../state/last_chat.dart';
import '../../state/settings.dart';
import '../../theme/app_theme.dart';
import '../../theme/fonts.dart';
import '../../theme/tokens.dart';
import 'hud.dart';

enum LinkState { online, degraded, offline, checking }

LinkState linkState(AsyncValue<Health> health) => switch (health) {
  AsyncValue(:final value?) when value.ok => LinkState.online,
  AsyncValue(hasValue: true) => LinkState.degraded,
  AsyncValue(hasError: true) => LinkState.offline,
  _ => LinkState.checking,
};

/// The sticky top bar: emblem, title, live readouts and the pill buttons.
class HudHeader extends ConsumerWidget {
  const HudHeader({
    super.key,
    required this.location,
    required this.conversationId,
    this.onOpenSessions,
    this.onOpenMatrix,
    required this.onShowHealth,
  });
  final String location;
  final String? conversationId;
  final VoidCallback? onOpenSessions;
  final VoidCallback? onOpenMatrix;
  final VoidCallback onShowHealth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final settings = ref.watch(settingsProvider);
    final width = MediaQuery.sizeOf(context).width;
    final small = width < Breakpoints.small;
    // Pills drop their labels before the brand gets squeezed.
    final iconsOnly = width < 1180;
    final onChat = location.startsWith('/chat');
    final onLibrary = location.startsWith('/library');

    return Container(
      decoration: BoxDecoration(
        color: hud.panel,
        border: Border(bottom: BorderSide(color: hud.edgeStrong)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: Widths.contentMax),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: small ? Gap.lg : Gap.xxl, vertical: Gap.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (onOpenSessions != null) ...[
                      IconButton(
                        tooltip: 'Sessions',
                        icon: const Icon(Icons.menu, size: 20),
                        onPressed: onOpenSessions,
                      ),
                      const SizedBox(width: Gap.xs),
                    ],
                    const Emblem(),
                    const SizedBox(width: 14),
                    Expanded(
                      child: _Brand(personality: settings.personality.displayName, small: small),
                    ),
                    Wrap(
                      spacing: Gap.sm,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        HudPill(
                          icon: Icons.forum_outlined,
                          label: iconsOnly ? null : 'Chat',
                          tooltip: 'Chat',
                          active: onChat,
                          // Back to the chat you were in (not a new one), unless it is gone.
                          onPressed: () {
                            final to = chatLocation(
                              ref.read(lastChatProvider),
                              ref.read(conversationsProvider).value,
                            );
                            if (to == '/chat') ref.read(lastChatProvider.notifier).set(null);
                            context.go(to);
                          },
                        ),
                        HudPill(
                          icon: Icons.inventory_2_outlined,
                          label: iconsOnly ? null : 'Archive',
                          tooltip: 'Knowledge base',
                          active: onLibrary,
                          onPressed: () => context.go('/library'),
                        ),
                        if (onOpenMatrix != null)
                          HudPill(
                            icon: Icons.memory,
                            label: iconsOnly ? null : 'Matrix',
                            tooltip: 'Toggle matrix',
                            onPressed: onOpenMatrix,
                          ),
                        HudPill(
                          tooltip: 'Developer mode',
                          icon: Icons.code,
                          leading: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: _Dot(on: settings.developerMode),
                          ),
                          label: iconsOnly ? null : 'Dev',
                          onPressed: () {
                            final on = !settings.developerMode;
                            ref.read(settingsProvider.notifier).setDeveloperMode(on);
                            showHudToast(context, on ? 'Developer mode: on' : 'Developer mode: off');
                          },
                        ),
                        _ThemePill(small: iconsOnly),
                        if (onChat && conversationId != null)
                          HudPill(
                            icon: Icons.delete_outline,
                            label: iconsOnly ? null : 'Purge',
                            tooltip: 'Delete this chat',
                            hoverColor: scheme.error,
                            onPressed: () => _purge(context, ref, conversationId!),
                          ),
                      ],
                    ),
                  ],
                ),
                // Live readouts wrap onto a second row, as in the mock.
                if (width >= Breakpoints.sidebarInline)
                  Padding(
                    padding: const EdgeInsets.only(top: Gap.md),
                    child: _Telemetry(onShowHealth: onShowHealth),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _purge(BuildContext context, WidgetRef ref, String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('PURGE SESSION?'),
        content: const Text('This chat and its attached files are deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('CANCEL')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('PURGE')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(conversationsProvider.notifier).delete(id);
      if (!context.mounted) return;
      context.go('/chat');
      showHudToast(context, 'Session buffer cleared');
    } catch (e) {
      if (context.mounted) showHudToast(context, 'Purge failed: $e');
    }
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.personality, required this.small});
  final String personality;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final showBadge = MediaQuery.sizeOf(context).width >= 900;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'VISION '),
                    TextSpan(
                      text: '//',
                      style: TextStyle(color: hud.dark ? Tw.amber400 : Tw.cyan600),
                    ),
                    TextSpan(text: small ? '' : ' SYNTHESIS INTERFACE'),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: hudTitle(size: small ? 15 : 17, weight: FontWeight.w700, spacing: 1.6, color: scheme.onSurface),
              ),
            ),
            if (showBadge) ...[
              const SizedBox(width: Gap.sm),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 2),
                decoration: BoxDecoration(
                  color: hud.dark ? Mock.crimson.withValues(alpha: 0.30) : Tw.cyan500.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: hud.dark ? Tw.rose500.withValues(alpha: 0.40) : Tw.cyan500.withValues(alpha: 0.30),
                  ),
                ),
                child: Text(
                  'CONSTRUCT: ${personality.toUpperCase()}',
                  style: hudLabel(
                    size: 10,
                    weight: FontWeight.w500,
                    spacing: 0.4,
                    color: hud.dark ? Tw.amber300 : Tw.cyan700,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (!small)
          Text(
            'RETRIEVAL-AUGMENTED NEURAL ARCHIVE',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: hudLabel(size: 11, spacing: 2.6, color: scheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

/// Live readouts: archive size, chat model, backend link.
class _Telemetry extends ConsumerWidget {
  const _Telemetry({required this.onShowHealth});
  final VoidCallback onShowHealth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final health = ref.watch(healthProvider);
    final docs = ref.watch(libraryProvider).value ?? const <Document>[];
    final ready = docs.where((d) => d.status == 'ready').length;
    final link = linkState(health);
    final (linkText, linkColor) = switch (link) {
      LinkState.online => ('ONLINE', hud.okText),
      LinkState.degraded => ('DEGRADED', scheme.tertiary),
      LinkState.offline => ('OFFLINE', scheme.error),
      LinkState.checking => ('CHECKING', scheme.outline),
    };
    final base = hudLabel(size: 11, color: scheme.onSurfaceVariant, spacing: 0.4);
    final strong = base.copyWith(fontWeight: FontWeight.w700);
    Widget sep() => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Text('|', style: base.copyWith(color: scheme.onSurfaceVariant.withValues(alpha: 0.3))),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: Gap.xl, vertical: Gap.xs),
      decoration: BoxDecoration(
        border: Border.symmetric(vertical: BorderSide(color: hud.dark ? hud.dividerAccent : scheme.outlineVariant)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onTap: onShowHealth,
              child: Row(
                children: [
                  _LinkDot(link: link, color: hud.dark ? Tw.amber400 : Tw.cyan400),
                  const SizedBox(width: Gap.sm),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'LINK: '),
                        TextSpan(
                          text: linkText,
                          style: strong.copyWith(color: linkColor),
                        ),
                      ],
                    ),
                    style: base,
                  ),
                ],
              ),
            ),
          ),
          sep(),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'ARCHIVE: '),
                TextSpan(
                  text: '$ready ITEM${ready == 1 ? '' : 'S'}',
                  style: strong.copyWith(color: scheme.onSurface),
                ),
              ],
            ),
            style: base,
          ),
          sep(),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'MODEL: '),
                TextSpan(
                  text: '${health.value?.models['chat'] ?? '—'}'.toUpperCase(),
                  style: strong.copyWith(color: hud.dark ? Tw.amber400 : Tw.cyan600),
                ),
              ],
            ),
            style: base,
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.on});
  final bool on;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final color = hud.dark ? Tw.amber400 : Tw.cyan500;
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? color : Colors.transparent,
        border: Border.all(color: on ? color : Theme.of(context).colorScheme.outline),
        boxShadow: on ? [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 8)] : null,
      ),
    );
  }
}

/// White Vision (light) / Vision (dark) switch with the mock's glowing dot.
class _ThemePill extends ConsumerWidget {
  const _ThemePill({required this.small});
  final bool small;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = ref.watch(settingsProvider.select((s) => s.themeMode)) == ThemeMode.dark;
    final dot = Container(
      width: 10,
      height: 10,
      decoration: dark
          ? BoxDecoration(
              shape: BoxShape.circle,
              color: Tw.amber400,
              border: Border.all(color: Mock.crimson, width: 2),
              boxShadow: const [BoxShadow(color: Tw.amber400, blurRadius: 10)],
            )
          : BoxDecoration(
              shape: BoxShape.circle,
              color: Tw.slate100,
              border: Border.all(color: Mock.lightAccent),
              boxShadow: const [BoxShadow(color: Mock.lightAccent, blurRadius: 8)],
            ),
    );
    return HudPill(
      tooltip: 'Switch visual mode',
      leading: dot,
      label: small ? null : (dark ? 'Vision' : 'White Vision'),
      borderColor: dark ? Mock.crimson.withValues(alpha: 0.7) : null,
      onPressed: () {
        ref.read(settingsProvider.notifier).setThemeMode(dark ? ThemeMode.light : ThemeMode.dark);
        showHudToast(context, dark ? 'Mode: White Vision' : 'Mode: Vision');
      },
    );
  }
}

/// The header's link dot: still while the link state is unchanged, and pings
/// for a few seconds when it changes (e.g. online -> offline) to draw the eye.
class _LinkDot extends StatefulWidget {
  const _LinkDot({required this.link, required this.color});
  final LinkState link;
  final Color color;

  @override
  State<_LinkDot> createState() => _LinkDotState();
}

class _LinkDotState extends State<_LinkDot> {
  static const pingFor = Duration(seconds: 3);
  bool _ping = false;
  Timer? _timer;

  @override
  void didUpdateWidget(_LinkDot old) {
    super.didUpdateWidget(old);
    // "checking" is the first load, not a change worth pointing at.
    if (old.link != widget.link && old.link != LinkState.checking) {
      _timer?.cancel();
      setState(() => _ping = true);
      _timer = Timer(pingFor, () {
        if (mounted) setState(() => _ping = false);
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PingDot(color: widget.color, ping: _ping);
}
