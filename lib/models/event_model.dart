class EventModel {
  final int id;
  final String title;
  final String description;
  final String venue;
  final String eventDate;
  final String startTime;
  final String endTime;
  final String? registrationStart;
  final String? registrationEnd;
  final int? maxParticipants;
  final int? remainingSlots;
  final int currentRegisteredCount;
  final int lateGracePeriodMinutes;
  final bool walkInAllowed;
  final String status;
  final String? userRegistrationStatus;
  final int? userWaitingPosition;

  final String category;
  final String? coverImagePath;
  final String targetAudienceType;
  final List<String> targetCourses;
  final List<String> targetYearLevels;
  final List<String> targetSections;
  final List<Map<String, dynamic>> targetRules;
  final bool sendAnnouncement;

  EventModel({
    required this.id,
    required this.title,
    required this.description,
    required this.venue,
    required this.eventDate,
    required this.startTime,
    required this.endTime,
    this.registrationStart,
    this.registrationEnd,
    this.maxParticipants,
    this.remainingSlots,
    required this.currentRegisteredCount,
    required this.lateGracePeriodMinutes,
    required this.walkInAllowed,
    required this.status,
    this.userRegistrationStatus,
    this.userWaitingPosition,
    this.category = 'General',
    this.coverImagePath,
    this.targetAudienceType = 'all',
    this.targetCourses = const [],
    this.targetYearLevels = const [],
    this.targetSections = const [],
    this.targetRules = const [],
    this.sendAnnouncement = true,
  });

  factory EventModel.fromJson(Map<String, dynamic> json) {
    return EventModel(
      id: json['id'] ?? 0,
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      venue: json['venue'] ?? '',
      eventDate: json['event_date'] ?? '',
      startTime: json['start_time'] ?? '',
      endTime: json['end_time'] ?? '',
      registrationStart: json['registration_start']?.toString(),
      registrationEnd: json['registration_end']?.toString(),
      maxParticipants: json['max_participants'],
      remainingSlots: json['remaining_slots'],
      currentRegisteredCount: json['current_registered_count'] ?? 0,
      lateGracePeriodMinutes: json['late_grace_period_minutes'] ?? 15,
      walkInAllowed:
          json['walk_in_allowed'] == true || json['walk_in_allowed'] == 1,
      status: json['status'] ?? 'published',
      userRegistrationStatus: json['user_registration_status'],
      userWaitingPosition: json['user_waiting_position'],
      category: json['category'] ?? 'General',
      coverImagePath: json['cover_image_path'],
      targetAudienceType: json['target_audience_type'] ?? 'all',
      targetCourses: (json['target_courses'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      targetYearLevels: (json['target_year_levels'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      targetSections: (json['target_sections'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      targetRules: (json['target_rules'] as List?)
              ?.map((e) => Map<String, dynamic>.from(e as Map))
              .toList() ??
          const [],
      sendAnnouncement: json['send_announcement'] == null
          ? true
          : (json['send_announcement'] == true ||
              json['send_announcement'] == 1),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'venue': venue,
      'event_date': eventDate,
      'start_time': startTime,
      'end_time': endTime,
      if (registrationStart != null) 'registration_start': registrationStart,
      if (registrationEnd != null) 'registration_end': registrationEnd,
      'max_participants': maxParticipants,
      'remaining_slots': remainingSlots,
      'current_registered_count': currentRegisteredCount,
      'late_grace_period_minutes': lateGracePeriodMinutes,
      'walk_in_allowed': walkInAllowed,
      'status': status,
      if (userRegistrationStatus != null)
        'user_registration_status': userRegistrationStatus,
      if (userWaitingPosition != null)
        'user_waiting_position': userWaitingPosition,
      'category': category,
      if (coverImagePath != null) 'cover_image_path': coverImagePath,
      'target_audience_type': targetAudienceType,
      'target_courses': targetCourses,
      'target_year_levels': targetYearLevels,
      'target_sections': targetSections,
      'target_rules': targetRules,
      'send_announcement': sendAnnouncement,
    };
  }

  bool get isRegistered => userRegistrationStatus == 'registered';
  bool get isWaitingList => userRegistrationStatus == 'waiting_list';

  static final RegExp _plainDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _offsetPattern = RegExp(r'(Z|[+-]\d{2}:?\d{2})$', caseSensitive: false);

  /// Parses an `event_date` value (`YYYY-MM-DD`, UTC-shifted ISO-8601 from
  /// Laravel date casting, or offset-aware ISO-8601) into a calendar-date
  /// [DateTime] without shifting Philippine (+08:00) midnight backward to UTC.
  static DateTime? parseEventDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final plainMatch = _plainDatePattern.firstMatch(trimmed);
    if (plainMatch != null) {
      final year = int.parse(plainMatch.group(1)!);
      final month = int.parse(plainMatch.group(2)!);
      final day = int.parse(plainMatch.group(3)!);
      return DateTime(year, month, day);
    }

    final normalized = trimmed.contains(' ') && !trimmed.contains('T')
        ? trimmed.replaceFirst(' ', 'T')
        : trimmed;
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return null;

    if (_offsetPattern.hasMatch(trimmed)) {
      final manila = parsed.toUtc().add(const Duration(hours: 8));
      return DateTime(manila.year, manila.month, manila.day);
    }

    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  /// Formats any `event_date` representation as a canonical `YYYY-MM-DD` string.
  static String formatEventDate(String? raw) {
    final parsed = parseEventDate(raw);
    if (parsed != null) {
      final y = parsed.year.toString().padLeft(4, '0');
      final m = parsed.month.toString().padLeft(2, '0');
      final d = parsed.day.toString().padLeft(2, '0');
      return '$y-$m-$d';
    }
    return raw?.split('T').first.trim() ?? '';
  }

  DateTime? get eventDateParsed => parseEventDate(eventDate);
  String get formattedEventDate => formatEventDate(eventDate);

  DateTime? _combineDateAndTime(String timeRaw) {
    if (eventDate.isEmpty || timeRaw.isEmpty) return null;
    try {
      final parsedDate = parseEventDate(eventDate);
      if (parsedDate == null) return null;
      final timeClean = timeRaw.trim();
      final timeParts = timeClean.split(':');
      final hour = timeParts.isNotEmpty ? (int.tryParse(timeParts[0]) ?? 0) : 0;
      final minute = timeParts.length > 1 ? (int.tryParse(timeParts[1]) ?? 0) : 0;
      final second =
          timeParts.length > 2 ? (int.tryParse(timeParts[2].split('.').first) ?? 0) : 0;
      return DateTime(
        parsedDate.year,
        parsedDate.month,
        parsedDate.day,
        hour,
        minute,
        second,
      );
    } catch (_) {
      return null;
    }
  }

  DateTime? get startDateTime => _combineDateAndTime(startTime);

  DateTime? get endDateTime => _combineDateAndTime(endTime);

  bool hasStarted({DateTime? now}) {
    final start = startDateTime;
    if (start == null) return false;
    final current = now ?? DateTime.now();
    return !current.isBefore(start);
  }

  bool isOngoing({DateTime? now}) {
    final s = status.trim().toLowerCase();
    if (s == 'completed' || s == 'ended' || s == 'cancelled' || s == 'draft') {
      return false;
    }
    final start = startDateTime;
    final end = endDateTime;
    if (start == null || end == null) return false;
    final current = now ?? DateTime.now();
    return !current.isBefore(start) && current.isBefore(end);
  }

  bool hasEnded({DateTime? now}) {
    final s = status.trim().toLowerCase();
    if (s == 'completed' || s == 'ended') return true;
    final end = endDateTime;
    if (end != null) {
      final current = now ?? DateTime.now();
      return !current.isBefore(end);
    }
    return false;
  }

  bool get isEnded => hasEnded();

  /// Parses either a naive local timestamp (`YYYY-MM-DD HH:MM:SS`) or an
  /// offset-aware ISO-8601 timestamp (`...Z`, `...+08:00`) into an `Asia/Manila`
  /// wall-clock [DateTime].
  static DateTime? parseTimestamp(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.contains(' ') && !trimmed.contains('T')
        ? trimmed.replaceFirst(' ', 'T')
        : trimmed;
    final parsed = DateTime.tryParse(normalized);
    if (parsed == null) return null;
    if (_offsetPattern.hasMatch(trimmed)) {
      final manila = parsed.toUtc().add(const Duration(hours: 8));
      return DateTime(
        manila.year,
        manila.month,
        manila.day,
        manila.hour,
        manila.minute,
        manila.second,
        manila.millisecond,
        manila.microsecond,
      );
    }
    return DateTime(
      parsed.year,
      parsed.month,
      parsed.day,
      parsed.hour,
      parsed.minute,
      parsed.second,
      parsed.millisecond,
      parsed.microsecond,
    );
  }

  /// Formats any timestamp string into canonical `Asia/Manila` `YYYY-MM-DD HH:MM:SS`.
  static String formatTimestamp(dynamic raw, {String emptyFallback = ''}) {
    if (raw == null) return emptyFallback;
    final str = raw.toString().trim();
    if (str.isEmpty) return emptyFallback;
    final parsed = parseTimestamp(str);
    if (parsed != null) {
      final y = parsed.year.toString().padLeft(4, '0');
      final m = parsed.month.toString().padLeft(2, '0');
      final d = parsed.day.toString().padLeft(2, '0');
      final hh = parsed.hour.toString().padLeft(2, '0');
      final mm = parsed.minute.toString().padLeft(2, '0');
      final ss = parsed.second.toString().padLeft(2, '0');
      return '$y-$m-$d $hh:$mm:$ss';
    }
    return str.replaceAll('T', ' ').split('.').first;
  }

  DateTime? get registrationStartDateTime => parseTimestamp(registrationStart);
  DateTime? get registrationEndDateTime => parseTimestamp(registrationEnd);

  /// Strictly before [registrationStartDateTime]; exact opening instant returns false.
  bool isBeforeRegistrationStart({DateTime? now}) {
    final start = registrationStartDateTime;
    if (start == null) return false;
    final current = now ?? DateTime.now();
    return current.isBefore(start);
  }

  /// Strictly after [registrationEndDateTime]; exact closing instant returns false.
  bool isAfterRegistrationEnd({DateTime? now}) {
    final end = registrationEndDateTime;
    if (end == null) return false;
    final current = now ?? DateTime.now();
    return current.isAfter(end);
  }

  /// Inclusive registration window check (`start <= now <= end`).
  bool isRegistrationOpen({DateTime? now}) {
    return !isBeforeRegistrationStart(now: now) &&
        !isAfterRegistrationEnd(now: now);
  }

  String get audienceSummary {
    if (targetAudienceType == 'course') {
      return targetCourses.isEmpty
          ? 'Specific Courses'
          : 'Course: ${targetCourses.join(", ")}';
    } else if (targetAudienceType == 'year_level') {
      return targetYearLevels.isEmpty
          ? 'Specific Year Levels'
          : 'Year: ${targetYearLevels.join(", ")}';
    } else if (targetAudienceType == 'custom') {
      if (targetRules.isNotEmpty) {
        final rulesFormatted = targetRules
            .map((r) {
              final c = r['course']?.toString() ?? '';
              final y = r['year_level']?.toString() ?? '';
              if (c.isNotEmpty && y.isNotEmpty) return '$c ($y)';
              return c.isNotEmpty ? c : y;
            })
            .where((s) => s.isNotEmpty)
            .join(', ');
        if (rulesFormatted.isNotEmpty) return rulesFormatted;
      }
      final parts = <String>[];
      if (targetCourses.isNotEmpty) parts.add(targetCourses.join(', '));
      if (targetYearLevels.isNotEmpty) parts.add(targetYearLevels.join(', '));
      return parts.isEmpty ? 'Custom Audience' : parts.join(' · ');
    }
    return 'All Students';
  }
}
