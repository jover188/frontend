import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_event_attendance/core/constants/api_constants.dart';
import 'package:school_event_attendance/core/network/api_client.dart';
import 'package:school_event_attendance/core/services/push_notification_service.dart';
import 'package:school_event_attendance/core/services/realtime_notification_service.dart';
import 'package:school_event_attendance/core/utils/notification_sound_helper.dart';
import 'package:school_event_attendance/screens/admin/admin_dashboard_screen.dart';
import 'package:school_event_attendance/screens/common/calendar_screen.dart';
import 'package:school_event_attendance/screens/common/notifications_screen.dart';
import 'package:school_event_attendance/screens/management/management_dashboard_screen.dart';
import 'package:school_event_attendance/screens/organizer/organizer_dashboard_screen.dart';
import 'package:school_event_attendance/screens/student/student_dashboard_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/app_test_host.dart';

void main() {
  const MethodChannel notificationChannel =
      MethodChannel('com.school.attendify/notifications');

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_bearer_token': 'token_user_a',
      'auth_user_id': 10,
      'auth_user_role': 'student',
    });
    NotificationSoundHelper.resetPlayedIds();
    PushNotificationService().resetStateForTesting();
    RealtimeNotificationService().resetState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationChannel, (call) async => null);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notificationChannel, null);
    ApiClient.mockHandler = null;
    PushNotificationService().resetStateForTesting();
    RealtimeNotificationService().stop();
    await ApiClient().clearToken();
  });

  bool badgeIsVisible(WidgetTester tester, String badgeKey) {
    final badge = tester.widget<Badge>(find.byKey(ValueKey(badgeKey)));
    return badge.isLabelVisible;
  }

  group('Notification Badge Regression Tests', () {
    testWidgets('Student dashboard badge disappears when live unread count drops to 0 even if stats had 2',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.reset);

      var backendUnread = 2;
      List<Map<String, dynamic>> backendItems = [
        {
          'id': 1,
          'title': 'Notice 1',
          'message': 'First',
          'notification_type': 'admin_announcement',
          'is_read': false,
        },
        {
          'id': 2,
          'title': 'Notice 2',
          'message': 'Second',
          'notification_type': 'admin_announcement',
          'is_read': false,
        },
      ];

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'GET' && endpoint == ApiConstants.events) {
          return ApiResponse(success: true, statusCode: 200, data: []);
        }
        if (method == 'GET' && endpoint == ApiConstants.studentDashboard) {
          return ApiResponse(
            success: true,
            statusCode: 200,
            data: {
              'stats': {
                'total_registered_events': 0,
                'total_attended_events': 0,
                'waiting_list_count': 0,
                'unread_notifications': backendUnread,
              },
            },
          );
        }
        if (method == 'GET' && endpoint.startsWith(ApiConstants.notifications)) {
          return ApiResponse(
            success: true,
            statusCode: 200,
            data: backendItems,
            rawBody: {
              'success': true,
              'data': backendItems,
              'unread_count': backendUnread,
              'latest_id': backendItems.isEmpty ? 0 : 2,
            },
          );
        }
        if (method == 'POST' && endpoint == ApiConstants.markAllNotificationsRead) {
          backendUnread = 0;
          backendItems = backendItems
              .map((n) => {...n, 'is_read': true})
              .toList();
          return ApiResponse(
            success: true,
            statusCode: 200,
            rawBody: {
              'success': true,
              'unread_count': 0,
              'latest_id': 2,
            },
          );
        }
        return ApiResponse(success: true, statusCode: 200, data: []);
      };

      await tester.pumpWidget(
        const AppTestHost(child: StudentDashboardScreen()),
      );
      await tester.pumpAndSettle();

      // Initially 2 unread notifications
      expect(badgeIsVisible(tester, 'student-notifications-badge'), isTrue);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('student-notifications-badge')),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );

      // Simulate notifications being cleared/purged or read via NotificationsScreen while _stats temporarily held 2
      backendUnread = 0;
      backendItems = [];
      RealtimeNotificationService().updateUnreadCount(0);
      await tester.pumpAndSettle();

      // Badge MUST hide immediately instead of falling back to stale stats 2
      expect(badgeIsVisible(tester, 'student-notifications-badge'), isFalse);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('student-notifications-badge')),
          matching: find.text('2'),
        ),
        findsNothing,
      );
    });

    testWidgets('Empty NotificationsScreen resets stale badge count 2 back to 0',
        (tester) async {
      RealtimeNotificationService().resetState(
        lastKnownId: 10,
        initialUnreadCount: 2,
        isInitialSeeded: true,
      );

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'GET' && endpoint == ApiConstants.notifications) {
          return ApiResponse(
            success: true,
            statusCode: 200,
            data: [],
            rawBody: {
              'success': true,
              'data': [],
              'unread_count': 0,
              'latest_id': 0,
            },
          );
        }
        return ApiResponse(success: false, statusCode: 404);
      };

      await tester.pumpWidget(
        const AppTestHost(child: NotificationsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('No notifications yet'), findsOneWidget);
      expect(find.text('0 UNREAD'), findsOneWidget);
      expect(RealtimeNotificationService().unreadCount.value, 0);
    });

    testWidgets('Opening NotificationsScreen and marking notifications read updates badge 2 -> 1 -> 0',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.reset);

      var backendItems = [
        {
          'id': 11,
          'title': 'First Notification',
          'message': 'Message 1',
          'notification_type': 'admin_announcement',
          'is_read': false,
        },
        {
          'id': 12,
          'title': 'Second Notification',
          'message': 'Message 2',
          'notification_type': 'attendance_recorded',
          'is_read': false,
        },
      ];
      var serverUnread = 2;

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'GET' && endpoint.startsWith(ApiConstants.notifications)) {
          return ApiResponse(
            success: true,
            statusCode: 200,
            data: backendItems,
            rawBody: {
              'success': true,
              'data': backendItems,
              'unread_count': serverUnread,
              'latest_id': 12,
            },
          );
        }
        if (method == 'PATCH' && endpoint == ApiConstants.markNotificationRead(11)) {
          serverUnread = 1;
          backendItems[0] = {...backendItems[0], 'is_read': true};
          return ApiResponse(
            success: true,
            statusCode: 200,
            rawBody: {'success': true, 'unread_count': 1, 'latest_id': 12},
          );
        }
        if (method == 'POST' && endpoint == ApiConstants.markAllNotificationsRead) {
          serverUnread = 0;
          backendItems = backendItems.map((e) => {...e, 'is_read': true}).toList();
          return ApiResponse(
            success: true,
            statusCode: 200,
            rawBody: {'success': true, 'unread_count': 0, 'latest_id': 12},
          );
        }
        return ApiResponse(success: true, statusCode: 200, data: []);
      };

      RealtimeNotificationService().resetState(
        lastKnownId: 12,
        initialUnreadCount: 2,
        isInitialSeeded: true,
      );

      await tester.pumpWidget(
        const AppTestHost(child: NotificationsScreen()),
      );
      await tester.pumpAndSettle();

      expect(RealtimeNotificationService().unreadCount.value, 2);
      expect(find.text('2 UNREAD'), findsOneWidget);

      await tester.tap(find.text('First Notification'));
      await tester.pumpAndSettle();

      expect(RealtimeNotificationService().unreadCount.value, 1);
      expect(find.text('1 UNREAD'), findsOneWidget);

      await tester.tap(find.text('Mark All Read'));
      await tester.pumpAndSettle();

      expect(RealtimeNotificationService().unreadCount.value, 0);
      expect(find.text('0 UNREAD'), findsOneWidget);
    });

    testWidgets('All four role dashboards and CalendarScreen hide badge when 0 notifications',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 900);
      addTearDown(tester.view.reset);

      RealtimeNotificationService().resetState(
        lastKnownId: 0,
        initialUnreadCount: 0,
        isInitialSeeded: true,
      );

      // Student
      await tester.pumpWidget(
        const AppTestHost(
          child: StudentDashboardScreen(
            initialEvents: [],
            initialStats: {'unread_notifications': 0},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(badgeIsVisible(tester, 'student-notifications-badge'), isFalse);

      // Organizer
      await tester.pumpWidget(
        const AppTestHost(
          child: OrganizerDashboardScreen(
            initialEvents: [],
            initialSummary: {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(badgeIsVisible(tester, 'organizer-notifications-badge'), isFalse);

      // Admin
      await tester.pumpWidget(
        const AppTestHost(
          child: AdminDashboardScreen(
            initialCounts: {},
            initialUsersByRole: {},
            initialEventsByStatus: {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(badgeIsVisible(tester, 'admin-notifications-badge'), isFalse);

      // Management
      await tester.pumpWidget(
        const AppTestHost(
          child: ManagementDashboardScreen(
            initialMetrics: {},
            initialStatusBreakdown: {},
            initialRecentEvents: [],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(badgeIsVisible(tester, 'management-notifications-badge'), isFalse);

      // Calendar standalone
      await tester.pumpWidget(
        const AppTestHost(
          child: CalendarScreen(
            initialEvents: [],
            initialUnreadNotifications: 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-notifications-badge')),
        findsNothing,
      );
    });

    test('Switching accounts clears previous unread count and ignores stale in-flight poll responses',
        () async {
      final service = RealtimeNotificationService();
      service.resetState(
        lastKnownId: 20,
        initialUnreadCount: 2,
        isInitialSeeded: true,
      );

      final stalePollStarted = Completer<void>();
      final stalePollCompleter = Completer<ApiResponse>();
      var callCount = 0;

      ApiClient.mockHandler = (method, endpoint, body) async {
        callCount++;
        if (callCount == 1) {
          // Account A in-flight poll hangs while user logs out / switches account
          if (!stalePollStarted.isCompleted) stalePollStarted.complete();
          return stalePollCompleter.future;
        }
        // Account B initial sync has 0 notifications
        return ApiResponse(
          success: true,
          statusCode: 200,
          data: [],
          rawBody: {'success': true, 'data': [], 'unread_count': 0, 'latest_id': 0},
        );
      };

      // Start poll for Account A and wait until its HTTP request is actively in-flight
      final pollFuture = service.syncNotifications();
      await stalePollStarted.future;

      // Clear session (logout) -> must clear notification state immediately
      await ApiClient().clearSession();
      expect(service.unreadCount.value, 0);

      // Account B logs in without explicit stop() call
      await ApiClient().saveToken('token_user_b', 'organizer', 99);
      await service.syncNotifications(isInitial: true);
      expect(service.unreadCount.value, 0);

      // Account A's stale HTTP response finally returns unread_count = 2 -> MUST BE IGNORED
      stalePollCompleter.complete(
        ApiResponse(
          success: true,
          statusCode: 200,
          data: [],
          rawBody: {'success': true, 'unread_count': 2, 'latest_id': 20},
        ),
      );
      await pollFuture;

      expect(service.unreadCount.value, 0);
    });

    test('In-flight sync does not overwrite local markAllRead 0 back to stale 2',
        () async {
      final service = RealtimeNotificationService();
      service.resetState(
        lastKnownId: 10,
        initialUnreadCount: 2,
        isInitialSeeded: true,
      );

      final inFlightPoll = Completer<ApiResponse>();
      ApiClient.mockHandler = (method, endpoint, body) => inFlightPoll.future;

      final pollFuture = service.syncNotifications();

      // User marks all notifications read before the in-flight poll finishes
      service.updateUnreadCount(0);
      expect(service.unreadCount.value, 0);

      // Older poll returns snapshot unread_count = 2
      inFlightPoll.complete(
        ApiResponse(
          success: true,
          statusCode: 200,
          data: [],
          rawBody: {'success': true, 'unread_count': 2, 'latest_id': 10},
        ),
      );
      await pollFuture;

      expect(service.unreadCount.value, 0);
    });

    test('FCM foreground notification arrival triggers immediate sync without duplicates',
        () async {
      final service = RealtimeNotificationService();
      service.resetState(
        lastKnownId: 50,
        initialUnreadCount: 0,
        isInitialSeeded: true,
      );

      final firstPollCompleter = Completer<ApiResponse>();
      var callCount = 0;

      ApiClient.mockHandler = (method, endpoint, body) async {
        callCount++;
        if (callCount == 1) {
          return firstPollCompleter.future;
        }
        return ApiResponse(
          success: true,
          statusCode: 200,
          data: [
            {
              'id': 51,
              'title': 'Push Notice',
              'message': 'Arrived via FCM',
              'notification_type': 'attendance_recorded',
              'is_read': false,
            },
          ],
          rawBody: {'success': true, 'unread_count': 1, 'latest_id': 51},
        );
      };

      final received = <int>[];
      final sub = service.onNotificationReceived.listen((n) {
        received.add((n['id'] as num).toInt());
      });

      // Start an in-flight sync
      final poll1 = service.syncNotifications();

      // FCM foreground message arrives during in-flight sync
      const msg = RemoteMessage(
        messageId: 'm_51',
        data: {
          'notification_id': '51',
          'notification_type': 'attendance_recorded',
        },
      );
      PushNotificationService().handleForegroundMessageForTesting(msg);

      // Finish initial poll (returns empty before notification #51 committed)
      firstPollCompleter.complete(
        ApiResponse(
          success: true,
          statusCode: 200,
          data: [],
          rawBody: {'success': true, 'unread_count': 0, 'latest_id': 50},
        ),
      );
      await poll1;
      await Future<void>.delayed(Duration.zero);

      expect(service.unreadCount.value, 1);
      expect(received, [51]);

      // Subsequent sync must not duplicate #51 or inflate unread count
      await service.syncNotifications();
      await Future<void>.delayed(Duration.zero);
      expect(received, [51]);
      expect(service.unreadCount.value, 1);

      await sub.cancel();
    });
  });
}
