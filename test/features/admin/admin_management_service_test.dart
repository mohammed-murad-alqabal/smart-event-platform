import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/admin/domain/admin_management_service.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/events/data/models/event_model.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../helpers/database_test_support.dart';

void main() {
  late AdminManagementService service;
  late User admin;
  late User organizer;
  late User participant;

  setUp(() async {
    final database = await openTestDatabase();
    service = AdminManagementService(database);
    admin = _user('admin-1', 'مدير', 'admin@example.test', 'admin');
    organizer = _user(
      'organizer-1',
      'منظم',
      'organizer@example.test',
      'organizer',
    );
    participant = _user(
      'participant-1',
      'مشارك',
      'participant@example.test',
      'participant',
    );
    for (final user in [admin, organizer, participant]) {
      await database.insert('users', {
        'id': user.id,
        'name': user.name,
        'email': user.email,
        'role': user.role,
        'created_at': user.createdAt.toIso8601String(),
      });
    }
    await database.insert(
      'events',
      EventModel.fromEntity(_event('event-1', organizer.id)).toMap(),
    );
  });

  test('يرفض أي عملية Admin من غير المدير', () async {
    expect(
      () => service.listUsers(actor: organizer),
      throwsA(isA<AdminManagementFailure>()),
    );
  });

  test('يرفض ممثلاً للمدير غير موجود في قاعدة البيانات', () async {
    final forgedAdmin = _user(
      'missing-admin',
      'مدير مزيف',
      'missing@example.test',
      'admin',
    );
    await expectLater(
      service.listUsers(actor: forgedAdmin),
      throwsA(isA<AdminManagementFailure>()),
    );
  });

  test('لا يحذف المدير فعالية مرتبطة ببيانات قائمة', () async {
    await service.database.insert('sessions', {
      'id': 'session-linked',
      'event_id': 'event-1',
      'title': 'جلسة مرتبطة',
      'description': '',
      'starts_at': '2026-10-18T10:00:00.000Z',
      'ends_at': '2026-10-18T11:00:00.000Z',
    });
    await expectLater(
      service.deleteEvent(actor: admin, eventId: 'event-1'),
      throwsA(isA<AdminManagementFailure>()),
    );
  });

  test('يحدّث دور المستخدم ويعيده من SQLite', () async {
    final updated = await service.updateUser(
      actor: admin,
      user: User(
        id: participant.id,
        name: participant.name,
        email: participant.email,
        role: 'organizer',
        createdAt: participant.createdAt,
      ),
    );

    expect(updated.role, 'organizer');
    final users = await service.listUsers(actor: admin);
    expect(
      users.singleWhere((user) => user.id == participant.id).role,
      'organizer',
    );
  });

  test('ينشئ المدير حساباً محلياً بأي دور ويمنع البريد المكرر', () async {
    final created = await service.createUser(
      actor: admin,
      user: _user(
        'organizer-created',
        'منظم جديد',
        'created-organizer@example.test',
        'organizer',
      ),
      salt: 'test-salt',
      passwordHash: 'test-password-hash',
    );

    expect(created.role, 'organizer');
    expect(
      (await service.listUsers(actor: admin))
          .singleWhere((user) => user.id == created.id)
          .email,
      'created-organizer@example.test',
    );
    await expectLater(
      service.createUser(
        actor: admin,
        user: _user(
          'duplicate-user',
          'مكرر',
          'created-organizer@example.test',
          'participant',
        ),
        salt: 'test-salt',
        passwordHash: 'test-password-hash',
      ),
      throwsA(isA<AdminManagementFailure>()),
    );
  });

  test('يغيّر المدير حالة فعالية ويحمي حذف منظم يملك فعالية', () async {
    final event = await service.updateEventStatus(
      actor: admin,
      eventId: 'event-1',
      status: 'archived',
    );
    expect(event.status, 'archived');
    expect(
      () => service.deleteUser(actor: admin, userId: organizer.id),
      throwsA(isA<AdminManagementFailure>()),
    );
  });
}

User _user(String id, String name, String email, String role) => User(
  id: id,
  name: name,
  email: email,
  role: role,
  createdAt: DateTime.utc(2026, 1, 1),
);

Event _event(String id, String organizerId) => Event(
  id: id,
  organizerId: organizerId,
  title: 'فعالية إدارية',
  description: 'اختبار',
  startsAt: DateTime.utc(2026, 10, 18, 9),
  endsAt: DateTime.utc(2026, 10, 18, 17),
  registrationClosesAt: DateTime.utc(2026, 10, 17, 23),
  location: 'القاعة الرئيسية',
  capacity: 100,
  status: 'active',
  createdAt: DateTime.utc(2026, 1, 1),
);
