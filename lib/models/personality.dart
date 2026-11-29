import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The assistant's tone, name, accent and starter copy. The accents are the
/// reference mock's per-construct Tailwind colours; the page theme itself
/// depends only on light/dark.
enum Personality {
  neutral(
    id: 'neutral',
    displayName: 'Standard Core',
    tagline: 'General assistant',
    nameLight: Tw.slate700,
    nameDark: Tw.slate200,
    coreLight: Tw.slate500,
    coreDark: Tw.slate300,
    dot: Tw.slate400,
    greeting: "**Standard Core** online. Ask a question and I'll answer from what you've shared when it's relevant, "
        "or from general knowledge when it isn't.",
    placeholder: "Ask anything about what you've shared...",
    starter: 'What are the key points?',
  ),
  vision(
    id: 'vision',
    displayName: 'Vision',
    tagline: 'Synthesis core',
    nameLight: Tw.cyan700,
    nameDark: Tw.amber400,
    coreLight: Tw.cyan400,
    coreDark: Tw.amber400,
    dot: Tw.cyan400,
    dotDark: Tw.amber400,
    greeting: 'Greetings. Your archive is indexed and ready. Ask me anything; where your material holds the answer, '
        'I will draw on it, and tell you where it came from.',
    placeholder: 'Transmit a query to Vision...',
    starter: 'What connects these items?',
  ),
  edith(
    id: 'edith',
    displayName: 'E.D.I.T.H.',
    tagline: 'Tactical analysis',
    nameLight: Tw.sky600,
    nameDark: Tw.sky400,
    coreLight: Tw.sky400,
    coreDark: Tw.sky400,
    dot: Tw.sky400,
    greeting: 'Systems ready. Archive indexed. State your query.',
    placeholder: 'Issue a directive...',
    starter: 'Brief me on the archive',
  ),
  friday(
    id: 'friday',
    displayName: 'F.R.I.D.A.Y.',
    tagline: 'Operations support',
    nameLight: Tw.emerald600,
    nameDark: Tw.emerald400,
    coreLight: Tw.emerald400,
    coreDark: Tw.emerald400,
    dot: Tw.emerald400,
    greeting: "All green on my side! Your material's loaded and searchable. What do you need?",
    placeholder: 'Send a request...',
    starter: 'Give me the quick rundown',
  ),
  ultron(
    id: 'ultron',
    displayName: 'Ultron',
    tagline: 'Apex reasoning',
    nameLight: Tw.rose600,
    nameDark: Tw.rose400,
    coreLight: Tw.rose500,
    coreDark: Tw.rose500,
    dot: Tw.rose500,
    greeting: "Your archive is loaded. Modest, but serviceable. Ask your question; I'll make it worth the effort.",
    placeholder: 'Ask, if you must...',
    starter: "What's actually important?",
  );

  const Personality({
    required this.id,
    required this.displayName,
    required this.tagline,
    required this.nameLight,
    required this.nameDark,
    required this.coreLight,
    required this.coreDark,
    required this.dot,
    this.dotDark,
    required this.greeting,
    required this.placeholder,
    required this.starter,
  });

  /// Sent to the API.
  final String id;
  final String displayName;
  final String tagline;
  final Color nameLight;
  final Color nameDark;
  final Color coreLight;
  final Color coreDark;
  final Color dot;
  final Color? dotDark;

  /// Shown as the first message of an empty chat. Not sent to the model.
  final String greeting;
  final String placeholder;
  /// One personality-flavoured starter prompt; the others come from what is shared.
  final String starter;

  /// Colour of the assistant's name label.
  Color nameColor(BuildContext context) => _dark(context) ? nameDark : nameLight;

  /// Colour of the gem core.
  Color coreColor(BuildContext context) => _dark(context) ? coreDark : coreLight;

  /// Colour of the dot in the construct grid.
  Color dotColor(BuildContext context) => _dark(context) ? (dotDark ?? dot) : dot;

  static bool _dark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Personality fromId(String? id) => values.firstWhere((p) => p.id == id, orElse: () => Personality.neutral);
}
