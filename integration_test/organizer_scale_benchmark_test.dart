import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../lib/core/database/database_constants.dart';
import '../lib/core/database/sqflite_local_database.dart';
import '../lib/features/organizer/domain/organizer_management_service.dart';
import '../lib/features/organizer/domain/organizer_report_service.dart';
import '../lib/features/reports/domain/local_reports_service.dart';
import '../test/helpers/organizer_scale_fixture.dart';

const _warmupCount = 5;
const _sampleCount = 30;
const _deviceModel = String.fromEnvironment('benchmark_device_model');
const _gitSha = String.fromEnvironment('benchmark_git_sha');
const _physicalDeviceConfirmed = bool.fromEnvironment(
  'benchmark_physical_device_confirmed',
);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'NFR-05 measures real SQLite organizer/report operations on a mobile device',
    (_) async {
      expect(
        Platform.operatingSystem == 'android' ||
            Platform.operatingSystem == 'ios',
        isTrue,
        reason: 'Run this benchmark on a physical Android or iOS device.',
      );
      expect(kProfileMode, isTrue, reason: 'Run with flutter drive --profile.');
      expect(
        _physicalDeviceConfirmed,
        isTrue,
        reason: 'Only run on a physical phone; pass --dart-define=benchmark_physical_device_confirmed=true after checking the device.',
      );
      expect(
        _deviceModel.trim().isNotEmpty,
        isTrue,
        reason:
            'Pass --dart-define=benchmark_device_model="Model (OS version)".',
      );

      final benchmarkStartedAtUtc = DateTime.now().toUtc().toIso8601String();
      final databaseName =
          'nfr05_benchmark_${DateTime.now().microsecondsSinceEpoch}.sqlite';
      final databasePath = p.join(await getDatabasesPath(), databaseName);
      await deleteDatabase(databasePath);
      final database = SqfliteLocalDatabase(databaseName: databaseName);
      await database.open();
      addTearDown(() async {
        await database.close();
        await deleteDatabase(databasePath);
      });

      final fixture = await OrganizerScaleFixture.seed(database);
      final management = OrganizerManagementService(database);
      final organizerReports = OrganizerReportService(management);
      final localReports = LocalReportsService(database);

      final initialAttendees = await management.listAttendees(
        actor: fixture.organizer,
        eventId: fixture.eventId,
      );
      expect(initialAttendees, hasLength(fixture.participantCount));

      final measurements = <String, Map<String, Object>>{};
      final operations = <String, Future<void> Function()>{
        'organizer_list_attendees': () async {
          await management.listAttendees(
            actor: fixture.organizer,
            eventId: fixture.eventId,
          );
        },
        'organizer_attendance_log': () async {
          await management.listAttendanceLog(
            actor: fixture.organizer,
            eventId: fixture.eventId,
          );
        },
        'organizer_event_report': () async {
          await organizerReports.eventReport(
            actor: fixture.organizer,
            eventId: fixture.eventId,
          );
        },
        'organizer_operational_summary': () async {
          await organizerReports.operationalSummary(
            actor: fixture.organizer,
            now: DateTime.utc(2026, 1, 1),
          );
        },
        'local_event_report': () async {
          await localReports.eventReport(
            actor: fixture.organizer,
            eventId: fixture.eventId,
          );
        },
      };

      for (final entry in operations.entries) {
        measurements[entry.key] = await _measure(entry.value);
      }

      final organizerReport = await organizerReports.eventReport(
        actor: fixture.organizer,
        eventId: fixture.eventId,
      );
      expect(organizerReport.registrationCount, fixture.participantCount);
      expect(organizerReport.sessionCount, fixture.sessionCount);
      expect(organizerReport.attendanceCheckInCount, fixture.expectedCheckIns);
      expect(organizerReport.ratingCount, fixture.participantCount);

      final localReport = await localReports.eventReport(
        actor: fixture.organizer,
        eventId: fixture.eventId,
      );
      expect(localReport.attendedParticipantCount, fixture.participantCount);
      expect(localReport.attendanceCheckInCount, fixture.expectedCheckIns);
      expect(localReport.averageRating, 3);

      final report = <String, Object>{
        'benchmark': 'NFR-05 SQLite scale',
        'started_at_utc': benchmarkStartedAtUtc,
        'device_model': _deviceModel.trim(),
        'platform': Platform.operatingSystem,
        'runtime_version_raw': Platform.operatingSystemVersion,
        'physical_device_confirmed': _physicalDeviceConfirmed,
        'build_mode': 'profile',
        'git_sha': _gitSha.isEmpty ? 'unspecified' : _gitSha,
        'database_schema_version': DatabaseConstants.databaseVersion,
        'dataset': {
          'participants': fixture.participantCount,
          'sessions': fixture.sessionCount,
          'check_ins': fixture.expectedCheckIns,
          'ratings': fixture.participantCount,
        },
        'warmup_runs_per_operation': _warmupCount,
        'measured_runs_per_operation': _sampleCount,
        'percentile_method': 'nearest-rank',
        'measurements': measurements,
        'note': 'Durations cover local service calls after fixture creation; no network or Firebase calls.',
      };
      binding.reportData = {'nfr05_device_benchmark': report};
      // The integration driver also stores this map in build/integration_response_data.json.
      // ignore: avoid_print
      print('NFR05_BENCHMARK_JSON:${jsonEncode(report)}');
    },
    timeout: const Timeout(Duration(minutes: 20)),
  );
}

Future<Map<String, Object>> _measure(Future<void> Function() operation) async {
  for (var index = 0; index < _warmupCount; index++) {
    await operation();
  }

  final samplesMs = <double>[];
  for (var index = 0; index < _sampleCount; index++) {
    final stopwatch = Stopwatch()..start();
    await operation();
    stopwatch.stop();
    samplesMs.add(stopwatch.elapsedMicroseconds / 1000.0);
  }

  return {
    'samples_ms': samplesMs,
    'p50_ms': _nearestRank(samplesMs, 0.50),
    'p95_ms': _nearestRank(samplesMs, 0.95),
  };
}

double _nearestRank(List<double> values, double percentile) {
  final sorted = List<double>.of(values)..sort();
  final rank = (percentile * sorted.length).ceil();
  return sorted[rank - 1];
}
