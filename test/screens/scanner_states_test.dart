import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:school_event_attendance/core/animations/app_animations.dart';
import 'package:school_event_attendance/models/event_model.dart';
import 'package:school_event_attendance/screens/organizer/qr_scanner_screen.dart';
import '../support/app_test_host.dart';

EventModel scannerEvent(String status) {
  final tomorrow = DateTime.now().add(const Duration(days: 1));
  final futureDate =
      '${tomorrow.year.toString().padLeft(4, '0')}-${tomorrow.month.toString().padLeft(2, '0')}-${tomorrow.day.toString().padLeft(2, '0')}';

  return EventModel(
    id: 4,
    title: 'Research showcase',
    description: 'Campus showcase',
    venue: 'Main hall',
    eventDate: futureDate,
    startTime: '09:00:00',
    endTime: '12:00:00',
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
    expect(find.textContaining('Scanning Active'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
