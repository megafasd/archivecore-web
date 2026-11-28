/// Data shapes returned by the Business Layer API.
library;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;
double _double(Object? v) => (v as num?)?.toDouble() ?? 0;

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
  );
}

class Retrieval {
  Retrieval({
    required this.query,
    required this.threshold,
    required this.hits,
    required this.estimatedPromptTokens,
    required this.historyTurns,
  });

  final String query;
  final double threshold;
  final List<RetrievalHit> hits;
  final int estimatedPromptTokens;
  final int historyTurns;

  factory Retrieval.fromJson(Map<String, dynamic> j) => Retrieval(
    query: j['query'] as String,
    threshold: _double(j['threshold']),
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
    this.streaming = false,
    this.error,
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
  final bool streaming;
  final String? error;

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
  );

  Message copyWith({
    String? id,
    String? content,
    List<Citation>? citations,
    int? promptTokens,
    int? completionTokens,
    int? estimatedPromptTokens,
    Retrieval? retrieval,
    bool? streaming,
    String? error,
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
    streaming: streaming ?? this.streaming,
    error: error ?? this.error,
  );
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
