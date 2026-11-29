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
    prompts: [
      "Summarize what I've shared",
      'What are the key points?',
      'List any dates or deadlines',
      'What questions does this leave open?',
    ],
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
    prompts: [
      "Summarize what I've shared",
      'What is the central idea here?',
      'What connects these items?',
      'What might I have missed?',
    ],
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
    prompts: ['Brief me on the archive', 'List key facts', 'Any dates or deadlines?', 'Who is involved?'],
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
    prompts: ['Give me the quick rundown', 'What should I do first?', 'Any action items?', 'Explain it simply'],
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
    prompts: [
      'Summarize, efficiently',
      'What is the weakest argument here?',
      "What's actually important?",
      "What's missing?",
    ],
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
    required this.prompts,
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
  final List<String> prompts;

  /// Colour of the assistant's name label.
  Color nameColor(BuildContext context) => _dark(context) ? nameDark : nameLight;

  /// Colour of the gem core.
  Color coreColor(BuildContext context) => _dark(context) ? coreDark : coreLight;

  /// Colour of the dot in the construct grid.
  Color dotColor(BuildContext context) => _dark(context) ? (dotDark ?? dot) : dot;

  static bool _dark(BuildContext context) => Theme.of(context).brightness == Brightness.dark;

  static Personality fromId(String? id) => values.firstWhere((p) => p.id == id, orElse: () => Personality.neutral);
}
