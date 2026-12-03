import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_page_scaffold.dart';
import '../../core/widgets/app_pressable.dart';
import '../../core/widgets/app_spinner.dart';
import '../../core/widgets/error_state_view.dart';
import '../../models/ai_chat_message.dart';
import '../student/event_detail_screen.dart';

class AiAssistantChatScreen extends StatefulWidget {
  final String role;
  final int? eventId;
  final String? initialContextLabel;

  const AiAssistantChatScreen({
    super.key,
    this.role = 'student',
    this.eventId,
    this.initialContextLabel,
  });

  @override
  State<AiAssistantChatScreen> createState() => _AiAssistantChatScreenState();
}

class _AiAssistantChatScreenState extends State<AiAssistantChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  late List<String> _suggestions = _defaultSuggestionsForRole(widget.role);
  bool _assistantEnabled = true;
  bool _isSending = false;
  String? _errorMessage;
  String? _lastFailedQuestion;

  static List<String> _defaultSuggestionsForRole(String role) {
    switch (role.trim().toLowerCase()) {
      case 'organizer':
        return const [
          'What are the upcoming events this week?',
          'Which events have waiting lists?',
          'How are my active events performing?',
        ];
      case 'management':
        return const [
          'What is our overall turnout rate?',
          'What are the upcoming events this week?',
          'Which events had the highest attendance?',
        ];
      case 'administrator':
      case 'admin':
        return const [
          'How many events are pending approval?',
          'What are the upcoming events this week?',
          'Summarize recent campus event activity',
        ];
      default:
        return const [
          'What events can I join?',
          'What are the upcoming events this week?',
          'Where is my next registered event?',
        ];
    }
  }

  List<AiChatMessage> get _messages =>
      AiAssistantSessionStore.instance.messagesFor(widget.role);

  @override
  void initState() {
    super.initState();
    _loadSuggestions();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    try {
      final queryParams = <String, String>{
        'role': widget.role,
        if (widget.eventId != null) 'event_id': '${widget.eventId}',
      };
      final response = await ApiClient().get(
        ApiConstants.assistantSuggestions,
        queryParams: queryParams,
      );
      if (!mounted || !response.success) return;

      if (response.data is Map && response.data['enabled'] == false) {
        setState(() {
          _assistantEnabled = false;
          _suggestions = const [];
        });
        return;
      }

      final rawList = response.data is List
          ? response.data as List
          : (response.data is Map && response.data['suggestions'] is List)
              ? response.data['suggestions'] as List
              : null;

      if (rawList != null) {
        final parsed = rawList
            .map((e) => e.toString().trim())
            .where((e) => e.isNotEmpty)
            .toList();
        if (parsed.isNotEmpty) {
          setState(() => _suggestions = parsed);
        }
      }
    } catch (_) {
      // Silently preserve default role suggestions when offline or unavailable.
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_scrollController.hasClients) return;
      await _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
      for (var i = 0; i < 3; i++) {
        if (!mounted || !_scrollController.hasClients) return;
        final target = _scrollController.position.maxScrollExtent;
        if ((target - _scrollController.offset).abs() < 1) break;
        _scrollController.jumpTo(target);
        await WidgetsBinding.instance.endOfFrame;
      }
    });
  }

  Future<void> _sendQuestion(String rawQuestion, {bool isRetry = false}) async {
    final question = rawQuestion.trim();
    if (!_assistantEnabled || question.isEmpty || _isSending) return;

    final existing = _messages;
    final historySource = isRetry &&
            existing.isNotEmpty &&
            existing.last.isUser &&
            existing.last.content == question
        ? existing.sublist(0, existing.length - 1)
        : existing;

    final recentHistory = AiChatMessage.buildRecentHistoryPayload(historySource);

    if (!isRetry) {
      _inputController.clear();
      AiAssistantSessionStore.instance.addMessage(
        widget.role,
        AiChatMessage(
          id: 'user-${DateTime.now().microsecondsSinceEpoch}',
          role: 'user',
          content: question,
          timestamp: DateTime.now(),
        ),
      );
    }

    setState(() {
      _isSending = true;
      _errorMessage = null;
      _lastFailedQuestion = null;
    });
    _scrollToBottom();

    final payload = <String, dynamic>{
      'question': question,
      if (widget.eventId != null) 'event_id': widget.eventId,
      'history': recentHistory,
    };

    final response = await ApiClient().post(
      ApiConstants.assistantAsk,
      payload,
      timeout: const Duration(seconds: 25),
    );

    if (!mounted) return;

    if (response.success) {
      final dataMap = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : (response.rawBody ?? const <String, dynamic>{});

      final answerText = (dataMap['answer'] ??
              dataMap['reply'] ??
              dataMap['message'] ??
              response.message ??
              '')
          .toString()
          .trim();

      final rawRefs = dataMap['referenced_events'];
      final refs = rawRefs is List
          ? rawRefs
              .whereType<Map>()
              .map((e) => AiReferencedEvent.fromJson(
                    Map<String, dynamic>.from(e),
                  ))
              .where((e) => e.id > 0)
              .toList()
          : const <AiReferencedEvent>[];

      final source = dataMap['source']?.toString();

      AiAssistantSessionStore.instance.addMessage(
        widget.role,
        AiChatMessage(
          id: 'assistant-${DateTime.now().microsecondsSinceEpoch}',
          role: 'assistant',
          content: answerText.isEmpty
              ? 'No response details were returned for that query.'
              : answerText,
          source: source,
          referencedEvents: refs,
          timestamp: DateTime.now(),
        ),
      );

      setState(() {
        _isSending = false;
        _errorMessage = null;
        _lastFailedQuestion = null;
      });
      _scrollToBottom();
    } else {
      final errorCode = response.rawBody?['error_code']?.toString();
      if (errorCode == 'ERR_AI_DISABLED') {
        setState(() {
          _assistantEnabled = false;
          _suggestions = const [];
          _isSending = false;
          _errorMessage = null;
          _lastFailedQuestion = null;
        });
        _scrollToBottom();
        return;
      }
      final sanitized = ErrorStateView.sanitize(
        response.message ?? 'Unable to reach the assistant right now.',
      );
      setState(() {
        _isSending = false;
        _errorMessage = sanitized;
        _lastFailedQuestion = question;
      });
      _scrollToBottom();
    }
  }

  void _openEventDetail(AiReferencedEvent ref) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EventDetailScreen(eventId: ref.id),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, AppDesignTokens d) {
    final compactScale = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(vertical: compactScale ? d.sm : d.md),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - d.md),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  if (!compactScale) ...[
                    Container(
                      padding: EdgeInsets.all(d.md),
                      decoration: BoxDecoration(
                        color: d.selection,
                        borderRadius: BorderRadius.circular(d.radiusCard),
                        border: Border.all(color: d.border, width: 1),
                      ),
                      child: Icon(
                        LucideIcons.sparkles,
                        size: 28,
                        weight: 300,
                        color: d.foreground,
                      ),
                    ),
                    SizedBox(height: d.md),
                  ],
                  Text(
                    'Ask Attendify AI',
                    style: d.sectionTitle.copyWith(fontWeight: FontWeight.w700),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: d.xs),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Text(
                      widget.initialContextLabel != null &&
                              widget.initialContextLabel!.trim().isNotEmpty
                          ? 'Ask about ${widget.initialContextLabel} or campus events and schedules.'
                          : 'Get quick answers about campus events, schedules, capacity, and attendance.',
                      style: d.supporting,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (_assistantEnabled) ...[
                    SizedBox(height: compactScale ? d.sm : d.md),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: d.sm,
                      runSpacing: d.sm,
                      children: [
                        for (final suggestion in _suggestions)
                          AppPressable(
                            semanticLabel: suggestion,
                            onPressed: _isSending
                                ? null
                                : () => _sendQuestion(suggestion),
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: d.md,
                                vertical: d.sm + 2,
                              ),
                              decoration: BoxDecoration(
                                color: d.card,
                                borderRadius: BorderRadius.circular(d.radiusPill),
                                border: Border.all(color: d.border, width: 1),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.messageSquare,
                                    size: 14,
                                    weight: 300,
                                    color: d.mutedForeground,
                                  ),
                                  SizedBox(width: d.sm),
                                  Flexible(
                                    child: Text(
                                      suggestion,
                                      style: d.supporting.copyWith(
                                        color: d.foreground,
                                        fontWeight: FontWeight.w500,
                                      ),
                                      softWrap: true,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildMessageBubble(
    BuildContext context,
    AppDesignTokens d,
    AiChatMessage msg,
  ) {
    final isUser = msg.isUser;
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Container(
          margin: EdgeInsets.only(bottom: d.gap),
          padding: EdgeInsets.all(d.md),
          decoration: BoxDecoration(
            color: isUser ? d.primary : d.card,
            borderRadius: BorderRadius.circular(d.radiusCard),
            border: isUser ? null : Border.all(color: d.border, width: 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!isUser && msg.isFallback) ...[
                Container(
                  margin: EdgeInsets.only(bottom: d.sm),
                  padding: EdgeInsets.symmetric(
                    horizontal: d.sm,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: d.secondary,
                    borderRadius: BorderRadius.circular(d.radiusPill),
                    border: Border.all(color: d.border, width: 1),
                  ),
                  child: Text(
                    'Offline summary',
                    style: d.badge.copyWith(color: d.mutedForeground),
                  ),
                ),
              ],
              Text(
                msg.content,
                style: d.body.copyWith(
                  color: isUser ? d.primaryForeground : d.cardForeground,
                ),
                softWrap: true,
              ),
              if (!isUser && msg.referencedEvents.isNotEmpty) ...[
                SizedBox(height: d.gap),
                Wrap(
                  spacing: d.sm,
                  runSpacing: d.sm,
                  children: [
                    for (final eventRef in msg.referencedEvents)
                      AppPressable(
                        key: ValueKey<String>('ai-referenced-event-${eventRef.id}'),
                        semanticLabel: 'View ${eventRef.title}',
                        onPressed: () => _openEventDetail(eventRef),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: d.gap,
                            vertical: d.sm,
                          ),
                          decoration: BoxDecoration(
                            color: d.secondary,
                            borderRadius: BorderRadius.circular(d.radiusPill),
                            border: Border.all(color: d.border, width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.calendar,
                                size: 14,
                                weight: 300,
                                color: d.foreground,
                              ),
                              SizedBox(width: d.xs + 2),
                              Flexible(
                                child: Text(
                                  'View: ${eventRef.title}',
                                  style: d.supporting.copyWith(
                                    color: d.foreground,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  softWrap: true,
                                ),
                              ),
                              SizedBox(width: d.xs),
                              Icon(
                                LucideIcons.arrowUpRight,
                                size: 14,
                                weight: 300,
                                color: d.mutedForeground,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTypingIndicator(AppDesignTokens d) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Semantics(
        key: const ValueKey<String>('ai-chat-typing-indicator'),
        liveRegion: true,
        label: 'Attendify AI Assistant is thinking',
        child: Container(
          margin: EdgeInsets.only(bottom: d.gap),
          padding: EdgeInsets.symmetric(horizontal: d.md, vertical: d.gap),
          decoration: BoxDecoration(
            color: d.card,
            borderRadius: BorderRadius.circular(d.radiusCard),
            border: Border.all(color: d.border, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppSpinner.sm(
                color: d.foreground,
                semanticsLabel: 'Generating response',
              ),
              SizedBox(width: d.sm),
              Flexible(
                child: Text(
                  'Thinking…',
                  style: d.supporting.copyWith(
                    color: d.mutedForeground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildErrorBanner(AppDesignTokens d) {
    return Semantics(
      key: const ValueKey<String>('ai-chat-error-banner'),
      liveRegion: true,
      child: Container(
        margin: EdgeInsets.only(bottom: d.sm),
        padding: EdgeInsets.all(d.gap),
        decoration: BoxDecoration(
          color: d.dangerBackground,
          borderRadius: BorderRadius.circular(d.radiusCard),
          border: Border.all(
            color: d.destructive.withValues(alpha: 0.35),
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  LucideIcons.circleAlert,
                  size: 18,
                  weight: 300,
                  color: d.destructive,
                ),
                SizedBox(width: d.sm),
                Expanded(
                  child: Text(
                    _errorMessage!,
                    style: d.supporting.copyWith(
                      color: d.foreground,
                      fontWeight: FontWeight.w500,
                    ),
                    softWrap: true,
                  ),
                ),
              ],
            ),
            if (_lastFailedQuestion != null) ...[
              SizedBox(height: d.sm),
              Align(
                alignment: Alignment.centerRight,
                child: AppButton(
                  key: const ValueKey<String>('ai-chat-retry-button'),
                  label: 'Retry',
                  icon: LucideIcons.refreshCw,
                  variant: AppButtonVariant.outline,
                  pill: true,
                  onPressed: _isSending
                      ? null
                      : () => _sendQuestion(_lastFailedQuestion!, isRetry: true),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildUnavailableBanner(AppDesignTokens d) {
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey<String>('ai-chat-unavailable-banner'),
        margin: EdgeInsets.only(bottom: d.sm),
        padding: EdgeInsets.all(d.gap),
        decoration: BoxDecoration(
          color: d.card,
          borderRadius: BorderRadius.circular(d.radiusCard),
          border: Border.all(color: d.border, width: 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              LucideIcons.info,
              size: 18,
              weight: 300,
              color: d.mutedForeground,
            ),
            SizedBox(width: d.sm),
            Expanded(
              child: Text(
                'Attendify AI Assistant is currently disabled by your administrator. Event browsing, registration, and QR tools remain available.',
                style: d.supporting.copyWith(
                  color: d.foreground,
                  fontWeight: FontWeight.w500,
                ),
                softWrap: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.design;
    final messages = _messages;

    return AppPageScaffold(
      title: 'Attendify AI Assistant',
      maxWidth: 820,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: messages.isEmpty && !_isSending
                ? _buildEmptyState(context, d)
                : ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.only(bottom: d.sm),
                    itemCount: messages.length + (_isSending ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index == messages.length && _isSending) {
                        return _buildTypingIndicator(d);
                      }
                      return _buildMessageBubble(context, d, messages[index]);
                    },
                  ),
          ),
          if (!_assistantEnabled) _buildUnavailableBanner(d),
          if (_errorMessage != null) _buildErrorBanner(d),
          Container(
            padding: EdgeInsets.only(top: d.sm),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: d.border, width: 1)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey<String>('ai-chat-input'),
                    controller: _inputController,
                    enabled: _assistantEnabled && !_isSending,
                    minLines: 1,
                    maxLines: 3,
                    textInputAction: TextInputAction.send,
                    style: d.body,
                    decoration: InputDecoration(
                      hintText: _assistantEnabled
                          ? 'Ask about events, schedules, or capacity…'
                          : 'AI Assistant is currently unavailable.',
                    ),
                    onSubmitted: (val) => _sendQuestion(val),
                  ),
                ),
                SizedBox(width: d.sm),
                SizedBox(
                  height: d.minimumTarget,
                  width: d.minimumTarget,
                  child: AppPressable(
                    key: const ValueKey<String>('ai-chat-send-button'),
                    semanticLabel: 'Send message',
                    onPressed: (_assistantEnabled && !_isSending)
                        ? () => _sendQuestion(_inputController.text)
                        : null,
                    child: Container(
                      width: d.minimumTarget,
                      height: d.minimumTarget,
                      decoration: BoxDecoration(
                        color: (_assistantEnabled && !_isSending)
                            ? d.primary
                            : d.muted,
                        borderRadius: BorderRadius.circular(d.radiusControl),
                        border: Border.all(color: d.border, width: 1),
                      ),
                      child: Center(
                        child: Icon(
                          LucideIcons.send,
                          size: 18,
                          weight: 300,
                          color: (_assistantEnabled && !_isSending)
                              ? d.primaryForeground
                              : d.mutedForeground,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
