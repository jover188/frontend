import 'package:flutter_test/flutter_test.dart';
import 'package:school_event_attendance/models/event_model.dart';

EventModel _eventWithWindow({
  required String registrationStart,
  required String registrationEnd,
  String eventDate = '2026-12-10',
}) {
  return EventModel(
    id: 101,
    title: 'Registration Window Test Event',
    description: 'Testing inclusive boundaries and timezone parsing',
    venue: 'Main Auditorium',
    eventDate: eventDate,
    startTime: '09:00:00',
    endTime: '17:00:00',
    registrationStart: registrationStart,
    registrationEnd: registrationEnd,
    currentRegisteredCount: 0,
    lateGracePeriodMinutes: 15,
    walkInAllowed: false,
    status: 'published',
  );
}

void main() {
  group('EventModel registration window & timezone boundaries', () {
    test('1 second before registration opens is rejected', () {
      final event = _eventWithWindow(
        registrationStart: '2026-12-02 15:00:00',
        registrationEnd: '2026-12-02 17:00:00',
      );
      final now = DateTime(2026, 12, 2, 14, 59, 59);

      expect(event.isBeforeRegistrationStart(now: now), isTrue);
      expect(event.isRegistrationOpen(now: now), isFalse);
    });

    test('exactly at registration opening time is allowed', () {
      final event = _eventWithWindow(
        registrationStart: '2026-12-02 15:00:00',
        registrationEnd: '2026-12-02 17:00:00',
      );
      final now = DateTime(2026, 12, 2, 15, 0, 0);

      expect(event.isBeforeRegistrationStart(now: now), isFalse);
      expect(event.isAfterRegistrationEnd(now: now), isFalse);
      expect(event.isRegistrationOpen(now: now), isTrue);
    });

    test('1 second after registration opens is allowed', () {
      final event = _eventWithWindow(
        registrationStart: '2026-12-02 15:00:00',
        registrationEnd: '2026-12-02 17:00:00',
      );
      final now = DateTime(2026, 12, 2, 15, 0, 1);

      expect(event.isBeforeRegistrationStart(now: now), isFalse);
      expect(event.isRegistrationOpen(now: now), isTrue);
    });

    test('exactly at registration closing time is allowed', () {
      final event = _eventWithWindow(
        registrationStart: '2026-12-02 15:00:00',
        registrationEnd: '2026-12-02 17:00:00',
      );
      final now = DateTime(2026, 12, 2, 17, 0, 0);

      expect(event.isAfterRegistrationEnd(now: now), isFalse);
      expect(event.isRegistrationOpen(now: now), isTrue);
    });

    test('1 second after registration closes is rejected', () {
      final event = _eventWithWindow(
        registrationStart: '2026-12-02 15:00:00',
        registrationEnd: '2026-12-02 17:00:00',
      );
      final now = DateTime(2026, 12, 2, 17, 0, 1);

      expect(event.isAfterRegistrationEnd(now: now), isTrue);
      expect(event.isRegistrationOpen(now: now), isFalse);
    });

    test('registration dates across different days evaluate inclusively', () {
      final event = _eventWithWindow(
        registrationStart: '2026-12-02 23:59:59',
        registrationEnd: '2026-12-05 00:00:00',
      );

      expect(
        event.isRegistrationOpen(now: DateTime(2026, 12, 2, 23, 59, 58)),
        isFalse,
      );
      expect(
        event.isRegistrationOpen(now: DateTime(2026, 12, 2, 23, 59, 59)),
        isTrue,
      );
      expect(
        event.isRegistrationOpen(now: DateTime(2026, 12, 4, 12, 0, 0)),
        isTrue,
      );
      expect(
        event.isRegistrationOpen(now: DateTime(2026, 12, 5, 0, 0, 0)),
        isTrue,
      );
      expect(
        event.isRegistrationOpen(now: DateTime(2026, 12, 5, 0, 0, 1)),
        isFalse,
      );
    });

    test('Philippine (+08:00) and UTC (Z) ISO-8601 timestamps parse consistently', () {
      // 07:00:00Z == 15:00:00+08:00 (Asia/Manila)
      final fromUtc = EventModel.parseTimestamp('2026-12-02T07:00:00.000000Z');
      final fromManila = EventModel.parseTimestamp('2026-12-02T15:00:00+08:00');
      final fromNaive = EventModel.parseTimestamp('2026-12-02 15:00:00');

      expect(fromUtc, isNotNull);
      expect(fromManila, isNotNull);
      expect(fromNaive, isNotNull);
      expect(fromUtc!.toUtc(), equals(fromManila!.toUtc()));
      expect(fromUtc.hour, equals(15));
      expect(fromManila.hour, equals(15));
      expect(fromNaive!.hour, equals(15));
    });
  });
}
