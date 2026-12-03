/// Lightweight event reference returned alongside an AI assistant answer.
class AiReferencedEvent {
  final int id;
  final String title;
  final String? eventDate;
  final String? venue;
  final String? status;

  const AiReferencedEvent({
    required this.id,
    required this.title,
    this.eventDate,
    this.venue,
    this.status,
  });

  factory AiReferencedEvent.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'];
    final parsedId = rawId is num
        ? rawId.toInt()
        : int.tryParse(rawId?.toString() ?? '') ?? 0;

    return AiReferencedEvent(
      id: parsedId,
      title: json['title']?.toString().trim().isNotEmpty == true
          ? json['title'].toString().trim()
          : 'Event #$parsedId',
      eventDate: json['event_date']?.toString() ?? json['eventDate']?.toString(),
      venue: json['venue']?.toString(),
      status: json['status']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        if (eventDate != null) 'event_date': eventDate,
        if (venue != null) 'venue': venue,
        if (status != null) 'status': status,
      };
}

/// Single chat turn stored for the active AI assistant session.
class AiChatMessage {
  static const int maxHistoryMessages = 10;
  static const int maxHistoryContentLength = 1000;

  final String id;
  final String role;
  final String content;
  final String? source;
  final List<AiReferencedEvent> referencedEvents;
  final DateTime timestamp;

  const AiChatMessage({
    required this.id,
    required this.role,
    required this.content,
    this.source,
    this.referencedEvents = const [],
    required this.timestamp,
  });

  bool get isUser => role == 'user';
  bool get isFallback => source?.trim().toLowerCase() == 'fallback';

  /// Caps a single history message cleanly without splitting UTF-16 surrogates.
  static String capHistoryContent(
    String raw, {
    int maxChars = maxHistoryContentLength,
  }) {
    final trimmed = raw.trim();
    if (trimmed.length <= maxChars) return trimmed;
    if (maxChars <= 1) return trimmed.substring(0, maxChars);

    var cut = maxChars - 1;
    final lastUnit = trimmed.codeUnitAt(cut - 1);
    if (lastUnit >= 0xD800 && lastUnit <= 0xDBFF && cut > 1) {
      cut -= 1;
    }
    return '${trimmed.substring(0, cut).trimRight()}…';
  }

  /// Builds at most [maxMessages] chronological history turns, each within
  /// [maxChars], omitting blank turns.
  static List<Map<String, dynamic>> buildRecentHistoryPayload(
    List<AiChatMessage> messages, {
    int maxMessages = maxHistoryMessages,
    int maxChars = maxHistoryContentLength,
  }) {
    final nonEmpty =
        messages.where((m) => m.content.trim().isNotEmpty).toList();
    final start =
        nonEmpty.length > maxMessages ? nonEmpty.length - maxMessages : 0;
    return nonEmpty
        .sublist(start)
        .map((m) => m.toHistoryTurn(maxChars: maxChars))
        .toList();
  }

  Map<String, dynamic> toHistoryTurn({
    int maxChars = maxHistoryContentLength,
  }) =>
      {
        'role': isUser ? 'user' : 'assistant',
        'content': capHistoryContent(content, maxChars: maxChars),
      };

  factory AiChatMessage.fromJson(Map<String, dynamic> json) {
    final rawRefs = json['referenced_events'];
    final refs = rawRefs is List
        ? rawRefs
            .whereType<Map>()
            .map((e) => AiReferencedEvent.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.id > 0)
            .toList()
        : const <AiReferencedEvent>[];

    return AiChatMessage(
      id: json['id']?.toString() ??
          DateTime.now().microsecondsSinceEpoch.toString(),
      role: json['role']?.toString() ?? 'assistant',
      content: json['content']?.toString() ?? '',
      source: json['source']?.toString(),
      referencedEvents: refs,
      timestamp: DateTime.tryParse(json['timestamp']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

/// In-memory session store keeping AI chat turns per role while navigating
/// between dashboards, chat, and [EventDetailScreen]. Cleared on logout /
/// session termination via [ApiClient.clearSession].
class AiAssistantSessionStore {
  AiAssistantSessionStore._();

  static final AiAssistantSessionStore instance = AiAssistantSessionStore._();

  final Map<String, List<AiChatMessage>> _messagesByRole = {};

  String _normalizeRole(String role) {
    final normalized = role.trim().toLowerCase();
    return normalized.isEmpty ? 'default' : normalized;
  }

  List<AiChatMessage> messagesFor(String role) {
    final list = _messagesByRole[_normalizeRole(role)];
    if (list == null) return const [];
    return List<AiChatMessage>.unmodifiable(list);
  }

  void addMessage(String role, AiChatMessage message) {
    final key = _normalizeRole(role);
    _messagesByRole.putIfAbsent(key, () => []).add(message);
  }

  void clearRole(String role) {
    _messagesByRole.remove(_normalizeRole(role));
  }

  void clear() {
    _messagesByRole.clear();
  }
}
