import 'package:flutter/material.dart';

/// Bundled font families (see pubspec.yaml).
const kSans = 'Inter';
const kMono = 'JetBrainsMono';
const kDisplay = 'Orbitron';

/// Small uppercase mono label, as used across the HUD (pass text already uppercased).
TextStyle hudLabel({double size = 11, Color? color, FontWeight weight = FontWeight.w400, double spacing = 1.2}) =>
    TextStyle(fontFamily: kMono, fontSize: size, color: color, fontWeight: weight, letterSpacing: spacing, height: 1.3);

/// Orbitron heading used for panel titles and buttons.
TextStyle hudTitle({double size = 12, Color? color, FontWeight weight = FontWeight.w600, double spacing = 2}) =>
    TextStyle(fontFamily: kDisplay, fontSize: size, color: color, fontWeight: weight, letterSpacing: spacing, height: 1.3);
