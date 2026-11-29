import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import 'fonts.dart';
import 'tokens.dart';

// ---------------------------------------------------------------------------
// Palette. Every colour the app uses is here, taken from the VisionQuest
// reference mock (its CSS variables and Tailwind classes). Adjust them here.
// ---------------------------------------------------------------------------

/// Tailwind colours the mock uses.
abstract final class Tw {
  static const slate950 = Color(0xFF020617);
  static const slate900 = Color(0xFF0F172A);
  static const slate700 = Color(0xFF334155);
  static const slate600 = Color(0xFF475569);
  static const slate500 = Color(0xFF64748B);
  static const slate400 = Color(0xFF94A3B8);
  static const slate300 = Color(0xFFCBD5E1);
  static const slate200 = Color(0xFFE2E8F0);
  static const slate100 = Color(0xFFF1F5F9);
  static const slate50 = Color(0xFFF8FAFC);
  static const zinc900 = Color(0xFF18181B);
  static const zinc800 = Color(0xFF27272A);
  static const cyan700 = Color(0xFF0E7490);
  static const cyan600 = Color(0xFF0891B2);
  static const cyan500 = Color(0xFF06B6D4);
  static const cyan400 = Color(0xFF22D3EE);
  static const cyan300 = Color(0xFF67E8F9);
  static const sky600 = Color(0xFF0284C7);
  static const sky400 = Color(0xFF38BDF8);
  static const sky200 = Color(0xFFBAE6FD);
  static const amber600 = Color(0xFFD97706);
  static const amber500 = Color(0xFFF59E0B);
  static const amber400 = Color(0xFFFBBF24);
  static const amber300 = Color(0xFFFCD34D);
  static const amber200 = Color(0xFFFDE68A);
  static const yellow400 = Color(0xFFFACC15);
  static const yellow100 = Color(0xFFFEF9C3);
  static const emerald900 = Color(0xFF064E3B);
  static const emerald800 = Color(0xFF065F46);
  static const emerald600 = Color(0xFF059669);
  static const emerald500 = Color(0xFF10B981);
  static const emerald400 = Color(0xFF34D399);
  static const teal300 = Color(0xFF5EEAD4);
  static const rose900 = Color(0xFF881337);
  static const rose600 = Color(0xFFE11D48);
  static const rose500 = Color(0xFFF43F5E);
  static const rose400 = Color(0xFFFB7185);
  static const rose300 = Color(0xFFFDA4AF);
  static const red700 = Color(0xFFB91C1C);
}

/// Mock-specific colours.
abstract final class Mock {
  // vision.* in the mock's Tailwind config
  static const cyan = Color(0xFF00E5FF);
  static const crimson = Color(0xFF9B1B30);
  // :root (White Vision)
  static const lightBg = Color(0xFFF4F7F9);
  static const lightPanel = Color(0xDBFFFFFF); // rgba(255,255,255,.86)
  static const lightElevated = Color(0xFFFFFFFF);
  static const lightText = Color(0xFF0F172A);
  static const lightText2 = Color(0xFF475569);
  static const lightMuted = Color(0xFF64748B);
  static const lightBorder = Color(0xFFCBD5E1);
  static const lightAccent = Color(0xFF00B8D4);
  static const lightGrid = Color(0x0B0F172A); // rgba(15,23,42,.045)
  static const lightUserBg = Color(0xFFE2E8F0);
  static const lightBotBg = Color(0xFFFFFFFF);
  // html.dark (Vision)
  static const darkBg = Color(0xFF0A0B0E);
  static const darkPanel = Color(0xE012141A); // rgba(18,20,26,.88)
  static const darkElevated = Color(0xFF12141A);
  static const darkText = Color(0xFFF8FAFC);
  static const darkText2 = Color(0xFFCBD5E1);
  static const darkMuted = Color(0xFF94A3B8);
  static const darkBorder = Color(0xFF27272A);
  static const darkAccent = Color(0xFFFBBF24);
  static const darkGrid = Color(0x0E10B981); // rgba(16,185,129,.055)
  static const darkUserBg = Color(0xFF1E161D);
  static const darkBotBg = Color(0xFF101319);
}

/// Colours the Material scheme has no role for.
@immutable
class VisionHud extends ThemeExtension<VisionHud> {
  const VisionHud({
    required this.dark,
    required this.panel,
    required this.elevated,
    required this.grid,
    required this.corner,
    required this.accentText,
    required this.accentStrong,
    required this.accentSoft,
    required this.accentHover,
    required this.edge,
    required this.edgeStrong,
    required this.userBubble,
    required this.botBubble,
    required this.strip,
    required this.typingStrip,
    required this.typingText,
    required this.okText,
    required this.dividerAccent,
    required this.buttonGradient,
    required this.buttonGlow,
    required this.gemGradient,
    required this.gemBorder,
    required this.gemGlow,
    required this.hexagon,
    required this.waveColors,
    required this.barA,
    required this.barB,
    required this.barTrack,
    required this.valueA,
    required this.valueB,
  });

  final bool dark;
  final Color panel;
  final Color elevated;
  final Color grid;

  /// HUD corner brackets (`--accent-cyan`).
  final Color corner;

  /// Accent for small text: names, highlighted values, bold text.
  final Color accentText;

  /// Accent for emphasised readouts (cyan-600 / amber-400).
  final Color accentStrong;

  /// Accent for soft badges (text): cyan-700 / amber-300.
  final Color accentSoft;

  /// Hover/focus border (cyan-400 / amber-400).
  final Color accentHover;

  /// Frame and bubble borders.
  final Color edge;

  /// Header bottom border and theme pill border.
  final Color edgeStrong;
  final Color userBubble;
  final Color botBubble;

  /// Background of the chat frame's sub-header strip.
  final Color strip;
  final Color typingStrip;
  final Color typingText;

  /// "Ready"/"secure" green.
  final Color okText;

  /// Border of the dark-mode telemetry block.
  final Color dividerAccent;
  final List<Color> buttonGradient;
  final Color buttonGlow;
  final List<Color> gemGradient;
  final Color gemBorder;
  final Color gemGlow;
  final Color hexagon;
  final List<Color> waveColors;
  final List<Color> barA;
  final List<Color> barB;
  final Color barTrack;
  final Color valueA;
  final Color valueB;

  static VisionHud of(BuildContext context) => Theme.of(context).extension<VisionHud>()!;

  static const light = VisionHud(
    dark: false,
    panel: Mock.lightPanel,
    elevated: Mock.lightElevated,
    grid: Mock.lightGrid,
    corner: Mock.lightAccent,
    accentText: Tw.cyan700,
    accentStrong: Tw.cyan600,
    accentSoft: Tw.cyan700,
    accentHover: Tw.cyan400,
    edge: Mock.lightBorder,
    edgeStrong: Mock.lightBorder,
    userBubble: Mock.lightUserBg,
    botBubble: Mock.lightBotBg,
    strip: Color(0x0D64748B), // slate-500/5
    typingStrip: Color(0x0D06B6D4), // cyan-500/5
    typingText: Tw.cyan700,
    okText: Tw.emerald600,
    dividerAccent: Mock.lightBorder,
    buttonGradient: [Tw.cyan500, Tw.cyan500],
    buttonGlow: Color(0x4D00E5FF), // rgba(0,229,255,.3)
    gemGradient: [Tw.cyan400, Tw.sky200, Colors.white],
    gemBorder: Tw.cyan300,
    gemGlow: Color(0x5900B8D4), // --gem-glow
    hexagon: Tw.cyan500,
    waveColors: [Color(0xFF0097A7), Color(0x4000B8D4)],
    barA: [Tw.amber500, Tw.cyan400],
    barB: [Tw.cyan400, Tw.slate400],
    barTrack: Tw.slate200,
    valueA: Tw.amber600,
    valueB: Tw.cyan600,
  );

  static const darkHud = VisionHud(
    dark: true,
    panel: Mock.darkPanel,
    elevated: Mock.darkElevated,
    grid: Mock.darkGrid,
    corner: Mock.darkAccent,
    accentText: Tw.amber400,
    accentStrong: Tw.amber400,
    accentSoft: Tw.amber300,
    accentHover: Tw.amber400,
    edge: Color(0x739B1B30), // #9b1b30/45
    edgeStrong: Color(0x809B1B30), // #9b1b30/50
    userBubble: Mock.darkUserBg,
    botBubble: Mock.darkBotBg,
    strip: Color(0x1A9B1B30), // #9b1b30/10
    typingStrip: Color(0x1AF59E0B), // amber-500/10
    typingText: Tw.amber400,
    okText: Tw.emerald400,
    dividerAccent: Color(0x66881337), // rose-900/40
    buttonGradient: [Tw.amber500, Tw.yellow400],
    buttonGlow: Color(0x59FBBF24), // rgba(251,191,36,.35)
    gemGradient: [Tw.amber600, Tw.amber400, Tw.yellow100],
    gemBorder: Tw.amber200,
    gemGlow: Color(0x6BF59E0B), // rgba(245,158,11,.42)
    hexagon: Tw.emerald400,
    waveColors: [Tw.amber400, Color(0x61E11D48), Color(0x7310B981)],
    barA: [Mock.crimson, Tw.rose500, Tw.amber400],
    barB: [Tw.emerald500, Tw.teal300],
    barTrack: Tw.zinc900,
    valueA: Tw.amber400,
    valueB: Tw.emerald400,
  );

  @override
  VisionHud copyWith() => this;

  @override
  VisionHud lerp(ThemeExtension<VisionHud>? other, double t) => t < 0.5 ? this : (other as VisionHud? ?? this);
}

// ---------------------------------------------------------------------------

abstract final class AppTheme {
  static const ColorScheme lightScheme = ColorScheme(
    brightness: Brightness.light,
    primary: Tw.cyan700,
    onPrimary: Colors.white,
    primaryContainer: Color(0x1A06B6D4), // cyan-500/10
    onPrimaryContainer: Tw.cyan700,
    secondary: Tw.emerald600,
    onSecondary: Colors.white,
    secondaryContainer: Color(0x1A10B981),
    onSecondaryContainer: Tw.emerald600,
    tertiary: Tw.amber600,
    onTertiary: Colors.white,
    tertiaryContainer: Color(0x1AF59E0B),
    onTertiaryContainer: Tw.amber600,
    error: Tw.rose600,
    onError: Colors.white,
    errorContainer: Color(0x1AF43F5E),
    onErrorContainer: Tw.rose600,
    surface: Mock.lightBg,
    onSurface: Mock.lightText,
    onSurfaceVariant: Mock.lightText2,
    surfaceContainerLowest: Mock.lightBotBg,
    surfaceContainerLow: Mock.lightElevated,
    surfaceContainer: Tw.slate100,
    surfaceContainerHigh: Mock.lightUserBg,
    surfaceContainerHighest: Color(0xFFD8E0E8), // vision.silver
    outline: Mock.lightMuted,
    outlineVariant: Mock.lightBorder,
    inverseSurface: Tw.slate900,
    onInverseSurface: Tw.slate50,
    inversePrimary: Tw.cyan400,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static const ColorScheme darkScheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Tw.amber400,
    onPrimary: Tw.slate950,
    primaryContainer: Color(0x26F59E0B), // amber-500/15
    onPrimaryContainer: Tw.amber300,
    secondary: Tw.emerald400,
    onSecondary: Tw.slate950,
    secondaryContainer: Color(0x2610B981),
    onSecondaryContainer: Tw.emerald400,
    tertiary: Tw.amber500,
    onTertiary: Tw.slate950,
    tertiaryContainer: Color(0x26F59E0B),
    onTertiaryContainer: Tw.amber300,
    error: Tw.rose400,
    onError: Tw.slate950,
    errorContainer: Color(0x40881337),
    onErrorContainer: Tw.rose300,
    surface: Mock.darkBg,
    onSurface: Mock.darkText,
    onSurfaceVariant: Mock.darkText2,
    surfaceContainerLowest: Mock.darkBotBg,
    surfaceContainerLow: Mock.darkElevated,
    surfaceContainer: Color(0xFF15171D),
    surfaceContainerHigh: Mock.darkUserBg,
    surfaceContainerHighest: Tw.zinc900,
    outline: Mock.darkMuted,
    outlineVariant: Mock.darkBorder,
    inverseSurface: Tw.slate50,
    onInverseSurface: Tw.slate900,
    inversePrimary: Tw.amber600,
    shadow: Colors.black,
    scrim: Colors.black,
    surfaceTint: Colors.transparent,
  );

  static ThemeData get light => _build(lightScheme, VisionHud.light);
  static ThemeData get dark => _build(darkScheme, VisionHud.darkHud);

  static ThemeData _build(ColorScheme s, VisionHud hud) {
    final base = ThemeData(useMaterial3: true, colorScheme: s, fontFamily: kSans);
    final r8 = BorderRadius.circular(Radii.xs);
    final r12 = BorderRadius.circular(Radii.sm);
    return base.copyWith(
      extensions: [hud],
      scaffoldBackgroundColor: s.surface,
      canvasColor: s.surface,
      visualDensity: VisualDensity.standard,
      textSelectionTheme: TextSelectionThemeData(
        selectionColor: (hud.dark ? Tw.amber400 : Tw.cyan400).withValues(alpha: 0.45),
        cursorColor: hud.accentText,
      ),
      dividerTheme: DividerThemeData(color: s.outlineVariant, space: 1, thickness: 1),
      appBarTheme: AppBarTheme(
        backgroundColor: hud.panel,
        foregroundColor: s.onSurface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: hudTitle(size: 14, color: s.onSurface),
        shape: Border(bottom: BorderSide(color: hud.edgeStrong)),
      ),
      cardTheme: CardThemeData(
        color: s.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: r8, side: BorderSide(color: s.outlineVariant)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: hud.elevated,
        side: BorderSide(color: s.outlineVariant),
        shape: RoundedRectangleBorder(borderRadius: r8),
        labelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: s.onSurface),
        labelPadding: const EdgeInsets.symmetric(horizontal: Gap.xs),
        padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: 2),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: hud.buttonGradient.first,
          foregroundColor: Tw.slate950,
          shape: RoundedRectangleBorder(borderRadius: r12),
          textStyle: hudTitle(size: 12, weight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(s.onSurface),
          backgroundColor: WidgetStatePropertyAll(hud.elevated),
          shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: r8)),
          side: WidgetStateProperty.resolveWith(
            (st) => BorderSide(color: st.contains(WidgetState.hovered) ? hud.accentHover : s.outlineVariant),
          ),
          textStyle: WidgetStatePropertyAll(hudLabel(size: 12, weight: FontWeight.w500, spacing: 0.5)),
          padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm)),
          minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: hud.accentText, textStyle: hudLabel(size: 12, weight: FontWeight.w600)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: hud.elevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: r12, side: BorderSide(color: hud.edge)),
        titleTextStyle: hudTitle(size: 14, color: s.onSurface),
      ),
      drawerTheme: DrawerThemeData(
        backgroundColor: s.surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(),
        endShape: const RoundedRectangleBorder(),
      ),
      listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: r8)),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: s.surface,
        hintStyle: TextStyle(color: s.outline, fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
        border: OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: s.outlineVariant)),
        enabledBorder: OutlineInputBorder(borderRadius: r12, borderSide: BorderSide(color: s.outlineVariant)),
        focusedBorder: OutlineInputBorder(
          borderRadius: r12,
          borderSide: BorderSide(color: hud.dark ? Tw.amber400 : Tw.cyan500, width: 1.5),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: hud.elevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: r12, side: BorderSide(color: hud.edge)),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(color: s.inverseSurface, borderRadius: BorderRadius.circular(6)),
        textStyle: hudLabel(color: s.onInverseSurface),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: const Radius.circular(999),
        thumbColor: WidgetStateProperty.resolveWith(
          (st) => st.contains(WidgetState.hovered) ? hud.corner : Tw.slate400.withValues(alpha: 0.35),
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(color: hud.accentText),
      snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    );
  }
}

/// Markdown styling for answers: 15px body, bold in the accent, as in the mock.
MarkdownStyleSheet markdownStyle(ThemeData theme) {
  final s = theme.colorScheme;
  final hud = theme.extension<VisionHud>()!;
  final body = TextStyle(fontSize: 15, height: 1.6, color: s.onSurface);
  return MarkdownStyleSheet.fromTheme(theme).copyWith(
    p: body,
    listBullet: body,
    strong: TextStyle(fontWeight: FontWeight.w600, color: hud.dark ? Tw.amber300 : Tw.cyan700),
    a: TextStyle(color: hud.accentText, fontWeight: FontWeight.w600),
    h1: body.copyWith(fontSize: 20, fontWeight: FontWeight.w700),
    h2: body.copyWith(fontSize: 18, fontWeight: FontWeight.w700),
    h3: body.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
    code: TextStyle(fontFamily: kMono, fontSize: 13, backgroundColor: s.surfaceContainerHigh, color: s.onSurface),
    codeblockDecoration: BoxDecoration(
      color: s.surface,
      borderRadius: BorderRadius.circular(Radii.xs),
      border: Border.all(color: s.outlineVariant),
    ),
    codeblockPadding: const EdgeInsets.all(Gap.md),
    blockquoteDecoration: BoxDecoration(
      color: s.surface,
      border: Border(left: BorderSide(color: hud.corner, width: 2)),
    ),
    blockquotePadding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.md, Gap.sm),
    horizontalRuleDecoration: BoxDecoration(border: Border(top: BorderSide(color: s.outlineVariant))),
    tableBorder: TableBorder.all(color: s.outlineVariant),
    blockSpacing: 10,
  );
}
