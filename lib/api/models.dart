/// Data shapes returned by the Business Layer API.
library;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
double _double(Object? v) => (v as num?)?.toDouble() ?? 0;
/// Longest message the business layer accepts (its MAX_MESSAGE_CHARS).
const maxMessageChars = 8000;

List<int> _ints(Object? v) => [for (final n in (v as List?) ?? const []) (n as num).toInt()];

const terminalStatuses = {'ready', 'failed'};

class Document {
  Document({
    required this.id,
    required this.filename,
    required this.mime,
    required this.modality,
    required this.scope,
    required this.status,
    required this.error,
    required this.durationMs,
    required this.sizeBytes,
    required this.chunkCount,
    required this.createdAt,
    this.note = '',
    this.progress,
    this.progressMessage,
  });

  final String id;
  final String filename;
  final String mime;
  final String modality; // text | audio | video
  final String scope; // library | conversation
  final String status;
  final String error;
  final int durationMs;
  final int sizeBytes;
  final int chunkCount;
  final DateTime createdAt;

  /// What the user said about the file (artist, speaker, a correction); shown to the chat model.
  final String note;

  /// Live progress within the current stage, from the ingestion SSE stream.
  final double? progress;
  final String? progressMessage;

  bool get isDone => terminalStatuses.contains(status);

  factory Document.fromJson(Map<String, dynamic> j) => Document(
    id: j['id'] as String,
    filename: j['filename'] as String,
    mime: j['mime'] as String? ?? '',
    modality: j['modality'] as String,
    scope: j['scope'] as String,
    status: j['status'] as String,
    error: j['error'] as String? ?? '',
    durationMs: _int(j['durationMs']),
    sizeBytes: _int(j['sizeBytes']),
    chunkCount: _int(j['chunkCount']),
    createdAt: DateTime.parse(j['createdAt'] as String),
    note: j['note'] as String? ?? '',
  );

  Document withProgress({
    required String status,
    String? error,
    double? progress,
    String? message,
  }) => Document(
    id: id,
    filename: filename,
    mime: mime,
    modality: modality,
    scope: scope,
    status: status,
    error: error ?? this.error,
    durationMs: durationMs,
    sizeBytes: sizeBytes,
    chunkCount: chunkCount,
    createdAt: createdAt,
    note: note,
    progress: progress,
    progressMessage: message,
  );
}

class Chunk {
  Chunk({
    required this.id,
    required this.documentId,
    required this.chunkIndex,
    required this.content,
    required this.tokenCount,
    required this.startMs,
    required this.endMs,
    required this.frameUrl,
    required this.embeddingDim,
    required this.embeddingPreview,
    this.edited = false,
  });

  final String id;
  final String documentId;
  final int chunkIndex;
  final String content;
  final int tokenCount;
  final int startMs; // -1 when the chunk has no timeline
  final int endMs;
  final String? frameUrl;
  final int embeddingDim;
  final List<double> embeddingPreview;

  /// The user corrected this chunk's text.
  final bool edited;

  bool get hasTimeline => startMs >= 0;

  factory Chunk.fromJson(Map<String, dynamic> j) => Chunk(
    id: j['id'] as String,
    documentId: j['documentId'] as String,
    chunkIndex: _int(j['chunkIndex']),
    content: j['content'] as String,
    tokenCount: _int(j['tokenCount']),
    startMs: _int(j['startMs']),
    endMs: _int(j['endMs']),
    frameUrl: j['frameUrl'] as String?,
    embeddingDim: _int(j['embeddingDim']),
    embeddingPreview: ((j['embeddingPreview'] as List?) ?? const [])
        .map(_double)
        .toList(),
    edited: j['edited'] as bool? ?? false,
  );
}

class Conversation {
  Conversation({required this.id, required this.title, required this.createdAt});

  final String id;
  final String title;
  final DateTime createdAt;

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
    id: j['id'] as String,
    title: j['title'] as String,
    createdAt: DateTime.parse(j['createdAt'] as String),
  );
}

/// A source the answer drew on; stored with the assistant message.
class Citation {
  Citation({
    required this.n,
    required this.chunkId,
    required this.documentId,
    required this.filename,
    required this.modality,
    required this.startMs,
    required this.endMs,
    required this.similarity,
    required this.snippet,
    required this.hasFrame,
    required this.cited,
    this.page = 0,
  });

  final int n;
  final String chunkId;
  final String documentId;
  final String filename;
  final String modality;
  final int startMs;
  final int endMs;
  final double similarity;
  final String snippet;
  final bool hasFrame;

  /// True when the answer text references [n].
  final bool cited;

  /// 1-based PDF page; 0 when not paged (and on answers saved before pages existed).
  final int page;

  factory Citation.fromJson(Map<String, dynamic> j) => Citation(
    n: _int(j['n']),
    chunkId: j['chunkId'] as String,
    documentId: j['documentId'] as String,
    filename: j['filename'] as String,
    modality: j['modality'] as String,
    startMs: _int(j['startMs']),
    endMs: _int(j['endMs']),
    similarity: _double(j['similarity']),
    snippet: j['snippet'] as String? ?? '',
    hasFrame: j['hasFrame'] as bool? ?? false,
    cited: j['cited'] as bool? ?? false,
    page: _int(j['page']),
  );
}

class RetrievalHit {
  RetrievalHit({
    required this.chunkId,
    required this.documentId,
    required this.filename,
    required this.modality,
    required this.content,
    required this.startMs,
    required this.endMs,
    required this.similarity,
    required this.vectorRank,
    required this.textRank,
    required this.rrfScore,
    required this.tokenCount,
    required this.hasFrame,
    required this.n,
    this.focus = false,
    required this.reason,
    this.rerankScore,
    this.keptBy,
    this.overridden = false,
    this.page = 0,
  });

  final String chunkId;
  final String documentId;
  final String filename;
  final String modality;
  final String content;
  final int startMs;
  final int endMs;
  final double similarity;
  final int vectorRank;
  final int textRank;
  final double rrfScore;
  final int tokenCount;
  final bool hasFrame;
  final int? n;

  /// From a file the user sent or pointed at; it skipped the similarity cutoff.
  final bool focus;

  /// used | below-threshold | over-budget
  final String reason;

  /// Cross-encoder relevance (0..1); null when the hits were not reranked.
  final double? rerankScore;

  /// Why it counted as relevant: focus | rerank | similarity | keyword; null when it did not.
  final String? keptBy;

  /// This chat reads a correction into it (an override of a library item).
  final bool overridden;

  /// 1-based PDF page; 0 when not paged.
  final int page;

  bool get used => reason == 'used';

  factory RetrievalHit.fromJson(Map<String, dynamic> j) => RetrievalHit(
    chunkId: j['chunkId'] as String,
    documentId: j['documentId'] as String,
    filename: j['filename'] as String,
    modality: j['modality'] as String,
    content: j['content'] as String,
    startMs: _int(j['startMs']),
    endMs: _int(j['endMs']),
    similarity: _double(j['similarity']),
    vectorRank: _int(j['vectorRank']),
    textRank: _int(j['textRank']),
    rrfScore: _double(j['rrfScore']),
    tokenCount: _int(j['tokenCount']),
    hasFrame: j['hasFrame'] as bool? ?? false,
    n: (j['n'] as num?)?.toInt(),
    focus: j['focus'] as bool? ?? false,
    reason: j['reason'] as String,
    rerankScore: (j['rerankScore'] as num?)?.toDouble(),
    keptBy: j['keptBy'] as String?,
    overridden: j['overridden'] as bool? ?? false,
    page: _int(j['page']),
  );

  /// Historical messages only keep their citations; show them as used hits.
  factory RetrievalHit.fromCitation(Citation c) => RetrievalHit(
    chunkId: c.chunkId,
    documentId: c.documentId,
    filename: c.filename,
    modality: c.modality,
    content: c.snippet,
    startMs: c.startMs,
    endMs: c.endMs,
    similarity: c.similarity,
    vectorRank: 0,
    textRank: 0,
    rrfScore: 0,
    tokenCount: 0,
    hasFrame: c.hasFrame,
    n: c.n,
    reason: 'used',
    page: c.page,
  );
}

/// One item from the inventory route's structured lookup.
class InventoryEntry {
  InventoryEntry({required this.filename, required this.modality, required this.durationMs, required this.scope});

  final String filename;
  final String modality;
  final int durationMs;

  /// library | conversation
  final String scope;

  factory InventoryEntry.fromJson(Map<String, dynamic> j) => InventoryEntry(
    filename: j['filename'] as String,
    modality: j['modality'] as String? ?? 'text',
    durationMs: _int(j['durationMs']),
    scope: j['scope'] as String? ?? 'library',
  );
}

class Retrieval {
  Retrieval({
    this.route = 'content',
    this.items = const [],
    required this.query,
    required this.threshold,
    required this.hits,
    required this.estimatedPromptTokens,
    required this.historyTurns,
    this.rerankThreshold,
  });

  /// Which retriever answered: content (hybrid search), inventory (structured
  /// lookup of what was shared) or general (no retrieval).
  final String route;

  /// Inventory route: the items the lookup returned.
  final List<InventoryEntry> items;
  final String query;

  /// Cosine cutoff, used when the hits were not reranked.
  final double threshold;

  /// Reranker cutoff, or null when the hits were not reranked (off or unavailable).
  final double? rerankThreshold;
  final List<RetrievalHit> hits;
  final int estimatedPromptTokens;
  final int historyTurns;

  factory Retrieval.fromJson(Map<String, dynamic> j) => Retrieval(
    route: j['route'] as String? ?? 'content',
    items: ((j['items'] as List?) ?? const [])
        .map((i) => InventoryEntry.fromJson(i as Map<String, dynamic>))
        .toList(),
    query: j['query'] as String,
    threshold: _double(j['threshold']),
    rerankThreshold: (j['rerankThreshold'] as num?)?.toDouble(),
    hits: (j['hits'] as List)
        .map((h) => RetrievalHit.fromJson(h as Map<String, dynamic>))
        .toList(),
    estimatedPromptTokens: _int(j['estimatedPromptTokens']),
    historyTurns: _int(j['historyTurns']),
  );
}

/// A file sent with a user message.
class MessageAttachment {
  MessageAttachment({required this.documentId, required this.filename, required this.modality});

  final String documentId;
  final String filename;
  final String modality;

  factory MessageAttachment.fromJson(Map<String, dynamic> j) => MessageAttachment(
    documentId: j['documentId'] as String,
    filename: j['filename'] as String,
    modality: j['modality'] as String,
  );

  factory MessageAttachment.of(Document d) =>
      MessageAttachment(documentId: d.id, filename: d.filename, modality: d.modality);
}

class Message {
  Message({
    required this.id,
    required this.role,
    required this.content,
    this.citations = const [],
    this.attachments = const [],
    this.promptTokens = 0,
    this.completionTokens = 0,
    this.estimatedPromptTokens,
    this.retrieval,
    this.correction,
    this.appliedCorrection,
    this.streaming = false,
    this.error,
    this.createdAt,
    this.personality,
  });

  final String id;
  final String role; // user | assistant
  final String content;
  final List<Citation> citations;

  /// Files sent with this (user) message.
  final List<MessageAttachment> attachments;
  final int promptTokens;
  final int completionTokens;
  final int? estimatedPromptTokens;

  /// Full retrieval details; only available for answers streamed in this session.
  final Retrieval? retrieval;

  /// A proposed transcript fix or note from the user's message; only for
  /// answers streamed in this session (nothing is saved until confirmed).
  final Correction? correction;

  /// Normal mode: the correction the server applied without asking (undoable).
  final AppliedCorrection? appliedCorrection;
  final bool streaming;
  final String? error;

  /// When the message was saved; local while streaming.
  final DateTime? createdAt;

  /// Id of the personality that wrote an answer (null when unknown, e.g. the
  /// local greeting). Older answers come back as 'neutral'.
  final String? personality;

  bool get isUser => role == 'user';

  factory Message.fromJson(Map<String, dynamic> j) => Message(
    id: j['id'] as String,
    role: j['role'] as String,
    content: j['content'] as String,
    citations: ((j['citations'] as List?) ?? const [])
        .map((c) => Citation.fromJson(c as Map<String, dynamic>))
        .toList(),
    attachments: ((j['attachments'] as List?) ?? const [])
        .map((a) => MessageAttachment.fromJson(a as Map<String, dynamic>))
        .toList(),
    promptTokens: _int(j['promptTokens']),
    completionTokens: _int(j['completionTokens']),
    createdAt: j['createdAt'] == null ? null : DateTime.tryParse(j['createdAt'] as String)?.toLocal(),
    personality: j['personality'] as String?,
  );

  Message copyWith({
    String? id,
    String? content,
    List<Citation>? citations,
    int? promptTokens,
    int? completionTokens,
    int? estimatedPromptTokens,
    Retrieval? retrieval,
    Correction? correction,
    AppliedCorrection? appliedCorrection,
    bool? streaming,
    String? error,
    DateTime? createdAt,
    String? personality,
  }) => Message(
    id: id ?? this.id,
    role: role,
    content: content ?? this.content,
    citations: citations ?? this.citations,
    attachments: attachments,
    promptTokens: promptTokens ?? this.promptTokens,
    completionTokens: completionTokens ?? this.completionTokens,
    estimatedPromptTokens: estimatedPromptTokens ?? this.estimatedPromptTokens,
    retrieval: retrieval ?? this.retrieval,
    correction: correction ?? this.correction,
    appliedCorrection: appliedCorrection ?? this.appliedCorrection,
    streaming: streaming ?? this.streaming,
    error: error ?? this.error,
    createdAt: createdAt ?? this.createdAt,
    personality: personality ?? this.personality,
  );
}

/// One place in a chunk where the user's correction applies.
class CorrectionEdit {
  CorrectionEdit({
    required this.chunkId,
    required this.documentId,
    required this.filename,
    required this.modality,
    required this.startMs,
    required this.endMs,
    required this.before,
    required this.after,
    required this.context,
    required this.occurrences,
    this.confident = false,
    this.starts = const [],
    this.scope = 'conversation',
  });

  final String chunkId;
  final String documentId;
  final String filename;
  final String modality;
  final int startMs;
  final int endMs;

  /// Exact text to replace in the chunk, and its replacement.
  final String before;
  final String after;

  /// The chunk text around the change.
  final String context;

  /// How many times [before] appears in the chunk (only the matched ones, [starts], change).
  final int occurrences;

  /// The matched words are the ones the user called wrong (not just a similar
  /// line): Normal mode may apply it without asking.
  final bool confident;

  /// Character offsets of the matched occurrences: only these change.
  final List<int> starts;

  /// library: becomes an override for this chat only (other chats keep the
  /// original); conversation: this chat's own attachment, edited.
  final String scope;

  bool get isLibrary => scope == 'library';

  factory CorrectionEdit.fromJson(Map<String, dynamic> j) => CorrectionEdit(
    chunkId: j['chunkId'] as String,
    documentId: j['documentId'] as String,
    filename: j['filename'] as String,
    modality: j['modality'] as String,
    startMs: _int(j['startMs']),
    endMs: _int(j['endMs']),
    before: j['before'] as String,
    after: j['after'] as String,
    context: j['context'] as String? ?? '',
    occurrences: _int(j['occurrences']),
    confident: j['confident'] as bool? ?? false,
    starts: _ints(j['starts']),
    scope: j['scope'] as String? ?? 'conversation',
  );
}

/// Sent before the answer when the user's message corrects a transcript or
/// states a fact about a file. Applied only when the user confirms.
class Correction {
  Correction({required this.wrong, required this.right, required this.edits, this.note});

  final String wrong;
  final String right;
  final List<CorrectionEdit> edits;

  /// A fact to add to a file's note.
  final ({String documentId, String filename, String text})? note;

  bool get isEmpty => edits.isEmpty && note == null;

  /// Safe to apply without asking (the server's rule): every edit holds the
  /// wrong words and all are in one item; a stated fact alone always is.
  bool get isConfident => edits.isEmpty
      ? note != null
      : edits.every((e) => e.confident) && edits.map((e) => e.documentId).toSet().length == 1;

  factory Correction.fromJson(Map<String, dynamic> j) {
    final n = j['note'] as Map<String, dynamic>?;
    return Correction(
      wrong: j['wrong'] as String? ?? '',
      right: j['right'] as String? ?? '',
      edits: ((j['edits'] as List?) ?? const [])
          .map((e) => CorrectionEdit.fromJson(e as Map<String, dynamic>))
          .toList(),
      note: n == null
          ? null
          : (documentId: n['documentId'] as String, filename: n['filename'] as String, text: n['text'] as String),
    );
  }
}

class Health {
  Health(this.json);
  final Map<String, dynamic> json;

  bool get ok => json['ok'] == true;
  Map<String, dynamic> get models => json['models'] as Map<String, dynamic>;
  Map<String, dynamic> get rag => json['rag'] as Map<String, dynamic>;
  bool check(String name) => (json[name] as Map?)?['ok'] == true;
}

String formatMs(int ms) {
  final s = ms ~/ 1000;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

final _citation = RegExp(r'\s?\[\d+\](?!\()');
final _partialCitation = RegExp(r'\s?\[\d*$');

/// Brackets around nothing but markers, "([1])" or "([2][3])": removing just
/// the markers left an empty "()" in the sentence.
final _citationGroup = RegExp(r'\s?\((\s*\[\d+\]\s*,?)+\)');

/// A picture label the model copied from the prompt ("[image 1 attached]");
/// the server removes it on saving, this covers the answer while it streams.
final _pictureLabel = RegExp(
  r'\s?\(\s*\[image \d+ attached\]\s*\)|\s?\[image \d+ attached\]|\s?[—–-]?\s*\(?picture attached \(\d+\)\)?',
  caseSensitive: false,
);

/// The answer text without its [n] citation markers (with any brackets that
/// held only markers) and without copied picture labels. Markdown links like
/// `[1](x)` and ordinary brackets like `print()` are kept. While `streaming`,
/// a half-typed marker at the end is dropped too, so it never flashes on screen.
String stripCitations(String text, {bool streaming = false}) {
  final out = text.replaceAll(_pictureLabel, '').replaceAll(_citationGroup, '').replaceAll(_citation, '');
  return streaming ? out.replaceFirst(_partialCitation, '') : out;
}

/// One applied edit, with what is needed to undo it exactly.
class AppliedEdit {
  AppliedEdit({
    required this.kind,
    required this.chunkId,
    required this.documentId,
    required this.before,
    required this.after,
    this.starts = const [],
    this.overrideId,
  });

  /// edit: this chat's attachment was changed (undo: put [before] back at
  /// [starts]); override: a library item is read differently in this chat
  /// only (undo: delete override [overrideId]).
  final String kind;
  final String chunkId;
  final String documentId;
  final String before;
  final String after;

  /// edit: where each replacement now starts; empty when not exact.
  final List<int> starts;
  final String? overrideId;

  bool get isOverride => kind == 'override';

  factory AppliedEdit.fromJson(Map<String, dynamic> e) => AppliedEdit(
    kind: e['kind'] as String? ?? 'edit',
    chunkId: e['chunkId'] as String,
    documentId: e['documentId'] as String,
    before: e['before'] as String,
    after: e['after'] as String,
    starts: _ints(e['starts']),
    overrideId: e['overrideId'] as String?,
  );
}

/// A correction applied without asking (Normal mode), with what is needed to undo it.
class AppliedCorrection {
  AppliedCorrection({required this.edits, this.note});

  final List<AppliedEdit> edits;

  /// The note before and after the stated fact was added.
  final ({String documentId, String previous, String text})? note;

  bool get isEmpty => edits.isEmpty && note == null;

  factory AppliedCorrection.fromJson(Map<String, dynamic> j) {
    final n = j['note'] as Map<String, dynamic>?;
    return AppliedCorrection(
      edits: [
        for (final e in (j['edits'] as List? ?? const []).cast<Map<String, dynamic>>())
          AppliedEdit.fromJson(e),
      ],
      note: n == null
          ? null
          : (documentId: n['documentId'] as String, previous: n['previous'] as String? ?? '', text: n['text'] as String),
    );
  }
}
