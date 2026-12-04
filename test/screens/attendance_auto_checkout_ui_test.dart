import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:school_event_attendance/core/constants/api_constants.dart';
import 'package:school_event_attendance/core/network/api_client.dart';
import 'package:school_event_attendance/core/theme/app_theme.dart';
import 'package:school_event_attendance/core/widgets/status_badge.dart';
import 'package:school_event_attendance/models/event_model.dart';
import 'package:school_event_attendance/screens/common/reports_screen.dart';
import 'package:school_event_attendance/screens/organizer/live_attendance_screen.dart';
import 'package:school_event_attendance/screens/student/my_attendance_history_screen.dart';
import '../support/app_test_host.dart';

void main() {
  setUp(AppTestHost.ensureStorageMocked);
  tearDown(() => ApiClient.mockHandler = null);

  group('StatusBadge & AppDesignTokens attendance checkout states', () {
    testWidgets(
      'supports auto_checked_out, checked_out, checked_in, never_checked_in, and not_checked_in with distinct colors and icons',
      (tester) async {
        await tester.pumpWidget(
          const AppTestHost(
            child: Scaffold(
              body: Column(
                children: [
                  StatusBadge(status: 'auto_checked_out', label: 'AUTO CHECK-OUT'),
                  StatusBadge(status: 'checked_out'),
                  StatusBadge(status: 'checked_in'),
                  StatusBadge(status: 'never_checked_in'),
                  StatusBadge(status: 'not_checked_in'),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('AUTO CHECK-OUT'), findsOneWidget);
        expect(find.text('CHECKED OUT'), findsOneWidget);
        expect(find.text('CHECKED IN'), findsOneWidget);
        expect(find.text('NEVER CHECKED IN'), findsOneWidget);
        expect(find.text('NOT CHECKED IN'), findsOneWidget);

        expect(find.byIcon(LucideIcons.clock), findsOneWidget);
        expect(find.byIcon(LucideIcons.checkCheck), findsOneWidget);
        expect(find.byIcon(LucideIcons.circleCheck), findsOneWidget);
        expect(find.byIcon(LucideIcons.circleX), findsNWidgets(2));

        const light = AppDesignTokens.light;
        expect(light.statusColor('auto_checked_out'), equals(light.warning));
        expect(
          light.statusBackgroundColor('auto_checked_out'),
          equals(light.warningBackground),
        );
        expect(light.statusColor('checked_out'), equals(light.primary));
        expect(light.statusColor('checked_in'), equals(light.success));
        expect(light.statusColor('never_checked_in'), equals(light.destructive));
        expect(light.statusColor('not_checked_in'), equals(light.destructive));
      },
    );
  });

  group('MyAttendanceHistoryScreen auto-checkout vs manual checkout', () {
    testWidgets(
      'renders manual check-out, automatic check-out notice, and active not-checked-out cleanly',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          const AppTestHost(
            child: MyAttendanceHistoryScreen(
              embedded: true,
              initialRecords: [
                {
                  'id': 1,
                  'status': 'present',
                  'check_in_time': '2026-11-10T08:05:00',
                  'check_out_time': '2026-11-10T11:45:00',
                  'auto_checked_out': false,
                  'event': {
                    'id': 10,
                    'title': 'Manual Checkout Seminar',
                    'venue': 'Auditorium',
                    'event_date': '2026-11-10',
                  },
                },
                {
                  'id': 2,
                  'status': 'late',
                  'check_in_time': '2026-11-11 09:20:00',
                  'check_out_time': '2026-11-11 12:00:00',
                  'auto_checked_out': true,
                  'event': {
                    'id': 11,
                    'title': 'Auto Checkout Workshop',
                    'venue': 'Lab 301',
                    'event_date': '2026-11-11',
                  },
                },
                {
                  'id': 3,
                  'status': 'present',
                  'check_in_time': '2026-11-12 13:02:00',
                  'check_out_time': null,
                  'auto_checked_out': 0,
                  'event': {
                    'id': 12,
                    'title': 'Ongoing Campus Forum',
                    'venue': 'Hall B',
                    'event_date': '2026-11-12',
                  },
                },
              ],
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Manual Checkout Seminar'), findsOneWidget);
        expect(find.text('2026-11-10 08:05:00'), findsOneWidget);
        expect(find.text('2026-11-10 11:45:00'), findsOneWidget);
        expect(find.text('Manual Check-Out'), findsOneWidget);

        expect(find.text('Auto Checkout Workshop'), findsOneWidget);
        expect(find.text('2026-11-11 09:20:00'), findsOneWidget);
        expect(find.text('2026-11-11 12:00:00'), findsOneWidget);
        expect(find.text('AUTO CHECK-OUT'), findsOneWidget);
        expect(
          find.text(
            'Your attendance was automatically checked out because the event ended.',
          ),
          findsOneWidget,
        );

        await tester.scrollUntilVisible(
          find.text('Ongoing Campus Forum'),
          150,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Ongoing Campus Forum'), findsOneWidget);
        expect(find.text('Not checked out'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'preserves selected filter chip across pull-to-refresh API reload',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        int fetchCount = 0;
        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.studentAttendanceHistory) {
            fetchCount++;
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: [
                {
                  'id': 10,
                  'status': 'present',
                  'check_in_time': '2026-11-10 08:00:00',
                  'check_out_time': '2026-11-10 12:00:00',
                  'auto_checked_out': false,
                  'event': {
                    'id': 1,
                    'title': 'Present Event',
                    'venue': 'Room 1',
                    'event_date': '2026-11-10',
                  },
                },
                {
                  'id': 11,
                  'status': 'late',
                  'check_in_time': '2026-11-11 09:30:00',
                  'check_out_time': '2026-11-11 12:00:00',
                  'auto_checked_out': 1,
                  'event': {
                    'id': 2,
                    'title':
                        fetchCount > 1 ? 'Refreshed Late Event' : 'Late Event',
                    'venue': 'Room 2',
                    'event_date': '2026-11-11',
                  },
                },
              ],
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: []);
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: MyAttendanceHistoryScreen(embedded: true),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Present Event'), findsOneWidget);
        expect(find.text('Late Event'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('attendance-filter-late')));
        await tester.pumpAndSettle();

        expect(find.text('Present Event'), findsNothing);
        expect(find.text('Late Event'), findsOneWidget);

        // Pull down to refresh and verify selected filter ('late') is retained.
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, 300),
        );
        await tester.pumpAndSettle();

        expect(fetchCount, greaterThanOrEqualTo(2));
        expect(find.text('Present Event'), findsNothing);
        expect(find.text('Refreshed Late Event'), findsOneWidget);
        expect(
          find.text(
            'Your attendance was automatically checked out because the event ended.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'loads all pages when meta.current_page < meta.last_page and requests per_page=100',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final capturedQueries = <Map<String, String>>[];
        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' &&
              endpoint == ApiConstants.studentAttendanceHistory) {
            final qp = Map<String, String>.from((body as Map?) ?? const {});
            capturedQueries.add(qp);
            final page = int.tryParse(qp['page'] ?? '1') ?? 1;
            if (page == 1) {
              return ApiResponse(
                success: true,
                statusCode: 200,
                data: [
                  {
                    'id': 101,
                    'status': 'present',
                    'check_in_time': '2026-12-01T00:05:00.000000Z',
                    'check_out_time': '2026-12-01T11:30:00+08:00',
                    'auto_checked_out': false,
                    'event': {
                      'id': 11,
                      'title': 'Page 1 History Event',
                      'venue': 'Hall 1',
                      'event_date': '2026-12-01',
                    },
                  },
                ],
                rawBody: {
                  'success': true,
                  'data': [
                    {
                      'id': 101,
                      'status': 'present',
                      'check_in_time': '2026-12-01T00:05:00.000000Z',
                      'check_out_time': '2026-12-01T11:30:00+08:00',
                      'auto_checked_out': false,
                      'event': {
                        'id': 11,
                        'title': 'Page 1 History Event',
                        'venue': 'Hall 1',
                        'event_date': '2026-12-01',
                      },
                    },
                  ],
                  'meta': {
                    'current_page': 1,
                    'last_page': 2,
                    'total': 2,
                  },
                },
              );
            }
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: [
                {
                  'id': 102,
                  'status': 'late',
                  'check_in_time': '2026-12-02T01:20:00.000000Z',
                  'check_out_time': '2026-12-02T12:00:00+08:00',
                  'auto_checked_out': true,
                  'event': {
                    'id': 12,
                    'title': 'Page 2 History Event',
                    'venue': 'Hall 2',
                    'event_date': '2026-12-02',
                  },
                },
              ],
              rawBody: {
                'success': true,
                'data': [
                  {
                    'id': 102,
                    'status': 'late',
                    'check_in_time': '2026-12-02T01:20:00.000000Z',
                    'check_out_time': '2026-12-02T12:00:00+08:00',
                    'auto_checked_out': true,
                    'event': {
                      'id': 12,
                      'title': 'Page 2 History Event',
                      'venue': 'Hall 2',
                      'event_date': '2026-12-02',
                    },
                  },
                ],
                'meta': {
                  'current_page': 2,
                  'last_page': 2,
                  'total': 2,
                },
              },
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: []);
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: MyAttendanceHistoryScreen(embedded: true),
          ),
        );
        await tester.pumpAndSettle();

        expect(capturedQueries, hasLength(2));
        expect(capturedQueries.first['per_page'], '100');
        expect(capturedQueries.last['per_page'], '100');
        expect(capturedQueries.last['page'], '2');

        expect(find.text('Page 1 History Event'), findsOneWidget);
        expect(find.text('2026-12-01 08:05:00'), findsOneWidget);
        expect(find.text('Page 2 History Event'), findsOneWidget);
        expect(find.text('2026-12-02 09:20:00'), findsOneWidget);
      },
    );
  });

  group('LiveAttendanceScreen checkout states & never_checked_in section', () {
    testWidgets(
      'distinguishes active check-in, manual check-out, auto check-out, and never-checked-in students while enforcing read-only mode',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' && endpoint == ApiConstants.eventAttendance(77)) {
            final payload = <String, dynamic>{
              'success': true,
              'data': [
                {
                  'id': 1,
                  'status': 'present',
                  'check_in_time': '2026-11-20T08:05:00',
                  'check_out_time': null,
                  'auto_checked_out': false,
                  'student': {
                    'id': 10,
                    'full_name': 'Active Checkin Student',
                    'student_id_number': '20260010',
                    'course': 'BSCS',
                  },
                },
                {
                  'id': 2,
                  'status': 'present',
                  'check_in_time': '2026-11-20T08:02:00',
                  'check_out_time': '2026-11-20T11:50:00',
                  'auto_checked_out': false,
                  'student': {
                    'id': 11,
                    'full_name': 'Manual Checkout Student',
                    'student_id_number': '20260011',
                    'course': 'BSIT',
                  },
                },
                {
                  'id': 3,
                  'status': 'late',
                  'check_in_time': '2026-11-20T09:20:00',
                  'check_out_time': '2026-11-20T12:00:00',
                  'auto_checked_out': true,
                  'student': {
                    'id': 12,
                    'full_name': 'Auto Checkout Student',
                    'student_id_number': '20260012',
                    'course': 'BSCS',
                  },
                },
              ],
              'never_checked_in': [
                {
                  'registration_id': 901,
                  'student_id': 13,
                  'status': 'never_checked_in',
                  'registered_at': '2026-11-10T02:00:00.000000Z',
                  'student': {
                    'id': 13,
                    'full_name': 'Never Arrived Student',
                    'student_id_number': '20260013',
                    'course': 'BSIS',
                  },
                },
              ],
              'summary': {
                'total_checked_in': 3,
                'present': 2,
                'late': 1,
                'walk_in': 0,
                'excused': 0,
                'checked_out': 2,
                'auto_checked_out': 1,
                'never_checked_in_count': 1,
              },
            };
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: payload['data'],
              rawBody: payload,
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: []);
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: LiveAttendanceScreen(
              eventId: 77,
              eventTitle: 'Annual AI Summit',
              canCorrect: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Extended summary metrics rendered
        expect(find.text('Checked Out'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('stat-icon-Auto Check-Out')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('att-filter-auto_checked_out')),
          findsOneWidget,
        );
        expect(find.text('Never Checked In'), findsWidgets);

        // Checked-in student checkout states
        expect(find.text('Active Checkin Student'), findsOneWidget);
        expect(find.textContaining('Not checked out'), findsOneWidget);

        expect(find.text('Manual Checkout Student'), findsOneWidget);
        expect(find.textContaining('Checked Out (Manual)'), findsOneWidget);

        expect(find.text('Auto Checkout Student'), findsOneWidget);
        expect(find.text('AUTO CHECK-OUT'), findsOneWidget);

        // Never Checked In section clearly separated
        expect(find.text('Never Arrived Student'), findsOneWidget);
        expect(find.text('NEVER CHECKED IN'), findsOneWidget);

        // Read-only permissions preserved
        expect(
          find.byKey(const ValueKey('mark-student-attendance-fab')),
          findsNothing,
        );
        expect(find.text('Correct Attendance Status'), findsNothing);

        // Filter to Never Checked In isolates never-checked-in students
        await tester.tap(
          find.byKey(const ValueKey('att-filter-never_checked_in')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Never Arrived Student'), findsOneWidget);
        expect(find.text('Active Checkin Student'), findsNothing);
        expect(find.text('Manual Checkout Student'), findsNothing);
        expect(find.text('Auto Checkout Student'), findsNothing);
      },
    );

    testWidgets(
      'fetches all attendance pages when meta.current_page < meta.last_page and requests per_page=100',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final capturedQueries = <Map<String, String>>[];
        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' && endpoint == ApiConstants.eventAttendance(88)) {
            final qp = Map<String, String>.from((body as Map?) ?? const {});
            capturedQueries.add(qp);
            final page = int.tryParse(qp['page'] ?? '1') ?? 1;
            if (page == 1) {
              final payload = <String, dynamic>{
                'success': true,
                'data': [
                  {
                    'id': 1,
                    'status': 'present',
                    'check_in_time': '2026-11-20T00:05:00.000000Z',
                    'check_out_time': null,
                    'auto_checked_out': false,
                    'student': {
                      'id': 10,
                      'full_name': 'Page 1 Attendee',
                      'student_id_number': '20260010',
                      'course': 'BSCS',
                    },
                  },
                ],
                'never_checked_in': [
                  {
                    'registration_id': 902,
                    'student_id': 14,
                    'registered_at': '2026-11-10T02:00:00.000000Z',
                    'status': 'never_checked_in',
                    'student': {
                      'id': 14,
                      'full_name': 'Paginated Never Checked In',
                      'student_id_number': '20260014',
                      'course': 'BSIT',
                    },
                  },
                ],
                'summary': {
                  'total_checked_in': 2,
                  'present': 1,
                  'late': 1,
                  'walk_in': 0,
                  'excused': 0,
                  'checked_out': 1,
                  'auto_checked_out': 0,
                  'never_checked_in_count': 1,
                },
                'meta': {
                  'current_page': 1,
                  'last_page': 2,
                  'total': 2,
                },
              };
              return ApiResponse(
                success: true,
                statusCode: 200,
                data: payload['data'],
                rawBody: payload,
              );
            }
            final payload = <String, dynamic>{
              'success': true,
              'data': [
                {
                  'id': 2,
                  'status': 'late',
                  'check_in_time': '2026-11-20T09:20:00+08:00',
                  'check_out_time': '2026-11-20T12:00:00+08:00',
                  'auto_checked_out': false,
                  'student': {
                    'id': 11,
                    'full_name': 'Page 2 Attendee',
                    'student_id_number': '20260011',
                    'course': 'BSIT',
                  },
                },
              ],
              'never_checked_in': [
                {
                  'registration_id': 902,
                  'student_id': 14,
                  'registered_at': '2026-11-10T02:00:00.000000Z',
                  'status': 'never_checked_in',
                  'student': {
                    'id': 14,
                    'full_name': 'Paginated Never Checked In',
                    'student_id_number': '20260014',
                    'course': 'BSIT',
                  },
                },
              ],
              'summary': {
                'total_checked_in': 2,
                'present': 1,
                'late': 1,
                'walk_in': 0,
                'excused': 0,
                'checked_out': 1,
                'auto_checked_out': 0,
                'never_checked_in_count': 1,
              },
              'meta': {
                'current_page': 2,
                'last_page': 2,
                'total': 2,
              },
            };
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: payload['data'],
              rawBody: payload,
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: []);
        };

        await tester.pumpWidget(
          const AppTestHost(
            child: LiveAttendanceScreen(
              eventId: 88,
              eventTitle: 'Paginated Event',
              canCorrect: false,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(capturedQueries, hasLength(2));
        expect(capturedQueries.first['per_page'], '100');
        expect(capturedQueries.last['per_page'], '100');
        expect(capturedQueries.last['page'], '2');

        expect(find.text('Page 1 Attendee'), findsOneWidget);
        expect(find.textContaining('2026-11-20 08:05:00'), findsOneWidget);
        expect(find.text('Page 2 Attendee'), findsOneWidget);
        expect(find.text('Paginated Never Checked In'), findsOneWidget);
      },
    );
  });

  group('ReportsScreen check-out & auto-checkout rendering', () {
    testWidgets(
      'displays Check-In, Check-Out, and Auto Check-Out distinction cleanly without overflow',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          AppTestHost(
            child: ReportsScreen(
              initialEvents: [
                EventModel(
                  id: 10,
                  title: 'AI Symposium',
                  description: 'Symposium',
                  venue: 'Hall A',
                  eventDate: '2026-10-25',
                  startTime: '08:00:00',
                  endTime: '17:00:00',
                  currentRegisteredCount: 2,
                  lateGracePeriodMinutes: 15,
                  walkInAllowed: true,
                  status: 'completed',
                ),
              ],
              initialReportPayload: const {
                'summary': {
                  'total_checked_in': 2,
                  'auto_checked_out': 1,
                },
                'records': [
                  {
                    'id': 1,
                    'status': 'present',
                    'check_in_time': '2026-10-25T08:03:19',
                    'check_out_time': '2026-10-25T16:40:00',
                    'auto_checked_out': false,
                    'checkout_source': 'manual',
                    'student': {
                      'student_id_number': '20260001',
                      'full_name': 'Manual Report Student',
                      'course': 'BSCS',
                    },
                  },
                  {
                    'id': 2,
                    'status': 'late',
                    'check_in_time': '2026-10-25T08:25:00',
                    'check_out_time': '2026-10-25T17:00:00',
                    'auto_checked_out': true,
                    'checkout_source': 'auto',
                    'student': {
                      'student_id_number': '20260002',
                      'full_name': 'Auto Report Student',
                      'course': 'BSIT',
                    },
                  },
                ],
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Manual Report Student'), findsOneWidget);
        expect(find.text('Auto Report Student'), findsOneWidget);
        expect(find.textContaining('Check-In: 2026-10-25 08:03:19'), findsOneWidget);
        expect(find.textContaining('Check-Out: 2026-10-25 16:40:00'), findsOneWidget);
        expect(find.textContaining('Check-In: 2026-10-25 08:25:00'), findsOneWidget);
        expect(find.textContaining('Check-Out: 2026-10-25 17:00:00'), findsOneWidget);
        expect(find.text('AUTO CHECK-OUT'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'preserves summary metrics and records for real ReportController event_attendance, student_history, participation_summary, and absentee payloads',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1280, 900);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        ApiClient.mockHandler = (method, endpoint, body) async {
          if (method == 'GET' && endpoint == ApiConstants.events) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: [
                {
                  'id': 10,
                  'title': 'AI Symposium',
                  'description': 'Symposium',
                  'venue': 'Hall A',
                  'event_date': '2026-12-03T16:00:00.000000Z',
                  'start_time': '08:00:00',
                  'end_time': '17:00:00',
                  'current_registered_count': 40,
                  'late_grace_period_minutes': 15,
                  'walk_in_allowed': true,
                  'status': 'completed',
                },
              ],
            );
          }
          if (method == 'GET' &&
              endpoint == ApiConstants.reportEventAttendance(10)) {
            final raw = <String, dynamic>{
              'success': true,
              'event': {
                'id': 10,
                'title': 'AI Symposium',
                'event_date': '2026-12-04',
                'venue': 'Hall A',
              },
              'total_attendees': 2,
              'present_count': 1,
              'late_count': 1,
              'walk_in_count': 0,
              'absent_count': 1,
              'excused_count': 0,
              'checked_out_count': 2,
              'auto_checked_out_count': 1,
              'manual_checked_out_count': 1,
              'not_checked_out_count': 0,
              'data': [
                {
                  'id': 1,
                  'status': 'present',
                  'check_in_time': '2026-12-04T00:03:19.000000Z',
                  'check_out_time': '2026-12-04T16:40:00+08:00',
                  'auto_checked_out': false,
                  'checkout_source': 'manual',
                  'student': {
                    'student_id_number': '20260001',
                    'full_name': 'Event Att Report Student',
                    'course': 'BSCS',
                  },
                },
              ],
            };
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: raw['data'],
              rawBody: raw,
            );
          }
          if (method == 'GET' &&
              endpoint == ApiConstants.reportParticipationSummary) {
            final raw = <String, dynamic>{
              'success': true,
              'data': {
                'total_events': 4,
                'total_registrations': 120,
                'total_attendances': 95,
                'turnout_percentage': 79.17,
              },
              'events': [
                {
                  'id': 10,
                  'title': 'Campus Hackathon Breakdown',
                  'event_date': '2026-12-03T16:00:00.000000Z',
                  'venue': 'Grand Gym',
                  'status': 'published',
                  'registered_count': 40,
                  'attended_count': 35,
                },
              ],
            };
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: raw['data'],
              rawBody: raw,
            );
          }
          if (method == 'GET' && endpoint == ApiConstants.reportAbsentee(10)) {
            final raw = <String, dynamic>{
              'success': true,
              'event_id': 10,
              'event_title': 'AI Symposium',
              'absentee_count': 1,
              'data': [
                {
                  'id': 99,
                  'event_id': 10,
                  'student_id': 5,
                  'status': 'registered',
                  'student': {
                    'student_id_number': '20260099',
                    'full_name': 'Absentee Report Student',
                    'course': 'BSIT',
                  },
                },
              ],
            };
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: raw['data'],
              rawBody: raw,
            );
          }
          if (method == 'GET' &&
              endpoint == ApiConstants.reportStudentHistory(1)) {
            final raw = <String, dynamic>{
              'success': true,
              'student': {
                'id': 1,
                'student_id_number': '20260001',
                'full_name': 'History Student',
                'course': 'BSCS',
                'department': 'CCS',
              },
              'total_events_attended': 3,
              'checked_out_count': 2,
              'auto_checked_out_count': 1,
              'manual_checked_out_count': 1,
              'data': [
                {
                  'id': 11,
                  'status': 'late',
                  'check_in_time': '2026-12-04T01:15:00.000000Z',
                  'check_out_time': '2026-12-04T17:00:00+08:00',
                  'auto_checked_out': true,
                  'checkout_source': 'automatic',
                  'event': {
                    'title': 'Student History Seminar',
                    'event_date': '2026-12-04',
                  },
                },
              ],
            };
            return ApiResponse(
              success: true,
              statusCode: 200,
              data: raw['data'],
              rawBody: raw,
            );
          }
          return ApiResponse(success: true, statusCode: 200, data: []);
        };

        // 1. event_attendance: top-level summary metrics + records
        await tester.pumpWidget(
          const AppTestHost(
            child: ReportsScreen(
              initialEventId: 10,
              initialReportType: 'event_attendance',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('SUCCESS'), findsNothing);
        expect(find.text('TOTAL ATTENDEES'), findsOneWidget);
        expect(find.text('AUTO CHECKED OUT COUNT'), findsOneWidget);
        expect(find.text('MANUAL CHECKED OUT COUNT'), findsOneWidget);
        expect(find.text('NOT CHECKED OUT COUNT'), findsOneWidget);
        expect(find.text('Event Att Report Student'), findsOneWidget);
        expect(
          find.textContaining('Check-In: 2026-12-04 08:03:19'),
          findsOneWidget,
        );

        // 2. participation_summary: summary metrics from data + events list
        await tester.tap(
          find.byKey(const ValueKey<String>('report-type-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Institutional Participation Summary').last,
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('generate-report-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('TOTAL EVENTS'), findsOneWidget);
        expect(find.text('4'), findsOneWidget);
        expect(find.text('TURNOUT PERCENTAGE'), findsOneWidget);
        expect(find.text('79.17'), findsOneWidget);
        expect(find.text('Campus Hackathon Breakdown'), findsOneWidget);

        // 3. absentee: summary count + ABSENT badge (never green REGISTERED)
        await tester.tap(
          find.byKey(const ValueKey<String>('report-type-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Event Absentee Report').last);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('generate-report-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('ABSENTEE COUNT'), findsOneWidget);
        expect(find.text('Absentee Report Student'), findsOneWidget);
        expect(find.text('ABSENT'), findsOneWidget);
        expect(find.text('REGISTERED'), findsNothing);

        // 4. student_history: top-level metrics + records
        await tester.tap(
          find.byKey(const ValueKey<String>('report-type-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Student Attendance History').last);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey<String>('generate-report-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('TOTAL EVENTS ATTENDED'), findsOneWidget);
        expect(find.text('3'), findsOneWidget);
        expect(find.text('Student History Seminar'), findsOneWidget);
        expect(
          find.textContaining('Check-In: 2026-12-04 09:15:00'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });
}
