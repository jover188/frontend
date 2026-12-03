import 'package:flutter_test/flutter_test.dart';
import 'package:school_event_attendance/models/event_model.dart';

void main() {
  group('EventModel separate registration vs event schedules & timezone safety', () {
    test('parseEventDate recovers exact Philippine calendar date from UTC-shifted Laravel date ISO string', () {
      // 2026-12-04 00:00:00 +08:00 serialized by Laravel in UTC is 2026-12-03T16:00:00.000000Z
      final fromUtcShifted = EventModel.parseEventDate('2026-12-03T16:00:00.000000Z');
      final fromManilaOffset = EventModel.parseEventDate('2026-12-04T00:00:00+08:00');
      final fromPlainDate = EventModel.parseEventDate('2026-12-04');

      expect(fromUtcShifted, DateTime(2026, 12, 4));
      expect(fromManilaOffset, DateTime(2026, 12, 4));
      expect(fromPlainDate, DateTime(2026, 12, 4));
    });

    test('registration 3:30-3:50 PM and event 4:00-6:00 PM stays not ended before 6:00 PM even with UTC-shifted event_date', () {
      final event = EventModel.fromJson({
        'id': 42,
        'title': 'Afternoon Tech Forum',
        'description': 'Separate registration and event windows',
        'venue': 'Main Hall',
        // Reproduces exact Laravel UTC serialization for 2026-12-04 Manila date
        'event_date': '2026-12-03T16:00:00.000000Z',
        'start_time': '16:00:00',
        'end_time': '18:00:00',
        'registration_start': '2026-12-04T15:30:00+08:00',
        'registration_end': '2026-12-04T15:50:00+08:00',
        'current_registered_count': 10,
        'late_grace_period_minutes': 15,
        'walk_in_allowed': false,
        'status': 'published',
      });

      expect(event.startDateTime, DateTime(2026, 12, 4, 16, 0, 0));
      expect(event.endDateTime, DateTime(2026, 12, 4, 18, 0, 0));
      expect(event.formattedEventDate, '2026-12-04');

      // 3:40 PM: registration open, event NOT started, NOT ended
      final at340 = DateTime(2026, 12, 4, 15, 40);
      expect(event.isRegistrationOpen(now: at340), isTrue);
      expect(event.hasEnded(now: at340), isFalse);

      // 3:55 PM: registration closed, event NOT started, NOT ended
      final at355 = DateTime(2026, 12, 4, 15, 55);
      expect(event.isRegistrationOpen(now: at355), isFalse);
      expect(event.hasEnded(now: at355), isFalse);

      // 4:15 PM: registration closed, event ONGOING, NOT ended
      final at415 = DateTime(2026, 12, 4, 16, 15);
      expect(event.isRegistrationOpen(now: at415), isFalse);
      expect(event.isOngoing(now: at415), isTrue);
      expect(event.hasEnded(now: at415), isFalse);

      // 6:00 PM: actual event end datetime reached -> ended
      final at600 = DateTime(2026, 12, 4, 18, 0);
      expect(event.hasEnded(now: at600), isTrue);
    });
  });
}
