import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/sync/sync_operation.dart';
import '../../../lib/core/sync/sync_queue_repository.dart';
import '../../../lib/features/contacts/data/models/business_contact_model.dart';
import '../../../lib/features/contacts/data/repositories/business_contact_repository_impl.dart';
import '../../helpers/database_test_support.dart';

void main() {
  test('يسجل حفظ وتعديل وحذف جهة الاتصال في outbox المملوك نفسه', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues(id: 'contact-owner'));
    final repository = BusinessContactRepositoryImpl(
      database,
      localOwnerId: 'contact-owner',
    );
    final now = DateTime.utc(2026, 11, 3, 12);
    final contact = BusinessContactModel(
      id: 'contact-1',
      ownerId: 'contact-owner',
      name: 'سارة أحمد',
      company: 'مختبرات ذكية',
      email: 'sara@example.test',
      phone: '+967777000000',
      source: 'ocr',
      consentedAt: now,
      createdAt: now,
      updatedAt: now,
    );

    await repository.save(contact);
    await repository.update(
      BusinessContactModel(
        id: contact.id,
        ownerId: contact.ownerId,
        name: 'سارة أحمد محدثة',
        company: contact.company,
        email: contact.email,
        phone: contact.phone,
        source: contact.source,
        consentedAt: contact.consentedAt,
        createdAt: contact.createdAt,
        updatedAt: now.add(const Duration(minutes: 1)),
      ),
    );
    await repository.delete(contact.id, contact.ownerId);

    final queue = SyncQueueRepository(database);
    final pending = await queue.pending(ownerUid: contact.ownerId);
    final operations = pending
        .where((operation) => operation.entityType == 'contact')
        .map((operation) => operation.operation)
        .toSet();
    expect(operations, {
      SyncOperationType.create,
      SyncOperationType.update,
      SyncOperationType.delete,
    });
    expect(await queue.pending(ownerUid: 'other-user'), isEmpty);
  });

  test('لا يعدل جهة اتصال يملكها حساب آخر ولا ينشئ عملية مزامنة', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues(id: 'actual-owner'));
    await database.insert('users', userValues(id: 'other-owner'));
    final repository = BusinessContactRepositoryImpl(
      database,
      localOwnerId: 'actual-owner',
    );
    final now = DateTime.utc(2026, 11, 3, 12);
    final contact = BusinessContactModel(
      id: 'foreign-contact',
      ownerId: 'actual-owner',
      name: 'الاسم الأصلي',
      company: 'الجهة الأصلية',
      email: 'original@example.test',
      phone: '+967700000001',
      source: 'manual',
      consentedAt: now,
      createdAt: now,
      updatedAt: now,
    );
    await repository.save(contact);

    await repository.update(
      BusinessContactModel(
        id: contact.id,
        ownerId: 'other-owner',
        name: 'تعديل غير مصرح',
        company: contact.company,
        email: contact.email,
        phone: contact.phone,
        source: contact.source,
        consentedAt: contact.consentedAt,
        createdAt: contact.createdAt,
        updatedAt: now.add(const Duration(minutes: 1)),
      ),
    );

    final listed = await repository.listForOwner('actual-owner');
    expect(listed.single.name, contact.name);
    expect(listed.single.updatedAt, contact.updatedAt);
    final queue = SyncQueueRepository(database);
    expect(await queue.pending(ownerUid: 'other-owner'), isEmpty);
  });

  test(
    'يرفض حفظ جهة QR عبر المسار المتزامن ولا يكتب إلى قاعدة البيانات',
    () async {
      final database = await openTestDatabase();
      await database.insert('users', userValues(id: 'qr-save-owner'));
      final repository = BusinessContactRepositoryImpl(
        database,
        localOwnerId: 'qr-save-owner',
      );
      final now = DateTime.utc(2026, 11, 10, 12);
      final contact = BusinessContactModel(
        id: 'qr-save-contact',
        ownerId: 'qr-save-owner',
        name: 'جهة واردة بالـ QR',
        company: '',
        email: 'private@example.test',
        phone: '',
        source: 'qr',
        consentedAt: now,
        createdAt: now,
        updatedAt: now,
      );

      await expectLater(
        repository.save(contact),
        throwsA(isA<ArgumentError>()),
      );

      expect(await repository.listForOwner('qr-save-owner'), isEmpty);
      expect(
        await SyncQueueRepository(database).pending(ownerUid: 'qr-save-owner'),
        isEmpty,
      );
    },
  );

  test('يحفظ بطاقة QR محلياً بلا outbox ويرفض رقم الهاتف المكرر', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues(id: 'qr-contact-owner'));
    final repository = BusinessContactRepositoryImpl(
      database,
      localOwnerId: 'qr-contact-owner',
    );
    final now = DateTime.utc(2026, 11, 10, 12);

    BusinessContactModel contact({required String id, required String phone}) =>
        BusinessContactModel(
          id: id,
          ownerId: 'qr-contact-owner',
          name: 'مشارك المؤتمر',
          company: 'مبادرات',
          email: '',
          phone: phone,
          source: 'qr',
          consentedAt: now,
          createdAt: now,
          updatedAt: now,
        );

    await repository.saveImportedLocally(
      contact(id: 'qr-contact-1', phone: '+967777000001'),
    );
    await expectLater(
      repository.saveImportedLocally(
        contact(id: 'qr-contact-2', phone: '+٩٦٧ ٧٧٧ ٠٠٠ ٠٠١'),
      ),
      throwsA(isA<DuplicateBusinessContactException>()),
    );

    await repository.update(
      BusinessContactModel(
        id: 'qr-contact-1',
        ownerId: 'qr-contact-owner',
        name: 'مشارك المؤتمر المعدل',
        company: 'مبادرات',
        email: '',
        phone: '+967777000001',
        source: 'manual',
        consentedAt: now,
        createdAt: now,
        updatedAt: now.add(const Duration(minutes: 1)),
      ),
    );

    final updated = (await repository.listForOwner('qr-contact-owner')).single;
    expect(updated.id, 'qr-contact-1');
    expect(updated.name, 'مشارك المؤتمر المعدل');
    expect(updated.source, 'qr');
    await repository.delete(updated.id, updated.ownerId);
    expect(await repository.listForOwner('qr-contact-owner'), isEmpty);
    expect(
      await SyncQueueRepository(database).pending(ownerUid: 'qr-contact-owner'),
      isEmpty,
    );
  });

  test('يرفض حفظ QR في مالك خارج نطاق قاعدة SQLite', () async {
    final database = await openTestDatabase();
    await database.insert('users', userValues(id: 'local-owner'));
    await database.insert('users', userValues(id: 'foreign-owner'));
    final repository = BusinessContactRepositoryImpl(
      database,
      localOwnerId: 'local-owner',
    );
    final now = DateTime.utc(2026, 11, 10, 12);
    final foreignContact = BusinessContactModel(
      id: 'foreign-qr-contact',
      ownerId: 'foreign-owner',
      name: 'اسم خارجي',
      company: '',
      email: '',
      phone: '',
      source: 'qr',
      consentedAt: now,
      createdAt: now,
      updatedAt: now,
    );

    await expectLater(
      repository.saveImportedLocally(foreignContact),
      throwsA(isA<StateError>()),
    );
    expect(await repository.listForOwner('local-owner'), isEmpty);
    expect(
      await SyncQueueRepository(database).pending(ownerUid: 'foreign-owner'),
      isEmpty,
    );
  });
}
