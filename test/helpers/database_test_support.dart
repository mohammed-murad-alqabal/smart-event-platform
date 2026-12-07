import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../lib/core/database/sqflite_local_database.dart';

Future<SqfliteLocalDatabase> openTestDatabase() async {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  final database = SqfliteLocalDatabase(databasePath: ':memory:');
  await database.open();
  addTearDown(database.close);
  return database;
}

Map<String, Object?> userValues({
  String id = 'user-1',
  String role = 'participant',
}) => {
  'id': id,
  'name': 'مستخدم اختبار',
  'email': '$id@example.test',
  'role': role,
  'created_at': '2026-01-01T09:00:00.000Z',
};

Map<String, Object?> eventValues({
  String id = 'event-1',
  String organizerId = 'user-1',
}) => {
  'id': id,
  'organizer_id': organizerId,
  'title': 'فعالية اختبارية',
  'description': 'وصف',
  'starts_at': '2026-05-01T09:00:00.000Z',
  'ends_at': '2026-05-01T17:00:00.000Z',
  'registration_closes_at': '2026-04-30T23:59:00.000Z',
  'location': 'قاعة الاختبار',
  'latitude': null,
  'longitude': null,
  'organizing_entity': '',
  'purpose': '',
  'objectives_json': '[]',
  'target_audience': '',
  'tracks_json': '[]',
  'country': '',
  'city': '',
  'capacity': 100,
  'status': 'active',
  'is_published': 1,
  'created_at': '2026-01-01T09:00:00.000Z',
};
