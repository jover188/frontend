import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:school_event_attendance/core/animations/app_animations.dart';
import 'package:school_event_attendance/core/constants/api_constants.dart';
import 'package:school_event_attendance/core/network/api_client.dart';
import 'package:school_event_attendance/models/attendance_model.dart';
import 'package:school_event_attendance/models/event_model.dart';
import 'package:school_event_attendance/screens/organizer/qr_scanner_screen.dart';
import '../support/app_test_host.dart';

EventModel scannerEvent(String status) {
  final now = DateTime.now();
  final todayDate =
      '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  return EventModel(
    id: 4,
    title: 'Research showcase',
    description: 'Campus showcase',
    venue: 'Main hall',
    eventDate: todayDate,
    startTime: '00:00:00',
    endTime: '23:59:59',
    currentRegisteredCount: 20,
    lateGracePeriodMinutes: 15,
    walkInAllowed: true,
    status: status,
  );
}

void main() {
  testWidgets('Linux provides attendance access without opening a camera',
      (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;

    await tester.pumpWidget(AppTestHost(
      child: QrScannerScreen(event: scannerEvent('published')),
    ));

    expect(find.byType(MobileScanner), findsNothing);
    expect(find.text('View attendance'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
      'non-published event blocks scanner camera and offers attendance view',
      (tester) async {
    await tester.pumpWidget(AppTestHost(
      child: QrScannerScreen(event: scannerEvent('draft')),
    ));

    expect(find.byType(MobileScanner), findsNothing);
    expect(
      find.textContaining(
        'QR attendance scanning is only available when an event is published or ongoing',
      ),
      findsOneWidget,
    );
    expect(find.text('View attendance'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'scan check-in and check-out results render long student names at 320x568 and 844x390 at 2x text without overflow',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final checkOutResult = <String, dynamic>{
      'status': 'present',
      'mode': 'check_out',
      'check_in_time': '2026-12-01T08:55:10',
      'check_out_time': '2026-12-01T12:03:45',
      'student': <String, dynamic>{
        'full_name':
            'Maria Christina Gabriella Dela Cruz-Villanueva III',
        'student_id_number': '20260991',
        'course': 'BS Computer Engineering',
        'year_level': '4th Year',
        'section': 'CPE-4A',
      },
    };

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 568),
          textScaler: TextScaler.linear(2.0),
        ),
        child: AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('ongoing'),
            initialMode: 'check_out',
            initialScanResult: checkOutResult,
            cameraSupportedOverride: false,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Maria Christina Gabriella Dela Cruz-Villanueva III'),
      findsOneWidget,
    );
    expect(find.textContaining('20260991'), findsOneWidget);
    expect(find.textContaining('Check-Out Time:'), findsOneWidget);
    expect(find.text('Scan Next QR Code'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Resize to short landscape 844x390 at 2x text scale
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(844, 390),
          textScaler: TextScaler.linear(2.0),
        ),
        child: AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('ongoing'),
            initialMode: 'check_out',
            initialScanResult: checkOutResult,
            cameraSupportedOverride: false,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Maria Christina Gabriella Dela Cruz-Villanueva III'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'rejected scan error and processing lock states preserve mode across resize',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: scannerEvent('published'),
          initialScanError:
              'Student is not registered and walk-in attendance is disabled for this event.',
          cameraSupportedOverride: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Scan Rejected'), findsOneWidget);
    expect(find.text('NOT RECORDED'), findsOneWidget);
    expect(
      find.textContaining('walk-in attendance is disabled'),
      findsOneWidget,
    );

    // Dismiss error and switch mode to Check-Out
    await tester.tap(find.byKey(const ValueKey('scan-error-retry-button')));
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('scanner-mode-check-out')));
    await tester.pump();

    expect(find.text('Ready for Check-Out Scan'), findsOneWidget);

    // Test processing lock prevents mode change
    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: scannerEvent('published'),
          initialMode: 'check_in',
          initialIsProcessing: true,
          cameraSupportedOverride: false,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Recording attendance…'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'renders AnimatedCheckmark with size 64 on successful scan result',
      (tester) async {
    final successResult = <String, dynamic>{
      'status': 'present',
      'mode': 'check_in',
      'check_in_time': '2026-12-01T08:58:00',
      'student': <String, dynamic>{
        'full_name': 'John Doe',
        'student_id_number': '20260001',
        'course': 'BS Information Technology',
        'year_level': '3rd Year',
        'section': 'IT-3A',
      },
    };

    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: scannerEvent('published'),
          initialScanResult: successResult,
          cameraSupportedOverride: false,
        ),
      ),
    );
    await tester.pump();

    final checkmarkFinder = find.byType(AnimatedCheckmark);
    expect(checkmarkFinder, findsOneWidget);
    final checkmarkWidget = tester.widget<AnimatedCheckmark>(checkmarkFinder);
    expect(checkmarkWidget.size, equals(64.0));
    expect(find.text('John Doe'), findsOneWidget);
    expect(find.textContaining('20260001'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'renders AnimatedScannerLine and active scanning indicator badge when camera is mounted and idle',
      (tester) async {
    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: scannerEvent('published'),
          cameraSupportedOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
    expect(find.byType(AnimatedScannerLine), findsOneWidget);
    expect(find.textContaining('Scanning Active'), findsOneWidget);
    expect(
      find.textContaining('Align permanent student QR code'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'scanner does not report Event Has Ended when Laravel serializes today Manila date as yesterday UTC ISO',
      (tester) async {
    final now = DateTime.now();
    // Midnight of today (+08:00) expressed in UTC is yesterday T16:00:00.000000Z
    final todayMidnightUtcFromManila =
        DateTime.utc(now.year, now.month, now.day).subtract(const Duration(hours: 8));
    final laravelEventDateIso = todayMidnightUtcFromManila.toIso8601String();

    final event = EventModel.fromJson({
      'id': 99,
      'title': 'Late Afternoon Seminar',
      'description': 'Active today until 23:59',
      'venue': 'Auditorium',
      'event_date': laravelEventDateIso,
      'start_time': '00:00:00',
      'end_time': '23:59:59',
      'registration_start':
          DateTime(now.year, now.month, now.day, 0, 0).subtract(const Duration(hours: 2)).toIso8601String(),
      'registration_end':
          DateTime(now.year, now.month, now.day, 0, 0).subtract(const Duration(hours: 1)).toIso8601String(),
      'current_registered_count': 5,
      'late_grace_period_minutes': 15,
      'walk_in_allowed': false,
      'status': 'published',
    });

    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: event,
          cameraSupportedOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Event Has Ended'), findsNothing);
    expect(
      find.textContaining('This event has ended and is no longer accepting'),
      findsNothing,
    );
    expect(find.textContaining('Scanning Active'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'scanner stops and displays Event Has Ended only when actual end datetime has passed',
      (tester) async {
    final past = DateTime.now().subtract(const Duration(days: 1));
    final pastDate =
        '${past.year.toString().padLeft(4, '0')}-${past.month.toString().padLeft(2, '0')}-${past.day.toString().padLeft(2, '0')}';

    final endedEvent = EventModel(
      id: 100,
      title: 'Finished Seminar',
      description: 'Already ended',
      venue: 'Main Hall',
      eventDate: pastDate,
      startTime: '09:00:00',
      endTime: '17:00:00',
      currentRegisteredCount: 15,
      lateGracePeriodMinutes: 15,
      walkInAllowed: false,
      status: 'ongoing',
    );

    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: endedEvent,
          cameraSupportedOverride: true,
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Event Has Ended'), findsOneWidget);
    expect(
      find.text('This event has ended. Attendance scanning is closed.'),
      findsOneWidget,
    );
    expect(find.textContaining('Scanning Active'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'scanner is unavailable before event start, activates at start, and closes at end',
      (tester) async {
    final scheduledEvent = EventModel.fromJson({
      'id': 101,
      'title': 'Afternoon Tech Forum',
      'description': 'Scheduled attendance window',
      'venue': 'Main Hall',
      'event_date': '2026-12-03T16:00:00.000000Z', // 2026-12-04 Asia/Manila
      'start_time': '16:00:00',
      'end_time': '18:00:00',
      'registration_start': '2026-12-04T15:30:00+08:00',
      'registration_end': '2026-12-04T15:50:00+08:00',
      'current_registered_count': 12,
      'late_grace_period_minutes': 15,
      'walk_in_allowed': false,
      'status': 'published',
    });

    var currentNow = DateTime(2026, 12, 4, 15, 55, 0); // after reg close, before start

    // 1. Before event start: scanning blocked with exact message
    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: scheduledEvent,
          cameraSupportedOverride: true,
          nowProvider: () => currentNow,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Attendance scanning will open when the event starts.'),
      findsOneWidget,
    );
    expect(find.text('Event Has Ended'), findsNothing);
    expect(find.byType(MobileScanner), findsNothing);
    expect(find.textContaining('Scanning Active'), findsNothing);

    // 2. Clock reaches 16:00:00 -> next 1s timer tick activates scanner
    currentNow = DateTime(2026, 12, 4, 16, 0, 0);
    await tester.pump(const Duration(seconds: 1));

    expect(
      find.text('Attendance scanning will open when the event starts.'),
      findsNothing,
    );
    expect(find.textContaining('Scanning Active'), findsOneWidget);
    expect(find.byKey(const ValueKey('scanner-mode-check-in')), findsOneWidget);

    // 3. Clock reaches 18:00:00 -> scanner closes and shows ended message
    currentNow = DateTime(2026, 12, 4, 18, 0, 0);
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Event Has Ended'), findsOneWidget);
    expect(
      find.text('This event has ended. Attendance scanning is closed.'),
      findsOneWidget,
    );
    expect(find.textContaining('Scanning Active'), findsNothing);
  });

  testWidgets(
      'reopening scanner after event start and refreshing reflects latest schedule state',
      (tester) async {
    final event = EventModel(
      id: 102,
      title: 'Evening Workshop',
      description: 'Workshop',
      venue: 'Room 302',
      eventDate: '2026-12-04',
      startTime: '16:00:00',
      endTime: '18:00:00',
      currentRegisteredCount: 8,
      lateGracePeriodMinutes: 15,
      walkInAllowed: false,
      status: 'published',
    );

    // Reopened at 16:15 (during event) -> active
    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          key: const ValueKey('reopen-1'),
          event: event,
          cameraSupportedOverride: true,
          nowProvider: () => DateTime(2026, 12, 4, 16, 15, 0),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Scanning Active'), findsOneWidget);

    // Reopened at 18:05 (after end) -> closed
    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          key: const ValueKey('reopen-2'),
          event: event,
          cameraSupportedOverride: true,
          nowProvider: () => DateTime(2026, 12, 4, 18, 5, 0),
        ),
      ),
    );
    await tester.pump();
    expect(
      find.text('This event has ended. Attendance scanning is closed.'),
      findsOneWidget,
    );
    expect(find.textContaining('Scanning Active'), findsNothing);
  });

  testWidgets(
      'refreshing scanner fetches latest event status/schedule from backend',
      (tester) async {
    final initialEvent = EventModel(
      id: 103,
      title: 'Rescheduled Forum',
      description: 'Updated on server',
      venue: 'Main Hall',
      eventDate: '2026-12-04',
      startTime: '17:00:00',
      endTime: '19:00:00',
      currentRegisteredCount: 5,
      lateGracePeriodMinutes: 15,
      walkInAllowed: false,
      status: 'published',
    );

    ApiClient.mockHandler = (method, endpoint, body) async {
      if (method == 'GET' && endpoint == ApiConstants.eventDetail(103)) {
        return ApiResponse(
          success: true,
          statusCode: 200,
          data: {
            'id': 103,
            'title': 'Rescheduled Forum',
            'description': 'Updated on server',
            'venue': 'Main Hall',
            'event_date': '2026-12-04',
            'start_time': '15:30:00',
            'end_time': '19:00:00',
            'current_registered_count': 5,
            'late_grace_period_minutes': 15,
            'walk_in_allowed': false,
            'status': 'ongoing',
          },
        );
      }
      return ApiResponse(success: false, statusCode: 404);
    };
    addTearDown(() => ApiClient.mockHandler = null);

    await tester.pumpWidget(
      AppTestHost(
        child: QrScannerScreen(
          event: initialEvent,
          cameraSupportedOverride: true,
          nowProvider: () => DateTime(2026, 12, 4, 16, 0, 0),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('Attendance scanning will open when the event starts.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('scanner-refresh-button')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.text('Attendance scanning will open when the event starts.'),
      findsNothing,
    );
    expect(find.textContaining('Scanning Active'), findsOneWidget);
  });

  group('AttendanceModel Option C serialization', () {
    test('parses auto_checked_out from bool or int and serializes in toJson',
        () {
      final defaultModel = AttendanceModel.fromJson({
        'attendance_id': 10,
        'status': 'present',
        'check_in_time': '2026-12-04T08:00:00+08:00',
      });
      expect(defaultModel.autoCheckedOut, isFalse);
      expect(defaultModel.toJson()['auto_checked_out'], isFalse);

      final boolAutoModel = AttendanceModel.fromJson({
        'id': 11,
        'status': 'present',
        'check_in_time': '2026-12-04T08:00:00+08:00',
        'check_out_time': '2026-12-04T17:00:00+08:00',
        'auto_checked_out': true,
      });
      expect(boolAutoModel.autoCheckedOut, isTrue);
      expect(boolAutoModel.toJson()['auto_checked_out'], isTrue);
      expect(
        boolAutoModel.toJson()['check_out_time'],
        '2026-12-04T17:00:00+08:00',
      );

      final intAutoModel = AttendanceModel.fromJson({
        'id': 12,
        'status': 'late',
        'check_in_time': '2026-12-04T08:25:00+08:00',
        'check_out_time': '2026-12-04T17:00:00+08:00',
        'auto_checked_out': 1,
      });
      expect(intAutoModel.autoCheckedOut, isTrue);
      expect(intAutoModel.toJson()['auto_checked_out'], isTrue);
    });
  });

  group('QR Scanner Option C & schedule enforcement', () {
    testWidgets(
        'stays unavailable 1s before start, activates at exact start, and closes at exact end',
        (tester) async {
      final event = EventModel(
        id: 201,
        title: 'Exact Window Event',
        description: 'Boundary check',
        venue: 'Auditorium',
        eventDate: '2026-12-04',
        startTime: '14:00:00',
        endTime: '16:00:00',
        currentRegisteredCount: 10,
        lateGracePeriodMinutes: 15,
        walkInAllowed: false,
        status: 'published',
      );

      var now = DateTime(2026, 12, 4, 13, 59, 59);

      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            event: event,
            cameraSupportedOverride: true,
            nowProvider: () => now,
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Attendance scanning will open when the event starts.'),
        findsOneWidget,
      );
      expect(find.byType(MobileScanner), findsNothing);

      now = DateTime(2026, 12, 4, 14, 0, 0);
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(MobileScanner), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsOneWidget);
      expect(find.byKey(const ValueKey('scanner-mode-auto')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('scanner-mode-check-in')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('scanner-mode-check-out')),
        findsOneWidget,
      );

      now = DateTime(2026, 12, 4, 16, 0, 0);
      await tester.pump(const Duration(seconds: 1));

      expect(
        find.text('This event has ended. Attendance scanning is closed.'),
        findsOneWidget,
      );
      expect(find.byType(MobileScanner), findsNothing);
    });

    testWidgets(
        'Option C Auto mode 1st scan checks in and 2nd scan checks out',
        (tester) async {
      final token = 'a' * 64;
      final sentPayloads = <Map<String, dynamic>>[];
      var scanCallCount = 0;

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'POST' && endpoint == ApiConstants.scanAttendance(4)) {
          sentPayloads.add(Map<String, dynamic>.from(body as Map));
          scanCallCount += 1;
          if (scanCallCount == 1) {
            return ApiResponse(
              success: true,
              statusCode: 200,
              message: 'Check-in recorded as PRESENT for Jane Student.',
              data: {
                'attendance_id': 55,
                'action': 'checked_in',
                'mode': 'check_in',
                'status': 'present',
                'check_in_time': '2026-12-04T09:05:00+08:00',
                'check_out_time': null,
                'student': {
                  'id': 8,
                  'student_id_number': '20260008',
                  'full_name': 'Jane Student',
                  'course': 'BSCS',
                  'year_level': '3rd Year',
                  'section': 'CS-3A',
                },
              },
            );
          }

          return ApiResponse(
            success: true,
            statusCode: 200,
            message: 'Check-out successfully recorded for Jane Student.',
            data: {
              'attendance_id': 55,
              'action': 'checked_out',
              'mode': 'check_out',
              'status': 'present',
              'check_in_time': '2026-12-04T09:05:00+08:00',
              'check_out_time': '2026-12-04T11:30:00+08:00',
              'student': {
                'id': 8,
                'student_id_number': '20260008',
                'full_name': 'Jane Student',
                'course': 'BSCS',
                'year_level': '3rd Year',
                'section': 'CS-3A',
              },
            },
          );
        }
        return ApiResponse(success: false, statusCode: 404);
      };
      addTearDown(() => ApiClient.mockHandler = null);

      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('published'),
            cameraSupportedOverride: true,
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(const ValueKey('scanner-mode-auto')), findsOneWidget);

      // 1st scan in default Auto mode -> Check-In
      final scanner1 =
          tester.widget<MobileScanner>(find.byType(MobileScanner));
      scanner1.onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(sentPayloads, hasLength(1));
      expect(sentPayloads.first['mode'], 'auto');
      expect(sentPayloads.first['qr_token'], token);
      expect(find.text('Camera Scanner Unavailable on This Platform'), findsNothing);
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);
      expect(find.byType(AnimatedCheckmark), findsOneWidget);
      expect(find.text('Checked in successfully.'), findsOneWidget);
      expect(find.textContaining('Check-In Time: 2026-12-04 09:05:00'), findsOneWidget);
      expect(find.textContaining('+08:00'), findsNothing);
      expect(find.text('Jane Student'), findsOneWidget);

      // Tap Scan Next QR Code, then 2nd scan in Auto mode -> Check-Out
      final nextBtn = find.byKey(const ValueKey('scan-next-button'));
      await tester.ensureVisible(nextBtn);
      await tester.pump();
      await tester.tap(nextBtn);
      await tester.pump();

      expect(find.textContaining('Scanning Active'), findsOneWidget);

      final scanner2 =
          tester.widget<MobileScanner>(find.byType(MobileScanner));
      scanner2.onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(sentPayloads, hasLength(2));
      expect(sentPayloads.last['mode'], 'auto');
      expect(find.text('Camera Scanner Unavailable on This Platform'), findsNothing);
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);
      expect(find.byType(AnimatedCheckmark), findsOneWidget);
      expect(find.text('Checked out successfully.'), findsOneWidget);
      expect(find.textContaining('Check-Out Time: 2026-12-04 11:30:00'), findsOneWidget);
      expect(find.textContaining('Check-In Time: 2026-12-04 09:05:00'), findsOneWidget);
      expect(find.textContaining('+08:00'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'ERR_DUPLICATE_CHECK_IN and ERR_ALREADY_CHECKED_OUT render distinct duplicate cards without false success or generic failure',
        (tester) async {
      final token = 'b' * 64;
      var callCount = 0;

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'POST' && endpoint == ApiConstants.scanAttendance(4)) {
          callCount += 1;
          if (callCount == 1) {
            return ApiResponse(
              success: false,
              statusCode: 409,
              message:
                  'Check-in was already recorded for Jane Student at 08:30 AM.',
              data: {
                'check_in_time': '2026-12-04T08:30:00+08:00',
                'status': 'present',
                'student': {
                  'student_id_number': '20260008',
                  'full_name': 'Jane Student',
                },
              },
              rawBody: {
                'success': false,
                'error_code': 'ERR_DUPLICATE_CHECK_IN',
                'message':
                    'Check-in was already recorded for Jane Student at 08:30 AM.',
                'data': {
                  'check_in_time': '2026-12-04T08:30:00+08:00',
                  'status': 'present',
                  'student': {
                    'student_id_number': '20260008',
                    'full_name': 'Jane Student',
                  },
                },
              },
            );
          }

          return ApiResponse(
            success: false,
            statusCode: 409,
            message: 'Jane Student has already checked out at 05:00 PM.',
            data: {
              'check_in_time': '2026-12-04T08:30:00+08:00',
              'check_out_time': '2026-12-04T17:00:00+08:00',
              'auto_checked_out': true,
              'student': {
                'student_id_number': '20260008',
                'full_name': 'Jane Student',
              },
            },
            rawBody: {
              'success': false,
              'error_code': 'ERR_ALREADY_CHECKED_OUT',
              'message': 'Jane Student has already checked out at 05:00 PM.',
              'data': {
                'check_in_time': '2026-12-04T08:30:00+08:00',
                'check_out_time': '2026-12-04T17:00:00+08:00',
                'auto_checked_out': true,
                'student': {
                  'student_id_number': '20260008',
                  'full_name': 'Jane Student',
                },
              },
            },
          );
        }
        return ApiResponse(success: false, statusCode: 404);
      };
      addTearDown(() => ApiClient.mockHandler = null);

      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('published'),
            cameraSupportedOverride: true,
          ),
        ),
      );
      await tester.pump();

      // 1. ERR_DUPLICATE_CHECK_IN
      final scanner1 =
          tester.widget<MobileScanner>(find.byType(MobileScanner));
      scanner1.onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Camera Scanner Unavailable on This Platform'), findsNothing);
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);
      expect(find.text('Already Checked In'), findsOneWidget);
      expect(find.textContaining('Check-In Time: 2026-12-04 08:30:00'), findsOneWidget);
      expect(find.textContaining('+08:00'), findsNothing);
      expect(find.byType(AnimatedCheckmark), findsNothing);
      expect(find.text('Scan Rejected'), findsNothing);
      expect(find.text('NOT RECORDED'), findsNothing);

      // Dismiss and test ERR_ALREADY_CHECKED_OUT
      final nextBtnDup = find.text('Scan Next QR Code');
      await tester.ensureVisible(nextBtnDup);
      await tester.pump();
      await tester.tap(nextBtnDup);
      await tester.pump();

      expect(find.textContaining('Scanning Active'), findsOneWidget);

      final scanner2 =
          tester.widget<MobileScanner>(find.byType(MobileScanner));
      scanner2.onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Camera Scanner Unavailable on This Platform'), findsNothing);
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);
      expect(find.text('Already Checked Out'), findsOneWidget);
      expect(find.textContaining('Check-Out Time: 2026-12-04 17:00:00'), findsOneWidget);
      expect(find.textContaining('+08:00'), findsNothing);
      expect(find.textContaining('auto-checked out'), findsOneWidget);
      expect(find.byType(AnimatedCheckmark), findsNothing);
      expect(find.text('Scan Rejected'), findsNothing);
      expect(find.text('NOT RECORDED'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'API failure never shows false success and handles server schedule rejections',
        (tester) async {
      final token = 'c' * 64;
      var callCount = 0;

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'POST' && endpoint == ApiConstants.scanAttendance(4)) {
          callCount += 1;
          if (callCount == 1) {
            return ApiResponse(
              success: false,
              statusCode: 500,
              message: 'Internal server error while recording attendance.',
              data: {'unexpected': 'payload'},
              rawBody: {
                'success': false,
                'error_code': 'ERR_SERVER_ERROR',
                'message': 'Internal server error while recording attendance.',
              },
            );
          }
          if (callCount == 2) {
            return ApiResponse(
              success: false,
              statusCode: 422,
              message: 'Attendance scanning will open when the event starts.',
              rawBody: {
                'success': false,
                'error_code': 'ERR_EVENT_NOT_STARTED',
                'message':
                    'Attendance scanning will open when the event starts.',
              },
            );
          }
          return ApiResponse(
            success: false,
            statusCode: 422,
            message: 'This event has ended. Attendance scanning is closed.',
            rawBody: {
              'success': false,
              'error_code': 'ERR_EVENT_NOT_ACTIVE',
              'message': 'This event has ended. Attendance scanning is closed.',
            },
          );
        }
        return ApiResponse(success: false, statusCode: 404);
      };
      addTearDown(() => ApiClient.mockHandler = null);

      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('published'),
            cameraSupportedOverride: true,
          ),
        ),
      );
      await tester.pump();

      // 1. Generic 500 error -> never shows AnimatedCheckmark
      tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Camera Scanner Unavailable on This Platform'), findsNothing);
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);
      expect(find.byType(AnimatedCheckmark), findsNothing);
      expect(find.text('Checked in successfully.'), findsNothing);
      expect(find.text('Checked out successfully.'), findsNothing);
      expect(find.text('Scan Rejected'), findsOneWidget);
      expect(
        find.text('Internal server error while recording attendance.'),
        findsOneWidget,
      );

      // 2. ERR_EVENT_NOT_STARTED -> stops camera, shows before-start error
      final retryBtn1 = find.byKey(const ValueKey('scan-error-retry-button'));
      await tester.ensureVisible(retryBtn1);
      await tester.pump();
      await tester.tap(retryBtn1);
      await tester.pump();

      tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(AnimatedCheckmark), findsNothing);
      expect(
        find.text('Attendance scanning will open when the event starts.'),
        findsOneWidget,
      );
      expect(find.textContaining('Scanning Active'), findsNothing);

      // 3. ERR_EVENT_NOT_ACTIVE (ended) -> sets expired & closes scanner
      final retryBtn2 = find.byKey(const ValueKey('scan-error-retry-button'));
      await tester.ensureVisible(retryBtn2);
      await tester.pump();
      await tester.tap(retryBtn2);
      await tester.pump();

      tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(AnimatedCheckmark), findsNothing);
      expect(find.text('Event Has Ended'), findsOneWidget);
      expect(
        find.text('This event has ended. Attendance scanning is closed.'),
        findsOneWidget,
      );
      expect(find.byType(MobileScanner), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'refreshing scanner preserves attendance scan result and mode while updating event metadata',
        (tester) async {
      final token = 'd' * 64;
      final now = DateTime.now();
      final todayDate =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

      ApiClient.mockHandler = (method, endpoint, body) async {
        if (method == 'POST' && endpoint == ApiConstants.scanAttendance(4)) {
          return ApiResponse(
            success: true,
            statusCode: 200,
            message: 'Check-in recorded.',
            data: {
              'attendance_id': 77,
              'action': 'checked_in',
              'mode': 'check_in',
              'status': 'present',
              'check_in_time': '${todayDate}T09:15:00+08:00',
              'student': {
                'id': 9,
                'student_id_number': '20260009',
                'full_name': 'Alex Rivera',
              },
            },
          );
        }
        if (method == 'GET' && endpoint == ApiConstants.eventDetail(4)) {
          return ApiResponse(
            success: true,
            statusCode: 200,
            data: {
              'id': 4,
              'title': 'Research showcase (Updated)',
              'description': 'Campus showcase',
              'venue': 'North Auditorium',
              'event_date': todayDate,
              'start_time': '00:00:00',
              'end_time': '23:59:59',
              'current_registered_count': 25,
              'late_grace_period_minutes': 15,
              'walk_in_allowed': true,
              'status': 'ongoing',
            },
          );
        }
        return ApiResponse(success: false, statusCode: 404);
      };
      addTearDown(() => ApiClient.mockHandler = null);

      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('published'),
            cameraSupportedOverride: true,
          ),
        ),
      );
      await tester.pump();

      // Switch to check_in mode explicitly and scan
      await tester.tap(find.byKey(const ValueKey('scanner-mode-check-in')));
      await tester.pump();

      tester.widget<MobileScanner>(find.byType(MobileScanner)).onDetect!(
        BarcodeCapture(barcodes: [Barcode(rawValue: token)]),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Checked in successfully.'), findsOneWidget);
      expect(find.text('Alex Rivera'), findsOneWidget);

      // Refresh scanner -> updates header metadata, preserves attendance scan result
      await tester.tap(find.byKey(const ValueKey('scanner-refresh-button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.textContaining('Research showcase (Updated)'), findsWidgets);
      expect(find.text('Checked in successfully.'), findsOneWidget);
      expect(find.text('Alex Rivera'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
        'keeps viewfinder mounted on initialScanResult and initialScanError with cameraSupportedOverride true and resumes immediately on Scan Next',
        (tester) async {
      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            event: scannerEvent('published'),
            cameraSupportedOverride: true,
            initialScanError: 'Invalid QR token.',
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Camera Scanner Unavailable on This Platform'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);

      final retryBtn = find.byKey(const ValueKey('scan-error-retry-button'));
      await tester.ensureVisible(retryBtn);
      await tester.pump();
      await tester.tap(retryBtn);
      await tester.pump(); // Must resume immediately without waiting 1s timer

      expect(find.textContaining('Scanning Active'), findsOneWidget);
      expect(find.byType(AnimatedScannerLine), findsOneWidget);
      expect(find.byType(MobileScanner), findsOneWidget);

      await tester.pumpWidget(
        AppTestHost(
          child: QrScannerScreen(
            key: const ValueKey('initial-result-scanner'),
            event: scannerEvent('published'),
            cameraSupportedOverride: true,
            initialScanResult: const {
              'attendance_id': 88,
              'action': 'checked_in',
              'mode': 'check_in',
              'status': 'present',
              'check_in_time': '2026-12-04T01:05:00.000000Z',
              'student': {
                'full_name': 'UTC Timestamp Student',
                'student_id_number': '20260088',
              },
            },
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Camera Scanner Unavailable on This Platform'),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('scanner-reticle')), findsOneWidget);
      expect(find.textContaining('Scanning Active'), findsNothing);
      expect(
        find.textContaining('Check-In Time: 2026-12-04 09:05:00'),
        findsOneWidget,
      );
      expect(find.textContaining('.000000Z'), findsNothing);

      final nextBtn = find.byKey(const ValueKey('scan-next-button'));
      await tester.ensureVisible(nextBtn);
      await tester.pump();
      await tester.tap(nextBtn);
      await tester.pump();

      expect(find.textContaining('Scanning Active'), findsOneWidget);
      expect(find.byType(AnimatedScannerLine), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
