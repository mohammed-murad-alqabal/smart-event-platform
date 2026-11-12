import '../../../core/database/database_constants.dart';
import '../../auth/domain/entities/user.dart';
import '../../events/domain/entities/event.dart';
import '../../program/domain/entities/session.dart';
import '../../program/domain/entities/speaker.dart';
import 'organizer_management_service.dart';

final class OrganizerSessionMetrics {
  const OrganizerSessionMetrics({
    required this.sessionId,
    required this.sessionTitle,
    required this.speakerId,
    required this.speakerName,
    required this.uniqueAttendees,
    required this.checkInCount,
    required this.ratingCount,
    required this.averageRating,
    required this.ratingDistribution,
  });

  final String sessionId;
  final String sessionTitle;
  final String? speakerId;
  final String? speakerName;
  final int uniqueAttendees;
  final int checkInCount;
  final int ratingCount;
  final double averageRating;
  final Map<int, int> ratingDistribution;
}

/// Ratings attributed to a speaker are derived from ratings of their sessions;
/// the product does not collect a separate direct speaker rating.
final class OrganizerSpeakerMetrics {
  const OrganizerSpeakerMetrics({
    required this.speakerId,
    required this.speakerName,
    required this.sessionCount,
    required this.ratingCount,
    required this.averageRating,
    required this.ratingDistribution,
  });

  final String speakerId;
  final String speakerName;
  final int sessionCount;
  final int ratingCount;
  final double averageRating;
  final Map<int, int> ratingDistribution;
}

final class OrganizerEventReport {
  const OrganizerEventReport({
    required this.eventId,
    required this.eventTitle,
    required this.sessionCount,
    required this.registrationCount,
    required this.attendedParticipantCount,
    required this.attendanceCheckInCount,
    required this.attendees,
    this.filterFrom,
    this.filterToExclusive,
    this.ticketStatusFilter = 'all',
    this.ratingCount = 0,
    this.averageRating = 0,
    this.ratingDistribution = const <int, int>{},
    this.ticketStatusCounts = const <String, int>{},
    this.sessionMetrics = const <OrganizerSessionMetrics>[],
    this.speakerMetrics = const <OrganizerSpeakerMetrics>[],
  });

  final String eventId;
  final String eventTitle;
  final int sessionCount;
  final int registrationCount;
  final int attendedParticipantCount;
  final int attendanceCheckInCount;
  final List<OrganizerAttendee> attendees;
  final DateTime? filterFrom;
  final DateTime? filterToExclusive;
  final String ticketStatusFilter;
  final int ratingCount;
  final double averageRating;
  final Map<int, int> ratingDistribution;
  final Map<String, int> ticketStatusCounts;
  final List<OrganizerSessionMetrics> sessionMetrics;
  final List<OrganizerSpeakerMetrics> speakerMetrics;

  double get attendanceRate =>
      registrationCount == 0 ? 0 : attendedParticipantCount / registrationCount;

  String attendeesCsv() {
    final rows = <List<String>>[
      ['report_summary', 'value'],
      ['event_title', eventTitle],
      ['sessions', '$sessionCount'],
      ['registrations', '$registrationCount'],
      ['attended_participants', '$attendedParticipantCount'],
      ['attendance_check_ins', '$attendanceCheckInCount'],
      ['attendance_rate', attendanceRate.toStringAsFixed(4)],
      ['rating_count', '$ratingCount'],
      ['average_rating', averageRating.toStringAsFixed(2)],
      ..._ticketStatusRows(ticketStatusCounts),
      [],
      [
        'name',
        'email',
        'event',
        'registered_at',
        'ticket_status',
        'attended_sessions',
      ],
      ...attendees.map(
        (attendee) => [
          attendee.name,
          attendee.email,
          attendee.eventTitle,
          attendee.registeredAt.toIso8601String(),
          attendee.ticketStatus ?? 'missing',
          '${attendee.attendedSessions}',
        ],
      ),
    ];
    return rows.map((row) => row.map(_escape).join(',')).join('\n');
  }

  /// Excel-friendly UTF-8 CSV containing summary, ticket, session, speaker,
  /// and attendee records in one rectangular table.
  String detailedCsv() {
    const columns = <String>[
      'record_type',
      'event_id',
      'event_title',
      'metric',
      'value',
      'session_id',
      'session_title',
      'speaker_id',
      'speaker_name',
      'unique_attendees',
      'check_in_count',
      'rating_count',
      'average_rating',
      'stars_1',
      'stars_2',
      'stars_3',
      'stars_4',
      'stars_5',
      'attendee_name',
      'attendee_email',
      'registered_at',
      'ticket_status',
      'attended_sessions',
    ];
    final rows = <List<String>>[columns.map(_escape).toList()];

    void addRow(Map<String, String> values) {
      rows.add(columns.map((column) => _escape(values[column] ?? '')).toList());
    }

    void addSummary(String metric, String value) {
      addRow({
        'record_type': 'summary',
        'event_id': eventId,
        'event_title': eventTitle,
        'metric': metric,
        'value': value,
      });
    }

    addSummary('session_count', '$sessionCount');
    addSummary('registration_count', '$registrationCount');
    addSummary('attended_unique_participants', '$attendedParticipantCount');
    addSummary('attendance_check_ins', '$attendanceCheckInCount');
    addSummary('attendance_rate', attendanceRate.toStringAsFixed(4));
    addSummary('filter_from_utc', _formatExportDate(filterFrom));
    addSummary('filter_to_exclusive_utc', _formatExportDate(filterToExclusive));
    addSummary('ticket_status_filter', ticketStatusFilter);
    addSummary('rating_count', '$ratingCount');
    addSummary(
      'average_rating',
      ratingCount == 0 ? '' : averageRating.toStringAsFixed(2),
    );
    addSummary(
      'local_scope',
      'SQLite المحلية لهذا الحساب/الجهاز؛ ليست إجمالاً سحابياً.',
    );
    addSummary(
      'speaker_rating_basis',
      'مشتق من تقييمات الجلسات المرتبطة بالمتحدث.',
    );

    for (final status in const [
      'issued',
      'used',
      'expired',
      'cancelled',
      'missing',
    ]) {
      addRow({
        'record_type': 'ticket_status',
        'event_id': eventId,
        'event_title': eventTitle,
        'metric': status,
        'value': '${ticketStatusCounts[status] ?? 0}',
      });
    }

    for (final metrics in sessionMetrics) {
      addRow({
        'record_type': 'session',
        'event_id': eventId,
        'event_title': eventTitle,
        'metric': 'ratings_by_session',
        'session_id': metrics.sessionId,
        'session_title': metrics.sessionTitle,
        'speaker_id': metrics.speakerId ?? '',
        'speaker_name': metrics.speakerName ?? '',
        'unique_attendees': '${metrics.uniqueAttendees}',
        'check_in_count': '${metrics.checkInCount}',
        'rating_count': '${metrics.ratingCount}',
        'average_rating': metrics.ratingCount == 0
            ? ''
            : metrics.averageRating.toStringAsFixed(2),
        for (var stars = 1; stars <= 5; stars++)
          'stars_$stars': '${metrics.ratingDistribution[stars] ?? 0}',
      });
    }

    for (final metrics in speakerMetrics) {
      addRow({
        'record_type': 'speaker',
        'event_id': eventId,
        'event_title': eventTitle,
        'metric': 'linked_session_count',
        'value': '${metrics.sessionCount}',
        'speaker_id': metrics.speakerId,
        'speaker_name': metrics.speakerName,
        'rating_count': '${metrics.ratingCount}',
        'average_rating': metrics.ratingCount == 0
            ? ''
            : metrics.averageRating.toStringAsFixed(2),
        for (var stars = 1; stars <= 5; stars++)
          'stars_$stars': '${metrics.ratingDistribution[stars] ?? 0}',
      });
    }

    for (final attendee in attendees) {
      addRow({
        'record_type': 'attendee',
        'event_id': eventId,
        'event_title': eventTitle,
        'attendee_name': attendee.name,
        'attendee_email': attendee.email,
        'registered_at': attendee.registeredAt.toUtc().toIso8601String(),
        'ticket_status': attendee.ticketStatus ?? 'missing',
        'attended_sessions': '${attendee.attendedSessions}',
      });
    }

    return '\uFEFF${rows.map((row) => row.join(',')).join('\r\n')}';
  }

  String summaryCsv() => [
    ['metric', 'value'].map(_escape).join(','),
    ['event_title', eventTitle].map(_escape).join(','),
    ['sessions', '$sessionCount'].map(_escape).join(','),
    ['registrations', '$registrationCount'].map(_escape).join(','),
    [
      'attended_participants',
      '$attendedParticipantCount',
    ].map(_escape).join(','),
    ['attendance_check_ins', '$attendanceCheckInCount'].map(_escape).join(','),
    [
      'attendance_rate',
      attendanceRate.toStringAsFixed(4),
    ].map(_escape).join(','),
    ['rating_count', '$ratingCount'].map(_escape).join(','),
    ['average_rating', averageRating.toStringAsFixed(2)].map(_escape).join(','),
    ..._ticketStatusRows(ticketStatusCounts)
        .map((row) => row.map(_escape).join(',')),
  ].join('\n');

  static List<List<String>> _ticketStatusRows(Map<String, int> counts) => [
    for (final status in const [
      'issued',
      'used',
      'expired',
      'cancelled',
      'missing',
    ])
      ['ticket_status_$status', '${counts[status] ?? 0}'],
  ];

  static final RegExp _spreadsheetFormulaPrefix = RegExp(
    r'^[\u0000-\u0020]*[=+\-@]',
  );

  static String _escape(String value) {
    final safeValue = _spreadsheetFormulaPrefix.hasMatch(value)
        ? "'$value"
        : value;
    final escaped = safeValue.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String _formatExportDate(DateTime? value) =>
      value?.toUtc().toIso8601String() ?? '';
}

final class OrganizerReportFilter {
  const OrganizerReportFilter({
    required this.eventId,
    this.from,
    this.to,
    this.ticketStatus = 'all',
  });

  final String eventId;
  final DateTime? from;
  final DateTime? to;
  final String ticketStatus;

  @override
  bool operator ==(Object other) =>
      other is OrganizerReportFilter &&
      other.eventId == eventId &&
      other.from == from &&
      other.to == to &&
      other.ticketStatus == ticketStatus;

  @override
  int get hashCode => Object.hash(eventId, from, to, ticketStatus);
}

final class OrganizerOperationalSummary {
  const OrganizerOperationalSummary({
    required this.totalEvents,
    required this.upcomingEvents,
    required this.totalRegistrations,
    required this.totalCheckIns,
    required this.lowCapacityEvents,
    this.totalUniqueParticipants = 0,
    this.ratingCount = 0,
    this.averageRating = 0,
    this.ratingDistribution = const <int, int>{},
    this.ticketStatusCounts = const <String, int>{},
  });

  final int totalEvents;
  final List<Event> upcomingEvents;
  final int totalRegistrations;
  final int totalCheckIns;
  final List<Event> lowCapacityEvents;
  final int totalUniqueParticipants;
  final int ratingCount;
  final double averageRating;
  final Map<int, int> ratingDistribution;
  final Map<String, int> ticketStatusCounts;
}

final class OrganizerReportService {
  const OrganizerReportService(this.management);

  final OrganizerManagementService management;

  Future<OrganizerEventReport> eventReport({
    required User actor,
    required String eventId,
    DateTime? from,
    DateTime? to,
    String ticketStatus = 'all',
  }) async {
    final events = await management.listEvents(actor);
    final event = events.where((item) => item.id == eventId).firstOrNull;
    if (event == null) {
      throw const OrganizerCrudFailure(
        'لا تملك صلاحية إنشاء تقرير لهذه الفعالية.',
      );
    }
    final allAttendees = await management.listAttendees(
      actor: actor,
      eventId: eventId,
    );
    final attendees = allAttendees.where((attendee) {
      final afterFrom = from == null || !attendee.registeredAt.isBefore(from);
      final beforeTo = to == null || attendee.registeredAt.isBefore(to);
      final statusMatches =
          ticketStatus == 'all' || attendee.ticketStatus == ticketStatus;
      return afterFrom && beforeTo && statusMatches;
    }).toList();
    final sessions = await management.listSessions(
      actor: actor,
      eventId: eventId,
    );
    final speakers = await management.listSpeakers(
      actor: actor,
      eventId: eventId,
    );
    final sessionMetrics = await _sessionMetrics(
      sessions: sessions,
      speakers: speakers,
      attendees: attendees,
    );
    final ratingDistribution = _mergeDistributions(
      sessionMetrics.map((metrics) => metrics.ratingDistribution),
    );
    final ratingCount = _distributionCount(ratingDistribution);
    final speakerMetrics = _speakerMetrics(sessions, speakers, sessionMetrics);
    final checkIns = sessionMetrics.fold<int>(
      0,
      (total, metrics) => total + metrics.checkInCount,
    );

    return OrganizerEventReport(
      eventId: event.id,
      eventTitle: event.title,
      sessionCount: sessions.length,
      registrationCount: attendees.length,
      attendedParticipantCount: attendees
          .where((item) => item.hasAttended)
          .map((item) => item.userId)
          .toSet()
          .length,
      attendanceCheckInCount: checkIns,
      attendees: attendees,
      filterFrom: from,
      filterToExclusive: to,
      ticketStatusFilter: ticketStatus,
      ratingCount: ratingCount,
      averageRating: _averageRating(ratingDistribution),
      ratingDistribution: ratingDistribution,
      ticketStatusCounts: _ticketStatusCounts(attendees),
      sessionMetrics: sessionMetrics,
      speakerMetrics: speakerMetrics,
    );
  }

  Future<OrganizerOperationalSummary> operationalSummary({
    required User actor,
    DateTime? now,
  }) async {
    final current = now ?? DateTime.now().toUtc();
    final events = await management.listEvents(actor);
    final attendees = await management.listAttendees(actor: actor);
    final upcoming = events
        .where(
          (event) =>
              event.startsAt.isAfter(current) && event.status == 'active',
        )
        .toList();
    final registrationsByEvent = <String, int>{};
    final checkIns = attendees.fold<int>(0, (total, attendee) {
      registrationsByEvent[attendee.eventId] =
          (registrationsByEvent[attendee.eventId] ?? 0) + 1;
      return total + attendee.attendedSessions;
    });
    final lowCapacity = events.where((event) {
      final registrations = registrationsByEvent[event.id] ?? 0;
      final remaining = event.capacity - registrations;
      return event.status == 'active' && remaining <= 5;
    }).toList();

    final sessions = await _queryForIds(
      DatabaseConstants.sessions,
      'event_id',
      events.map((event) => event.id).toSet(),
    );
    final sessionIds = sessions.map((row) => row['id']! as String).toSet();
    final ratings = await _queryForIds(
      DatabaseConstants.sessionRatings,
      'session_id',
      sessionIds,
    );
    final distribution = _ratingDistributionFromRows(ratings);

    return OrganizerOperationalSummary(
      totalEvents: events.length,
      upcomingEvents: upcoming,
      totalRegistrations: attendees.length,
      totalCheckIns: checkIns,
      lowCapacityEvents: lowCapacity,
      totalUniqueParticipants: attendees
          .where((attendee) => attendee.hasAttended)
          .map((attendee) => attendee.userId)
          .toSet()
          .length,
      ratingCount: _distributionCount(distribution),
      averageRating: _averageRating(distribution),
      ratingDistribution: distribution,
      ticketStatusCounts: _ticketStatusCounts(attendees),
    );
  }

  Future<List<OrganizerSessionMetrics>> _sessionMetrics({
    required List<Session> sessions,
    required List<Speaker> speakers,
    required List<OrganizerAttendee> attendees,
  }) async {
    final sessionIds = sessions.map((session) => session.id).toSet();
    final attendeeByTicket = {
      for (final attendee in attendees)
        if (attendee.ticketId != null) attendee.ticketId!: attendee,
    };
    final checkInsBySession = {for (final id in sessionIds) id: 0};
    final attendeesBySession = {for (final id in sessionIds) id: <String>{}};
    final distributionsBySession = {
      for (final id in sessionIds) id: _emptyRatingDistribution(),
    };

    final attendanceRows = await _queryForIds(
      DatabaseConstants.attendance,
      'session_id',
      sessionIds,
    );
    for (final row in attendanceRows) {
      final sessionId = row['session_id']! as String;
      final ticketId = row['ticket_id']! as String;
      final attendee = attendeeByTicket[ticketId];
      if (attendee == null) continue;
      checkInsBySession[sessionId] = (checkInsBySession[sessionId] ?? 0) + 1;
      attendeesBySession[sessionId]!.add(attendee.userId);
    }

    final ratingRows = await _queryForIds(
      DatabaseConstants.sessionRatings,
      'session_id',
      sessionIds,
    );
    final selectedUserIds = attendees
        .map((attendee) => attendee.userId)
        .toSet();
    for (final row in ratingRows) {
      final sessionId = row['session_id']! as String;
      final userId = row['user_id']! as String;
      if (!selectedUserIds.contains(userId) ||
          !(attendeesBySession[sessionId]?.contains(userId) ?? false)) {
        continue;
      }
      final stars = row['stars']! as int;
      final distribution = distributionsBySession[sessionId];
      if (distribution == null || !distribution.containsKey(stars)) continue;
      distribution[stars] = distribution[stars]! + 1;
    }

    final speakersById = {for (final speaker in speakers) speaker.id: speaker};
    return sessions
        .map((session) {
          final distribution = Map<int, int>.unmodifiable(
            distributionsBySession[session.id] ?? _emptyRatingDistribution(),
          );
          return OrganizerSessionMetrics(
            sessionId: session.id,
            sessionTitle: session.title,
            speakerId: session.speakerId,
            speakerName: speakersById[session.speakerId]?.name,
            uniqueAttendees: attendeesBySession[session.id]?.length ?? 0,
            checkInCount: checkInsBySession[session.id] ?? 0,
            ratingCount: _distributionCount(distribution),
            averageRating: _averageRating(distribution),
            ratingDistribution: distribution,
          );
        })
        .toList(growable: false);
  }

  List<OrganizerSpeakerMetrics> _speakerMetrics(
    List<Session> sessions,
    List<Speaker> speakers,
    List<OrganizerSessionMetrics> sessionMetrics,
  ) {
    final metricsBySession = {
      for (final metrics in sessionMetrics) metrics.sessionId: metrics,
    };
    final accumulators = <String, _RatingAccumulator>{};
    for (final session in sessions) {
      final speakerId = session.speakerId;
      if (speakerId == null) continue;
      final accumulator = accumulators.putIfAbsent(
        speakerId,
        _RatingAccumulator.new,
      );
      accumulator.sessionCount++;
      final metrics = metricsBySession[session.id];
      if (metrics == null) continue;
      for (final stars in _starValues) {
        accumulator.add(stars, metrics.ratingDistribution[stars] ?? 0);
      }
    }
    final speakersById = {for (final speaker in speakers) speaker.id: speaker};
    return accumulators.entries
        .where((entry) => speakersById.containsKey(entry.key))
        .map((entry) {
          final accumulator = entry.value;
          return OrganizerSpeakerMetrics(
            speakerId: entry.key,
            speakerName: speakersById[entry.key]!.name,
            sessionCount: accumulator.sessionCount,
            ratingCount: accumulator.count,
            averageRating: accumulator.average,
            ratingDistribution: Map<int, int>.unmodifiable(
              accumulator.distribution,
            ),
          );
        })
        .toList(growable: false);
  }

  Future<List<Map<String, Object?>>> _queryForIds(
    String table,
    String column,
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const [];
    final orderedIds = ids.toList(growable: false);
    final rows = <Map<String, Object?>>[];
    for (var offset = 0; offset < orderedIds.length; offset += 900) {
      final batch = orderedIds.skip(offset).take(900).toList(growable: false);
      rows.addAll(
        await management.database.query(
          table,
          where: '$column IN (${List.filled(batch.length, '?').join(', ')})',
          whereArgs: batch,
        ),
      );
    }
    return rows;
  }

  static Map<String, int> _ticketStatusCounts(
    Iterable<OrganizerAttendee> attendees,
  ) {
    final counts = <String, int>{
      'issued': 0,
      'used': 0,
      'expired': 0,
      'cancelled': 0,
      'missing': 0,
    };
    for (final attendee in attendees) {
      final status = attendee.ticketStatus ?? 'missing';
      counts[status] = (counts[status] ?? 0) + 1;
    }
    return Map<String, int>.unmodifiable(counts);
  }

  static Map<int, int> _ratingDistributionFromRows(
    Iterable<Map<String, Object?>> rows,
  ) {
    final distribution = _emptyRatingDistribution();
    for (final row in rows) {
      final stars = row['stars']! as int;
      if (distribution.containsKey(stars)) {
        distribution[stars] = distribution[stars]! + 1;
      }
    }
    return Map<int, int>.unmodifiable(distribution);
  }

  static Map<int, int> _mergeDistributions(
    Iterable<Map<int, int>> distributions,
  ) {
    final merged = _emptyRatingDistribution();
    for (final distribution in distributions) {
      for (final stars in _starValues) {
        merged[stars] = merged[stars]! + (distribution[stars] ?? 0);
      }
    }
    return Map<int, int>.unmodifiable(merged);
  }

  static Map<int, int> _emptyRatingDistribution() => {
    for (final stars in _starValues) stars: 0,
  };

  static int _distributionCount(Map<int, int> distribution) =>
      distribution.values.fold<int>(0, (total, count) => total + count);

  static double _averageRating(Map<int, int> distribution) {
    final count = _distributionCount(distribution);
    if (count == 0) return 0;
    final total = distribution.entries.fold<int>(
      0,
      (sum, entry) => sum + entry.key * entry.value,
    );
    return total / count;
  }

  static const _starValues = [1, 2, 3, 4, 5];
}

final class _RatingAccumulator {
  final distribution = OrganizerReportService._emptyRatingDistribution();
  int sessionCount = 0;

  int get count =>
      distribution.values.fold<int>(0, (total, value) => total + value);

  double get average {
    final total = distribution.entries.fold<int>(
      0,
      (sum, entry) => sum + entry.key * entry.value,
    );
    return count == 0 ? 0 : total / count;
  }

  void add(int stars, int amount) {
    if (distribution.containsKey(stars)) {
      distribution[stars] = distribution[stars]! + amount;
    }
  }
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
