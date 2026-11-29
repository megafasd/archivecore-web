/// Spacing scale.
abstract final class Gap {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

/// Corner radii (the mock uses 8 for tiles and chips, 12 for frames and bubbles).
abstract final class Radii {
  static const double xs = 8;
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
}

/// Fixed widths of layout columns.
abstract final class Widths {
  static const double sessions = 240;
  static const double sidebar = 360;
  static const double sidebarCompact = 340;
  static const double contentMax = 1440;
  static const double messageColumn = 760;
  static const double userBubble = 640;
}

/// Layout breakpoints.
abstract final class Breakpoints {
  static const double small = 640;
  static const double sidebarInline = 1024;
  static const double sessionsInline = 1280;
}
