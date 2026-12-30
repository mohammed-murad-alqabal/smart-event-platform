import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../lib/app/local_app_data.dart';
import '../lib/core/database/database_constants.dart';
import '../lib/core/database/sqflite_local_database.dart';
import '../lib/features/attendance/data/services/qr_attendance_service.dart';
import '../test/helpers/organizer_scale_fixture.dart';

const _warmupCount = 5;
const _sampleCount = 30;
const _qrTargetMs = 3000.0;
const _recommendationsTargetMs = 5000.0;
const _deviceModel = String.fromEnvironment('benchmark_device_model');
const _gitSha = String.fromEnvironment('benchmark_git_sha');
const _gitTreeState = String.fromEnvironment(
  'benchmark_git_tree_state',
  defaultValue: 'unspecified',
);
const _physicalDeviceConfirmed = bool.fromEnvironment(
  'benchmark_physical_device_confirmed',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'NFR-02 measures local QR validation and recommendation calculation',
    (tester) async {
      expect(
        Platform.operatingSystem == 'android' ||
            Platform.operatingSystem == 'ios',
        isTrue,
        reason: 'Run on a physical Android or iOS phone.',
      );
      expect(kProfileMode, isTrue, reason: 'Run with flutter drive --profile.');
      expect(
        _physicalDeviceConfirmed,
        isTrue,
        reason: 'Confirm a physical phone before passing benchmark_physical_device_confirmed=true.',
      );
      expect(_deviceModel.trim(), isNotEmpty);

      final startedAtUtc = DateTime.now().toUtc().toIso8601String();
      final databaseName =
          'nfr02_benchmark_${DateTime.now().microsecondsSinceEpoch}.sqlite';
      final databasePath = p.join(await getDatabasesPath(), databaseName);
      await deleteDatabase(databasePath);
      final database = SqfliteLocalDatabase(databaseName: databaseName);
      await database.open();
      addTearDown(() async {
        await database.close();
        await deleteDatabase(databasePath);
      });
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(),
        ),
      );
      await tester.pump();

      final referenceTime = DateTime.now().toUtc();
      final fixture = await tester.runAsync(
        () => OrganizerScaleFixture.seed(
          database,
          participantCount: 500,
          sessionCount: 100,
          sessionsPerParticipant: 10,
          ratingsPerParticipant: 10,
          historicalSessionCount: 50,
          ticketStatus: 'issued',
          referenceTime: referenceTime,
          sessionStartOffset: const Duration(hours: 1),
          namespace: 'nfr02',
        ),
      );
      if (fixture == null) {
        throw StateError('تعذر تجهيز بيانات قياس NFR-02 على الجهاز.');
      }
      await tester.pump();
      final rawQr = 'smart-event://ticket?nonce=${fixture.ticketNonce(0)}';
      final sessionId = fixture.sessionId(fixture.historicalSessionCount);
      final qrService = QrAttendanceService(database, now: () => referenceTime);
      final localData = LocalAppData.testing(
        database,
        scopeUid: fixture.organizer.id,
      );
      final participantId = 'nfr02-user-0';
      final futureSessions = (await database.query(DatabaseConstants.sessions))
          .where((row) {
            return DateTime.parse(row['starts_at']! as String)
                .isAfter(referenceTime);
          })
          .toList(growable: false);
      expect(futureSessions, hasLength(50));
      final futureSessionIds = futureSessions
          .map((row) => row['id']! as String)
          .toSet();
      final allRatings = await database.query(DatabaseConstants.sessionRatings);
      expect(
        allRatings.any(
          (row) => futureSessionIds.contains(row['session_id']! as String),
        ),
        isFalse,
        reason: 'Only completed attended sessions are rated in this fixture.',
      );

      final preview = await qrService.preview(
        rawValue: rawQr,
        sessionId: sessionId,
        actor: fixture.organizer,
      );
      expect(preview.ticketId, 'nfr02-ticket-0');
      final initialRecommendations = await localData.recommendationsForUser(
        participantId,
      );
      expect(initialRecommendations, hasLength(5));
      expect(
        initialRecommendations.every(
          (session) => session.startsAt.isAfter(referenceTime),
        ),
        isTrue,
      );

      final qrParse = await _measure(tester, () async {
        final payload = TicketQrPayload.parse(rawQr);
        if (payload?.nonce != fixture.ticketNonce(0)) {
          throw StateError('QR parser returned an unexpected nonce.');
        }
      }, targetMs: _qrTargetMs);
      final qrPreview = await _measure(tester, () async {
        final result = await qrService.preview(
          rawValue: rawQr,
          sessionId: sessionId,
          actor: fixture.organizer,
        );
        if (result.ticketId != 'nfr02-ticket-0') {
          throw StateError('QR preview resolved an unexpected ticket.');
        }
      }, targetMs: _qrTargetMs);
      final recommendationCalculation = await _measure(tester, () async {
        final result = await localData.recommendationsForUser(participantId);
        if (result.length != 5) {
          throw StateError('Recommendation pipeline did not return top five.');
        }
      }, targetMs: _recommendationsTargetMs);

      final measurements = <String, Object>{
        'qr_payload_parse': qrParse,
        'qr_local_preview_validation': qrPreview,
        'recommendations_full_local_pipeline': recommendationCalculation,
      };
      final report = <String, Object>{
        'benchmark': 'NFR-02 QR and recommendations',
        'started_at_utc': startedAtUtc,
        'device_model': _deviceModel.trim(),
        'platform': Platform.operatingSystem,
        'runtime_version_raw': Platform.operatingSystemVersion,
        'physical_device_confirmed': _physicalDeviceConfirmed,
        'build_mode': 'profile',
        'git_sha': _gitSha.isEmpty ? 'unspecified' : _gitSha,
        'git_tree_state': _gitTreeState,
        'database_schema_version': DatabaseConstants.databaseVersion,
        'dataset': {
          'participants': fixture.participantCount,
          'events': 2,
          'registrations': fixture.participantCount * 2,
          'tickets': fixture.participantCount * 2,
          'current_event_issued_tickets': fixture.participantCount,
          'historical_event_used_tickets': fixture.participantCount,
          'sessions': fixture.sessionCount,
          'check_ins': fixture.expectedCheckIns,
          'ratings': fixture.expectedRatings,
          'historical_sessions': fixture.historicalSessionCount,
          'upcoming_sessions':
              fixture.sessionCount - fixture.historicalSessionCount,
          'recommendation_candidate_sessions': futureSessions.length,
          'future_sessions_with_peer_ratings': 0,
          'ratings_per_participant': fixture.ratingsPerParticipant,
          'recommendation_limit': 5,
        },
        'warmup_runs_per_operation': _warmupCount,
        'measured_runs_per_operation': _sampleCount,
        'percentile_method': 'nearest-rank',
        'targets_ms_p95': {
          'qr_payload_parse': _qrTargetMs,
          'qr_local_preview_validation': _qrTargetMs,
          'recommendations_full_local_pipeline': _recommendationsTargetMs,
        },
        'measurements': measurements,
        'scope_note': 'QR timing starts after the scanner has emitted a decoded payload; camera image capture/optical decode, local check-in write, organizer confirmation, and result UI are excluded. Recommendation timing includes local SQLite reads plus RecommendationEngine ranking; candidates have no direct peer ratings, so any Pearson signal comes only from ratings eligible after verified attendance and completed historical sessions with similar topics. The fixture deliberately plants 500 participant profiles in one synthetic SQLite database for workload only. This latency benchmark does not establish recommendation relevance or ranking quality and makes no network request.',
      };
      binding.reportData = {'nfr02_device_performance': report};
      // The integration driver also writes build/integration_response_data.json.
      // ignore: avoid_print
      print('NFR02_BENCHMARK_JSON:${jsonEncode(report)}');

      expect(
        qrParse['p95_ms'],
        lessThanOrEqualTo(_qrTargetMs),
        reason: 'QR payload parse p95 exceeded the NFR-02 target.',
      );
      expect(
        qrPreview['p95_ms'],
        lessThanOrEqualTo(_qrTargetMs),
        reason: 'QR local parse/preview p95 exceeded the NFR-02 target.',
      );
      expect(
        recommendationCalculation['p95_ms'],
        lessThanOrEqualTo(_recommendationsTargetMs),
        reason: 'Full local recommendation p95 exceeded the NFR-02 target.',
      );
    },
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

Future<Map<String, Object>> _measure(
  WidgetTester tester,
  Future<void> Function() operation, {
  required double targetMs,
}) async {
  for (var index = 0; index < _warmupCount; index++) {
    await operation();
    await tester.pump();
  }

  final samplesMs = <double>[];
  for (var index = 0; index < _sampleCount; index++) {
    final stopwatch = Stopwatch()..start();
    await operation();
    stopwatch.stop();
    samplesMs.add(stopwatch.elapsedMicroseconds / 1000.0);
    await tester.pump();
  }

  final p50 = _nearestRank(samplesMs, 0.50);
  final p95 = _nearestRank(samplesMs, 0.95);
  return {
    'samples_ms': samplesMs,
    'p50_ms': p50,
    'p95_ms': p95,
    'target_p95_ms': targetMs,
    'within_target': p95 <= targetMs,
  };
}

double _nearestRank(List<double> values, double percentile) {
  final sorted = List<double>.of(values)..sort();
  final rank = (percentile * sorted.length).ceil();
  return sorted[rank - 1];
}
