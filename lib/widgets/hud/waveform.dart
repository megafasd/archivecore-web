import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../theme/app_theme.dart';

/// Decorative "neural pulse": the mock's renderWave(), ported. Faster and
/// taller while [active] (an answer is streaming).
class Waveform extends StatefulWidget {
  const Waveform({super.key, required this.active});
  final bool active;

  @override
  State<Waveform> createState() => _WaveformState();
}

class _WaveformState extends State<Waveform> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _phase = ValueNotifier<double>(0);
  Duration _last = Duration.zero;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _ticker.stop();
    } else if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    // The mock advances the phase once per animation frame (~60fps).
    final frames = (elapsed - _last).inMicroseconds / 16667;
    _last = elapsed;
    _phase.value += (widget.active ? 0.14 : 0.04) * frames;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hud = VisionHud.of(context);
    return RepaintBoundary(
      child: CustomPaint(
        painter: _WavePainter(phase: _phase, active: widget.active, hud: hud),
        size: Size.infinite,
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({required this.phase, required this.active, required this.hud}) : super(repaint: phase);
  final ValueNotifier<double> phase;
  final bool active;
  final VisionHud hud;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, mid = h / 2;
    final ph = phase.value;
    final amp = active ? h * 0.34 : h * 0.16;

    canvas.drawLine(
      Offset(0, mid),
      Offset(w, mid),
      Paint()
        ..color = hud.dark ? const Color(0x14FFFFFF) : const Color(0x140F172A)
        ..strokeWidth = 1,
    );

    void wave(Color color, double width, double step, double Function(double x) y) {
      final path = Path()..moveTo(0, y(0));
      for (double x = step; x <= w; x += step) {
        path.lineTo(x, y(x));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = width
          ..style = PaintingStyle.stroke,
      );
    }

    double env(double x) => math.sin(x / w * math.pi);

    // Secondary harmonic.
    wave(hud.waveColors[1], 1.4, 3, (x) => mid + math.cos(x / w * math.pi * 4 - ph * 0.8) * amp * 0.7 * env(x));
    // Primary wave.
    wave(hud.waveColors[0], 2, 2, (x) => mid + math.sin(x / w * math.pi * 5 + ph) * amp * env(x));
    // Emerald accent wave, dark mode only.
    if (hud.waveColors.length > 2) {
      wave(hud.waveColors[2], 1.1, 3, (x) => mid + math.sin(x / w * math.pi * 6 - ph * 1.15) * amp * 0.45 * env(x));
    }
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.active != active || old.hud != hud;
}
