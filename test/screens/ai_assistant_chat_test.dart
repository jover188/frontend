import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_event_attendance/core/constants/api_constants.dart';
import 'package:school_event_attendance/core/network/api_client.dart';
import 'package:school_event_attendance/models/ai_chat_message.dart';
import 'package:school_event_attendance/models/event_model.dart';
import 'package:school_event_attendance/screens/common/ai_assistant_chat_screen.dart';
import 'package:school_event_attendance/screens/student/event_detail_screen.dart';
import 'package:school_event_attendance/screens/student/student_dashboard_screen.dart';
import '../support/app_test_host.dart';

void main() {
  tearDown(() async {
    ApiClient.mockHandler = null;
    AiAssistantSessionStore.instance.clear();
  });

  group('AiAssistantChatScreen', () {
    testWidgets(
      'shows empty state and suggested chips, displays typing indicator on send, then renders monochrome bubbles and persists session history',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final askCompleter = Completer<ApiResponse>();
        final askPayloads = <Map<String, dynamic>>[];

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.assistantSuggestions) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: [
                'What events can I join?',
                'What are the upcoming events this week?',
              ],
            );
          }
          if (method == 'POST' && endpoint == ApiConstants.assistantAsk) {
            askPayloads.add(Map<String, dynamic>.from(body as Map));
            if (askPayloads.length == 1) {
              return askCompleter.future;
            }
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: {
                'answer': 'You have 2 upcoming events this week.',
                'source': 'fallback',
                'referenced_events': const [],
              },
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: const {});
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: AiAssistantChatScreen(role: 'student'),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Attendify AI Assistant'), findsOneWidget);
        expect(find.text('What events can I join?'), findsOneWidget);
        expect(
          find.text('What are the upcoming events this week?'),
          findsOneWidget,
        );

        await tester.tap(find.text('What events can I join?'));
        await tester.pump();

        // In-flight request shows user bubble and live typing indicator.
        expect(find.text('What events can I join?'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('ai-chat-typing-indicator')),
          findsOneWidget,
        );
        expect(askPayloads, hasLength(1));
        expect(askPayloads.first['question'], 'What events can I join?');
        expect(askPayloads.first['history'], isEmpty);

        askCompleter.complete(
          ApiResponse(
            success: true,
            statusCode: 200,
            data: {
              'answer':
                  'You can join Campus Tech Expo 2026 and Cybersecurity Summit.',
              'source': 'llm',
              'referenced_events': const [],
            },
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('ai-chat-typing-indicator')),
          findsNothing,
        );
        expect(
          find.text(
            'You can join Campus Tech Expo 2026 and Cybersecurity Summit.',
          ),
          findsOneWidget,
        );
        expect(find.text('Offline summary'), findsNothing);

        // Send follow-up question via text field and verify fallback badge + history.
        await tester.enterText(
          find.byKey(const ValueKey('ai-chat-input')),
          'Any events this week?',
        );
        await tester.tap(find.byKey(const ValueKey('ai-chat-send-button')));
        await tester.pumpAndSettle();

        expect(askPayloads, hasLength(2));
        expect(askPayloads[1]['question'], 'Any events this week?');
        expect(askPayloads[1]['history'], hasLength(2));
        expect(
          find.text('You have 2 upcoming events this week.'),
          findsOneWidget,
        );
        expect(find.text('Offline summary'), findsOneWidget);

        // Verify session store retained the 4 messages and clears on clearSession.
        expect(
          AiAssistantSessionStore.instance.messagesFor('student'),
          hasLength(4),
        );
        await ApiClient().clearSession();
        expect(
          AiAssistantSessionStore.instance.messagesFor('student'),
          isEmpty,
        );
      },
    );

    testWidgets(
      'renders referenced event chip on assistant bubble and navigates to EventDetailScreen',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.assistantSuggestions) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: const ['What events can I join?'],
            );
          }
          if (method == 'POST' && endpoint == ApiConstants.assistantAsk) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: {
                'answer':
                    'Campus Tech Expo 2026 still has 25 open slots available.',
                'source': 'llm',
                'referenced_events': const [
                  {
                    'id': 42,
                    'title': 'Campus Tech Expo 2026',
                    'event_date': '2026-11-20',
                    'venue': 'Main Auditorium',
                    'status': 'published',
                  },
                ],
              },
            );
          }
          if (method == 'GET' && endpoint == ApiConstants.eventDetail(42)) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: {
                'id': 42,
                'title': 'Campus Tech Expo 2026',
                'description': 'Annual university technology showcase.',
                'venue': 'Main Auditorium',
                'event_date': '2026-11-20',
                'start_time': '09:00:00',
                'end_time': '16:00:00',
                'max_participants': 150,
                'remaining_slots': 25,
                'current_registered_count': 125,
                'late_grace_period_minutes': 15,
                'walk_in_allowed': true,
                'status': 'published',
              },
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: const {});
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: AiAssistantChatScreen(role: 'student'),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('What events can I join?'));
        await tester.pumpAndSettle();

        final eventChip = find.byKey(const ValueKey('ai-referenced-event-42'));
        expect(eventChip, findsOneWidget);
        expect(find.text('View: Campus Tech Expo 2026'), findsOneWidget);

        await tester.tap(eventChip);
        await tester.pumpAndSettle();

        expect(find.byType(EventDetailScreen), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(EventDetailScreen),
            matching: find.text('Campus Tech Expo 2026'),
          ),
          findsWidgets,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'displays sanitized error banner on failure/timeout and Retry re-sends last question cleanly without duplicate user bubble',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var attempts = 0;
        final sentQuestions = <String>[];

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.assistantSuggestions) {
            return ApiResponse(
              success: false,
              statusCode: 500,
              message: 'PDOException SQLSTATE[HY000]',
            );
          }
          if (method == 'POST' && endpoint == ApiConstants.assistantAsk) {
            attempts++;
            final payload = Map<String, dynamic>.from(body as Map);
            sentQuestions.add(payload['question']?.toString() ?? '');
            if (attempts == 1) {
              return ApiResponse(
                success: false,
                statusCode: 0,
                message:
                    'Network error: TimeoutException after 0:00:25.000000: Future not completed',
              );
            }
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: {
                'answer': 'Recovered answer after retry.',
                'source': 'llm',
                'referenced_events': const [],
              },
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: const {});
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: AiAssistantChatScreen(role: 'student'),
          ),
        );
        await tester.pumpAndSettle();

        // Falls back to default student suggestions silently when suggestions endpoint fails.
        expect(find.text('What events can I join?'), findsOneWidget);

        await tester.tap(find.text('What events can I join?'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('ai-chat-error-banner')),
          findsOneWidget,
        );
        expect(find.textContaining('TimeoutException'), findsNothing);
        expect(find.textContaining('PDOException'), findsNothing);
        expect(
          find.byKey(const ValueKey('ai-chat-retry-button')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('ai-chat-retry-button')));
        await tester.pumpAndSettle();

        expect(attempts, 2);
        expect(sentQuestions, [
          'What events can I join?',
          'What events can I join?',
        ]);
        expect(find.byKey(const ValueKey('ai-chat-error-banner')), findsNothing);
        expect(find.text('Recovered answer after retry.'), findsOneWidget);
        // User bubble should appear only once (not duplicated on retry).
        expect(find.text('What events can I join?'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'AiAssistantChatScreen and StudentDashboardScreen AI FAB have zero overflows at 320x568 (2x text) and 1440x900',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.assistantSuggestions) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: const [
                'What events can I join?',
                'What are the upcoming events this week?',
              ],
            );
          }
          if (method == 'POST' && endpoint == ApiConstants.assistantAsk) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: {
                'answer':
                    'Long enough response to verify wrapping cleanly across compact viewports and large text scale.',
                'source': 'fallback',
                'referenced_events': const [
                  {
                    'id': 77,
                    'title':
                        'Annual Interdisciplinary Research & Innovation Symposium',
                    'status': 'published',
                  },
                ],
              },
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: const {});
        };

        final sampleEvents = [
          EventModel(
            id: 77,
            title: 'Annual Interdisciplinary Research & Innovation Symposium',
            description: 'Campus-wide symposium.',
            venue: 'Main Auditorium',
            eventDate: '2026-11-25',
            startTime: '09:00:00',
            endTime: '17:00:00',
            maxParticipants: 200,
            remainingSlots: 50,
            currentRegisteredCount: 150,
            lateGracePeriodMinutes: 15,
            walkInAllowed: true,
            status: 'published',
          ),
        ];

        // 1. StudentDashboardScreen at 320x568 with 2x text scale
        tester.view.physicalSize = const Size(320, 568);
        await tester.pumpWidget(
          AppTestHost(
            key: UniqueKey(),
            child: MediaQuery(
              data: const MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(2),
              ),
              child: StudentDashboardScreen(
                initialEvents: sampleEvents,
                initialStats: const {
                  'total_registered_events': 1,
                  'total_attended_events': 2,
                  'waiting_list_count': 0,
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final fabFinder = find.byKey(const ValueKey('ai-assistant-fab'));
        expect(fabFinder, findsOneWidget);
        final compactFabSize = tester.getSize(fabFinder);
        expect(compactFabSize.width, greaterThanOrEqualTo(48));
        expect(compactFabSize.height, greaterThanOrEqualTo(48));
        // Compact icon-only when <360px or textScaler >= 1.5
        expect(find.text('Ask AI'), findsNothing);
        expect(tester.takeException(), isNull);

        // Tap FAB on compact screen -> opens AiAssistantChatScreen
        await tester.tap(fabFinder);
        await tester.pumpAndSettle();
        expect(find.byType(AiAssistantChatScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 2. AiAssistantChatScreen directly at 320x568 with 2x text scale
        await tester.pumpWidget(
          AppTestHost(
            key: UniqueKey(),
            child: const MediaQuery(
              data: MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(2),
              ),
              child: AiAssistantChatScreen(role: 'student'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final chipFinder = find.text('What events can I join?');
        await tester.ensureVisible(chipFinder);
        await tester.pumpAndSettle();
        await tester.tap(chipFinder);
        await tester.pumpAndSettle();
        expect(find.text('Offline summary'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 3. StudentDashboardScreen at 1440x900 (shows labeled 'Ask AI' pill)
        AiAssistantSessionStore.instance.clear();
        tester.view.physicalSize = const Size(1440, 900);
        await tester.pumpWidget(
          AppTestHost(
            key: UniqueKey(),
            child: MediaQuery(
              data: const MediaQueryData(size: Size(1440, 900)),
              child: StudentDashboardScreen(
                initialEvents: sampleEvents,
                initialStats: const {
                  'total_registered_events': 1,
                  'total_attended_events': 2,
                  'waiting_list_count': 0,
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(fabFinder, findsOneWidget);
        final wideFabSize = tester.getSize(fabFinder);
        expect(wideFabSize.width, greaterThanOrEqualTo(48));
        expect(wideFabSize.height, greaterThanOrEqualTo(48));
        expect(find.text('Ask AI'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await tester.tap(fabFinder);
        await tester.pumpAndSettle();
        expect(find.byType(AiAssistantChatScreen), findsOneWidget);
        expect(tester.takeException(), isNull);

        // 4. AiAssistantChatScreen at 1440x900
        await tester.pumpWidget(
          AppTestHost(
            key: UniqueKey(),
            child: const MediaQuery(
              data: MediaQueryData(size: Size(1440, 900)),
              child: AiAssistantChatScreen(role: 'student'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'shows unavailable notice and disables chat input when suggestions returns enabled: false',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        var askCalled = false;
        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.assistantSuggestions) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: const {
                'enabled': false,
                'role': 'student',
                'suggestions': [],
              },
            );
          }
          if (method == 'POST' && endpoint == ApiConstants.assistantAsk) {
            askCalled = true;
          }
          return ApiResponse(success: true, statusCode: 200, data: const {});
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: AiAssistantChatScreen(role: 'student'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('ai-chat-unavailable-banner')),
          findsOneWidget,
        );
        final textField = tester.widget<TextField>(
          find.byKey(const ValueKey('ai-chat-input')),
        );
        expect(textField.enabled, isFalse);

        await tester.tap(find.byKey(const ValueKey('ai-chat-send-button')));
        await tester.pumpAndSettle();
        expect(askCalled, isFalse);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'caps history to 10 chronological messages of <=1000 chars for Send and Retry while rendering long assistant replies without overflow',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final veryLongReply =
            'LONG_START ${List<String>.filled(220, 'Attendance policy details.').join(' ')} LONG_END';
        expect(veryLongReply.length, greaterThan(2000));

        // Seed 12 prior messages (oldest 2 should be dropped cleanly).
        for (var i = 1; i <= 12; i++) {
          final isUser = i.isOdd;
          AiAssistantSessionStore.instance.addMessage(
            'student',
            AiChatMessage(
              id: 'seed-$i',
              role: isUser ? 'user' : 'assistant',
              content: i == 4 ? veryLongReply : 'Seed message #$i',
              timestamp: DateTime(2026, 12, 4, 1, i),
            ),
          );
        }

        final capturedPayloads = <Map<String, dynamic>>[];
        var attempts = 0;

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.assistantSuggestions) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: const {
                'enabled': true,
                'role': 'student',
                'suggestions': ['What events can I join?'],
              },
            );
          }
          if (method == 'POST' && endpoint == ApiConstants.assistantAsk) {
            attempts++;
            capturedPayloads.add(Map<String, dynamic>.from(body as Map));
            if (attempts == 1) {
              return ApiResponse(
                success: false,
                statusCode: 503,
                message: 'Temporary error, please retry.',
              );
            }
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: {
                'answer': 'Follow-up succeeded after retry.',
                'source': 'gemini',
                'referenced_events': const [],
              },
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: const {});
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: MediaQuery(
              data: MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(2),
              ),
              child: AiAssistantChatScreen(role: 'student'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.enterText(
          find.byKey(const ValueKey('ai-chat-input')),
          'Newest follow-up question',
        );
        await tester.tap(find.byKey(const ValueKey('ai-chat-send-button')));
        await tester.pumpAndSettle();

        expect(attempts, 1);
        await tester.tap(find.byKey(const ValueKey('ai-chat-retry-button')));
        await tester.pumpAndSettle();
        expect(attempts, 2);
        expect(find.text('Follow-up succeeded after retry.'), findsOneWidget);
        expect(tester.takeException(), isNull);

        for (final payload in capturedPayloads) {
          expect(payload['question'], 'Newest follow-up question');
          final history = List<Map<String, dynamic>>.from(
            (payload['history'] as List)
                .map((e) => Map<String, dynamic>.from(e as Map)),
          );
          expect(history, hasLength(10));
          expect(history.first['content'], 'Seed message #3');
          expect(history.last['content'], 'Seed message #12');
          for (final item in history) {
            final content = item['content']?.toString() ?? '';
            expect(content.length, lessThanOrEqualTo(1000));
            expect(content.trim().isNotEmpty, isTrue);
          }
        }
      },
    );
  });
}
