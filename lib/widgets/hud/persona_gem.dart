import 'package:flutter/material.dart';

import '../../models/personality.dart';
import 'hud.dart';

/// The personality's diamond avatar (mock: gemBorderClass + gemCoreClass).
class PersonaGem extends StatelessWidget {
  const PersonaGem(this.personality, {super.key, this.size = 16});
  final Personality personality;
  final double size;

  @override
  Widget build(BuildContext context) {
    final core = personality.coreColor(context);
    return SizedBox(
      width: size * 1.2,
      height: size * 1.2,
      child: Center(
        child: Gem(
          size: size * 0.85,
          core: core,
          border: core.withValues(alpha: 0.65),
          fill: core.withValues(alpha: 0.12),
          coreFraction: 0.42,
        ),
      ),
    );
  }
}
