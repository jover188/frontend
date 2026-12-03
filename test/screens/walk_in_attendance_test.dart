import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_event_attendance/core/constants/api_constants.dart';
import 'package:school_event_attendance/core/network/api_client.dart';
import 'package:school_event_attendance/screens/organizer/live_attendance_screen.dart';
import '../support/app_test_host.dart';

void main() {
  setUp(AppTestHost.ensureStorageMocked);
  tearDown(() => ApiClient.mockHandler = null);

  final sampleRegistrations = <Map<String, dynamic>>[
    {
      'id': 999, // registration PK intentionally differs from student PK (7)
      'event_id': 42,
      'student_id': 7,
      'status': 'registered',
      'student': {
        'id': 7,
        'user_id': 88, // user PK intentionally differs from student PK (7)
        'student_id_number': '20260042',
        'full_name': 'Elena Reyes',
        'course': 'BS Information Technology',
        'year_level': '3rd Year',
        'section': 'A',
      },
    },
    {
      'id': 1000,
      'event_id': 42,
      'student_id': 12,
      'status': 'cancelled',
      'student': {
        'id': 12,
        'user_id': 95,
        'student_id_number': '20260099',
        'full_name': 'Cancelled Student',
      },
    },
  ];

  testWidgets(
      'Mark Attendance dialog lists non-cancelled registered students and submits internal student_id',
      (tester) async {
    String? postedEndpoint;
    Map<String, dynamic>? postedBody;

    ApiClient.mockHandler = (method, endpoint, body) async {
      if (method == 'GET' && endpoint == ApiConstants.eventRegistrations(42)) {
        return ApiResponse(
          success: true,
          statusCode: 200,
          data: sampleRegistrations,
        );
      }
      if (method == 'POST' && endpoint == ApiConstants.markAttendance(42)) {
        postedEndpoint = endpoint;
        postedBody = Map<String, dynamic>.from(body as Map);
        return ApiResponse(
          success: true,
          statusCode: 200,
          message: 'Attendance manually marked as walk_in for Elena Reyes.',
          data: {'attendance_id': 501, 'status': 'walk_in'},
        );
      }
      if (method == 'GET' && endpoint == ApiConstants.eventAttendance(42)) {
        return ApiResponse(success: true, statusCode: 200, data: []);
      }
      return ApiResponse(success: true, statusCode: 200, data: []);
    };

    await tester.pumpWidget(
      const AppTestHost(
        child: LiveAttendanceScreen(
          eventId: 42,
          eventTitle: 'Tech Expo',
          canCorrect: true,
          initialAttendances: [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open Mark Attendance dialog
    await tester.tap(find.byKey(const ValueKey('mark-student-attendance-fab')));
    await tester.pumpAndSettle();

    // Dropdown appears and excludes cancelled registration
    final studentDropdown =
        find.byKey(const ValueKey('mark-registered-student-dropdown'));
    expect(studentDropdown, findsOneWidget);
    await tester.tap(studentDropdown);
    await tester.pumpAndSettle();

    expect(find.text('Elena Reyes (20260042)').last, findsOneWidget);
    expect(find.textContaining('Cancelled Student'), findsNothing);

    await tester.tap(find.text('Elena Reyes (20260042)').last);
    await tester.pumpAndSettle();

    // Select Walk-in status
    await tester.tap(find.byKey(const ValueKey('mark-status-dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('WALK IN').last);
    await tester.pumpAndSettle();

    // Enter mandatory reason
    await tester.enterText(
      find.byKey(const ValueKey('mark-reason-field')),
      'Verified registered student at front desk.',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Mark Attendance'));
    await tester.pumpAndSettle();

    // Must submit student profile PK (7), NOT registration ID (999) or user ID (88)
    expect(postedEndpoint, '/events/42/attendance/mark');
    expect(postedBody, isNotNull);
    expect(postedBody!['student_id'], equals(7));
    expect(postedBody!['status'], equals('walk_in'));
    expect(
      postedBody!['reason'],
      equals('Verified registered student at front desk.'),
    );
  });

  testWidgets(
      'typing visible student_id_number resolves to matching student profile ID',
      (tester) async {
    Map<String, dynamic>? postedBody;

    ApiClient.mockHandler = (method, endpoint, body) async {
      if (method == 'POST' && endpoint == ApiConstants.markAttendance(42)) {
        postedBody = Map<String, dynamic>.from(body as Map);
        return ApiResponse(
          success: true,
          statusCode: 200,
          message: 'Marked present.',
          data: {'attendance_id': 502, 'status': 'present'},
        );
      }
      return ApiResponse(success: true, statusCode: 200, data: []);
    };

    await tester.pumpWidget(
      AppTestHost(
        child: LiveAttendanceScreen(
          eventId: 42,
          eventTitle: 'Tech Expo',
          canCorrect: true,
          initialAttendances: const [],
          initialRegistrations: sampleRegistrations,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('mark-student-attendance-fab')));
    await tester.pumpAndSettle();

    // Organizer types the student's visible school ID number (20260042)
    await tester.enterText(
      find.byKey(const ValueKey('mark-student-id-field')),
      '20260042',
    );
    await tester.enterText(
      find.byKey(const ValueKey('mark-reason-field')),
      'Checked in manually by student number.',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Mark Attendance'));
    await tester.pumpAndSettle();

    expect(postedBody, isNotNull);
    expect(postedBody!['student_id'], equals(7));
    expect(postedBody!['status'], equals('present'));
  });

  testWidgets(
      'backend validation error for invalid student ID displays cleanly in toast',
      (tester) async {
    ApiClient.mockHandler = (method, endpoint, body) async {
      if (method == 'POST' && endpoint == ApiConstants.markAttendance(42)) {
        return ApiResponse(
          success: false,
          statusCode: 422,
          message: 'The selected student id is invalid.',
          errors: {
            'student_id': ['The selected student id is invalid.'],
          },
        );
      }
      return ApiResponse(success: true, statusCode: 200, data: []);
    };

    await tester.pumpWidget(
      const AppTestHost(
        child: LiveAttendanceScreen(
          eventId: 42,
          eventTitle: 'Tech Expo',
          canCorrect: true,
          initialAttendances: [],
          initialRegistrations: [],
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('mark-student-attendance-fab')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('mark-student-id-field')),
      '999999',
    );
    await tester.enterText(
      find.byKey(const ValueKey('mark-reason-field')),
      'Testing invalid ID error display.',
    );
    await tester.pump();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Mark Attendance'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('The selected student id is invalid.'), findsOneWidget);
  });
}
