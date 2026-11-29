import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/fonts.dart';
import '../../theme/tokens.dart';

bool _still(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;

/// The faint 36px grid behind the whole app.
class GridBackground extends StatelessWidget {
  const GridBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: CustomPaint(painter: _GridPainter(hud.grid), child: child),
    );
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 36) {
      canvas.drawLine(Offset(x + 0.5, 0), Offset(x + 0.5, size.height), p);
    }
    for (double y = 0; y <= size.height; y += 36) {
      canvas.drawLine(Offset(0, y + 0.5), Offset(size.width, y + 0.5), p);
    }
  }

  @override
  bool shouldRepaint(_GridPainter old) => old.color != color;
}

/// A HUD panel: translucent fill, 1px border and two accent corner brackets.
class HudFrame extends StatelessWidget {
  const HudFrame({super.key, required this.child, this.padding, this.radius = Radii.sm, this.clip = false});
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double radius;

  /// Clip the content to the rounded frame (for frames with their own strips).
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final shape = BorderRadius.circular(radius);
    Widget content = Padding(padding: padding ?? EdgeInsets.zero, child: child);
    if (clip) content = ClipRRect(borderRadius: shape, child: content);
    return CustomPaint(
      foregroundPainter: _CornerPainter(hud.corner),
      child: Container(
        decoration: BoxDecoration(
          color: hud.panel,
          borderRadius: shape,
          border: Border.all(color: hud.dark ? scheme.outlineVariant : scheme.outlineVariant),
          boxShadow: hud.dark
              ? const [BoxShadow(color: Color(0x8C000000), blurRadius: 30, offset: Offset(0, 8))]
              : null,
        ),
        foregroundDecoration: hud.dark
            ? BoxDecoration(
                borderRadius: shape,
                border: const Border(top: BorderSide(color: Color(0x599B1B30))),
              )
            : null,
        child: content,
      ),
    );
  }
}

class _CornerPainter extends CustomPainter {
  _CornerPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    const l = 10.0;
    // Top-left, drawn over the 1px border (-1px offset, 2px stroke).
    canvas.drawPath(
      Path()
        ..moveTo(0, l)
        ..lineTo(0, 0)
        ..lineTo(l, 0),
      p,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - l, size.height)
        ..lineTo(size.width, size.height)
        ..lineTo(size.width, size.height - l),
      p,
    );
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.color != color;
}

/// A small rotated square, used as a bullet before panel titles.
class Diamond extends StatelessWidget {
  const Diamond({super.key, required this.color, this.size = 8});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: math.pi / 4,
    child: SizedBox(
      width: size,
      height: size,
      child: ColoredBox(color: color),
    ),
  );
}

/// Panel heading: diamond + Orbitron title + optional mono label on the right.
class HudSectionTitle extends StatelessWidget {
  const HudSectionTitle(this.title, {super.key, required this.diamond, this.trailing});
  final String title;
  final Color diamond;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.md),
      child: Row(
        children: [
          Diamond(color: diamond),
          const SizedBox(width: Gap.sm),
          Expanded(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: hudTitle(size: 12, color: scheme.onSurface, spacing: 1.6),
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: Gap.sm), trailing!],
        ],
      ),
    );
  }
}

/// Mono label used as the right-hand part of a section title.
Widget hudTrailing(BuildContext context, String text, {Color? color}) =>
    Text(text.toUpperCase(), style: hudLabel(size: 10, color: color ?? Theme.of(context).colorScheme.outline));

/// A small mono badge with a tinted fill and border.
class HudTag extends StatelessWidget {
  const HudTag(this.text, {super.key, required this.color, this.fill, this.border, this.size = 10});
  final String text;
  final Color color;
  final Color? fill;
  final Color? border;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: fill ?? color.withValues(alpha: 0.10),
      borderRadius: BorderRadius.circular(4),
      border: border == null ? null : Border.all(color: border!),
    ),
    child: Text(
      text.toUpperCase(),
      style: hudLabel(size: size, color: color, weight: FontWeight.w500, spacing: 0.6),
    ),
  );
}

/// The diamond "gem": a rotated square with a border and a smaller core.
/// With [pulse], it breathes (scale 1 -> 1.1) and its glow grows.
class Gem extends StatefulWidget {
  const Gem({
    super.key,
    required this.size,
    this.core,
    this.coreGradient,
    required this.border,
    this.fill,
    this.glow,
    this.pulse = false,
    this.coreFraction = 0.4,
  });
  final double size;
  final Color? core;
  final List<Color>? coreGradient;
  final Color border;
  final Color? fill;
  final Color? glow;
  final bool pulse;
  final double coreFraction;

  @override
  State<Gem> createState() => _GemState();
}

class _GemState extends State<Gem> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.pulse && !_still(context)) {
      if (!_c.isAnimating) _c.repeat(reverse: true);
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        // Only the glow breathes; the gem keeps its size (scaling read as zooming).
        final t = Curves.easeInOut.transform(_c.value);
        final glow = widget.glow;
        final s = widget.size;
        final gradientCore = widget.coreGradient != null;
        return Transform.rotate(
          angle: math.pi / 4,
          child: Container(
            width: s,
            height: s,
            decoration: BoxDecoration(
              color: gradientCore ? null : widget.fill,
              gradient: gradientCore
                  ? LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight, colors: widget.coreGradient!)
                  : null,
              borderRadius: BorderRadius.circular(2),
              border: Border.all(color: widget.border),
              boxShadow: glow == null ? null : [BoxShadow(color: glow, blurRadius: 14 + 12 * t)],
            ),
            alignment: Alignment.center,
            child: gradientCore || widget.core == null
                ? null
                : SizedBox(
                    width: s * widget.coreFraction,
                    height: s * widget.coreFraction,
                    child: ColoredBox(color: widget.core!),
                  ),
          ),
        );
      },
    );
  }
}

/// The header emblem: a dashed hexagon rotating once per 18s around a pulsing gem.
class Emblem extends StatefulWidget {
  const Emblem({super.key, this.size = 40});
  final double size;

  @override
  State<Emblem> createState() => _EmblemState();
}

class _EmblemState extends State<Emblem> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 18));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RotationTransition(
            turns: _c,
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _HexPainter(hud.hexagon.withValues(alpha: 0.75)),
            ),
          ),
          Gem(
            size: widget.size * 0.35,
            coreGradient: hud.gemGradient,
            border: hud.gemBorder,
            glow: hud.gemGlow,
            pulse: true,
          ),
        ],
      ),
    );
  }
}

class _HexPainter extends CustomPainter {
  _HexPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 40;
    final pts = [
      const Offset(20, 2),
      const Offset(36, 11),
      const Offset(36, 29),
      const Offset(20, 38),
      const Offset(4, 29),
      const Offset(4, 11),
    ].map((o) => o * k).toList();
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      final len = (b - a).distance;
      final dir = (b - a) / len;
      for (double d = 0; d < len; d += 5 * k) {
        canvas.drawLine(a + dir * d, a + dir * math.min(d + 3 * k, len), p);
      }
    }
  }

  @override
  bool shouldRepaint(_HexPainter old) => old.color != color;
}

/// Three bouncing dots, staggered 0/150/300ms.
class TypingDots extends StatefulWidget {
  const TypingDots({super.key, required this.colors});
  final List<Color> colors;

  @override
  State<TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Transform.translate(
              offset: Offset(0, -6 * _bounce((_c.value - i * 0.15) % 1)),
              child: Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: widget.colors[i % widget.colors.length], shape: BoxShape.circle),
              ),
            ),
          ),
      ],
    ),
  );

  // Tailwind's animate-bounce: up in the first half, down in the second.
  double _bounce(double t) => t < 0.5 ? Curves.easeOut.transform(t * 2) : 1 - Curves.easeIn.transform((t - 0.5) * 2);
}

/// Fades and slides a child up 10px when it first appears (the mock's msg-animate).
class FadeSlideIn extends StatefulWidget {
  const FadeSlideIn({super.key, required this.child, this.animate = true});
  final Widget child;
  final bool animate;

  @override
  State<FadeSlideIn> createState() => _FadeSlideInState();
}

class _FadeSlideInState extends State<FadeSlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));

  @override
  void initState() {
    super.initState();
    if (widget.animate) {
      _c.forward();
    } else {
      _c.value = 1;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_still(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, child) {
      final t = Curves.easeOut.transform(_c.value);
      return Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: child),
      );
    },
    child: widget.child,
  );
}

/// A blinking/pinging status dot.
class PingDot extends StatefulWidget {
  const PingDot({super.key, required this.color, this.size = 8, this.ping = true});
  final Color color;
  final double size;
  final bool ping;

  @override
  State<PingDot> createState() => _PingDotState();
}

class _PingDotState extends State<PingDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 1));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(PingDot old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.ping && !_still(context)) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, _) => Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (_c.isAnimating)
              Transform.scale(
                scale: 1 + _c.value,
                child: Container(
                  width: s,
                  height: s,
                  decoration: BoxDecoration(
                    color: widget.color.withValues(alpha: 0.75 * (1 - _c.value)),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            Container(
              width: s,
              height: s,
              decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle),
            ),
          ],
        ),
      ),
    );
  }
}

/// A non-blocking HUD toast in the bottom-right corner, hidden after 3s.
void showHudToast(BuildContext context, String text) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _activeToast?.remove();
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => _HudToast(
      text: text,
      onDone: () {
        if (_activeToast == entry) _activeToast = null;
        if (entry.mounted) entry.remove();
      },
    ),
  );
  _activeToast = entry;
  overlay.insert(entry);
}

OverlayEntry? _activeToast;

class _HudToast extends StatefulWidget {
  const _HudToast({required this.text, required this.onDone});
  final String text;
  final VoidCallback onDone;

  @override
  State<_HudToast> createState() => _HudToastState();
}

class _HudToastState extends State<_HudToast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));

  @override
  void initState() {
    super.initState();
    _c.forward();
    Future.delayed(const Duration(seconds: 3), () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    return Positioned(
      right: 20,
      bottom: 20,
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Opacity(
            opacity: _c.value,
            child: Transform.translate(offset: Offset(0, 40 * (1 - _c.value)), child: child),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: HudFrame(
              radius: Radii.xs,
              padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Diamond(color: hud.dark ? Tw.amber400 : Tw.cyan400),
                  const SizedBox(width: Gap.md),
                  Text(
                    widget.text.toUpperCase(),
                    style: hudLabel(size: 12, color: Theme.of(context).colorScheme.onSurface),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The mock's outlined pill buttons in the header.
class HudPill extends StatefulWidget {
  const HudPill({
    super.key,
    this.icon,
    this.leading,
    this.label,
    required this.onPressed,
    this.tooltip,
    this.active = false,
    this.hoverColor,
    this.borderColor,
  });
  final IconData? icon;
  final Widget? leading;
  final String? label;
  final VoidCallback? onPressed;
  final String? tooltip;
  final bool active;

  /// Text/border colour on hover (defaults to the accent).
  final Color? hoverColor;
  final Color? borderColor;

  @override
  State<HudPill> createState() => _HudPillState();
}

class _HudPillState extends State<HudPill> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.hoverColor ?? hud.accentHover;
    final border = widget.active
        ? hud.accentHover
        : _hover
        ? accent
        : (widget.borderColor ?? scheme.outlineVariant);
    final fg = widget.active
        ? hud.accentText
        : _hover && widget.hoverColor != null
        ? widget.hoverColor!
        : scheme.onSurface;
    Widget pill = MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      cursor: widget.onPressed == null ? MouseCursor.defer : SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: Gap.md),
          decoration: BoxDecoration(
            color: widget.active ? scheme.primaryContainer : hud.elevated,
            borderRadius: BorderRadius.circular(Radii.xs),
            border: Border.all(color: border),
            boxShadow: hud.dark
                ? null
                : const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.leading != null) widget.leading!,
              if (widget.icon != null) Icon(widget.icon, size: 16, color: fg),
              if (widget.label != null) ...[
                if (widget.icon != null || widget.leading != null) const SizedBox(width: 6),
                Text(
                  widget.label!.toUpperCase(),
                  style: hudLabel(size: 12, color: fg, weight: FontWeight.w500, spacing: 0.5),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    if (widget.tooltip != null) pill = Tooltip(message: widget.tooltip!, child: pill);
    return pill;
  }
}
