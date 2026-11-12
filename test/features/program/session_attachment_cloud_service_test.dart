import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/local_database.dart';
import '../../../lib/features/program/data/repositories/session_attachment_repository_impl.dart';
import '../../../lib/features/program/data/services/session_attachment_cloud_service.dart';
import '../../../lib/features/program/data/services/session_attachment_file_store.dart';
import '../../../lib/features/program/data/services/session_attachment_picker.dart';
import '../../../lib/features/program/domain/entities/cloud_session_attachment.dart';
import '../../../lib/features/program/domain/repositories/session_attachment_cloud_gateway.dart';
import '../../helpers/database_test_support.dart';

final _pdfBytes = Uint8List.fromList(
  utf8.encode('%PDF-1.7\ncloud test file\n'),
);

void main() {
  test('يرفض الرفع قبل موافقة الفعالية ولا يرسل بايتات إلى السحابة', () async {
    final harness = await _harness(consentEnabled: false);
    final local = await harness.repository.addFromPicker('session-1');

    await expectLater(
      harness.service.upload(
        eventId: 'event-1',
        sessionId: 'session-1',
        attachmentId: local!.id,
      ),
      throwsA(isA<SessionAttachmentCloudException>()),
    );

    expect(harness.gateway.uploaded, isEmpty);
    expect(harness.gateway.readConsentCount, 1);
  });

  test('يربط الرفع بملكية الفعالية ويفحص البصمة قبل إرسال الملف', () async {
    final harness = await _harness();
    final local = await harness.repository.addFromPicker('session-1');

    await harness.service.upload(
      eventId: 'event-1',
      sessionId: 'session-1',
      attachmentId: local!.id,
    );

    expect(harness.gateway.uploaded, hasLength(1));
    expect(harness.gateway.uploaded.single.attachment.eventId, 'event-1');
    expect(harness.gateway.uploaded.single.attachment.sessionId, 'session-1');
    expect(harness.gateway.uploaded.single.bytes, _pdfBytes);
    expect(
      harness.gateway.uploaded.single.attachment.sha256,
      sha256.convert(_pdfBytes).toString(),
    );
  });

  test('لا يسمح لحساب غير مالك برفع ملف الفعالية أو تبديل consent', () async {
    final harness = await _harness(userId: 'participant-1');
    final local = await harness.repository.addFromPicker('session-1');

    await expectLater(
      harness.service.upload(
        eventId: 'event-1',
        sessionId: 'session-1',
        attachmentId: local!.id,
      ),
      throwsA(isA<SessionAttachmentCloudException>()),
    );
    await expectLater(
      harness.service.setConsent('event-1', enabled: true),
      throwsA(isA<SessionAttachmentCloudException>()),
    );
    expect(harness.gateway.uploaded, isEmpty);
    expect(harness.gateway.setConsentCalls, isEmpty);
  });

  test(
    'ينزّل إلى SQLite بعد تطابق بصمة remote ويمنع إعادة الكتابة التالفة',
    () async {
      final harness = await _harness(userId: 'participant-1');
      final remote = _remoteAttachment();
      harness.gateway.downloadBytes = _pdfBytes;

      final downloaded = await harness.service.download(remote);

      expect(downloaded.id, startsWith('cloud-'));
      expect(downloaded.sha256, remote.sha256);
      expect(
        await harness.repository.listForSession('session-1'),
        hasLength(1),
      );
      await harness.repository.open(downloaded.id);
      expect(_FakeFileOpener.lastOpenedPath, isNotNull);

      final corruptRemote = _remoteAttachment(
        id: 'cloud-file-corrupt',
        hash: 'a' * 64,
      );
      await expectLater(
        harness.service.download(corruptRemote),
        throwsA(isA<SessionAttachmentCloudException>()),
      );
      expect(
        await harness.repository.listForSession('session-1'),
        hasLength(1),
      );
    },
  );

  test(
    'يحفظ تحديث الملف البعيد في مسار محلي منفصل ولا يستبدل الإصدار السابق',
    () async {
      final harness = await _harness(userId: 'participant-1');
      final firstRemote = _remoteAttachment();
      harness.gateway.downloadBytes = _pdfBytes;
      final first = await harness.service.download(firstRemote);

      final updatedBytes = Uint8List.fromList(
        utf8.encode('%PDF-1.7\nupdated cloud test!\n'),
      );
      final updatedRemote = _remoteAttachment(bytes: updatedBytes);
      harness.gateway.downloadBytes = updatedBytes;
      final updated = await harness.service.download(updatedRemote);

      expect(updatedRemote.id, firstRemote.id);
      expect(updated.sha256, updatedRemote.sha256);
      expect(updated.id, isNot(first.id));
      final localFiles = await harness.repository.listForSession('session-1');
      expect(localFiles, hasLength(2));
      await harness.repository.open(first.id);
      final firstPath = _FakeFileOpener.lastOpenedPath!;
      await harness.repository.open(updated.id);
      final updatedPath = _FakeFileOpener.lastOpenedPath!;
      expect(firstPath, isNot(updatedPath));
      expect(await File(firstPath).readAsBytes(), _pdfBytes);
      expect(await File(updatedPath).readAsBytes(), updatedBytes);
    },
  );

  test('يرفض تنزيل ملف موصول بفعالية أو جلسة أخرى قبل التخزين', () async {
    final harness = await _harness(userId: 'participant-1');
    final remote = _remoteAttachment(eventId: 'event-other');

    await expectLater(
      harness.service.download(remote),
      throwsA(isA<SessionAttachmentCloudException>()),
    );
    expect(harness.gateway.downloadCount, 0);
    expect(await harness.repository.listForSession('session-1'), isEmpty);
  });

  test('يغير الموافقة ويحذف النسخة البعيدة للمالك فقط', () async {
    final harness = await _harness();
    final remote = _remoteAttachment();

    await harness.service.setConsent('event-1', enabled: true);
    await harness.service.deleteCloud(remote);

    expect(harness.gateway.setConsentCalls, [true]);
    expect(harness.gateway.deleted, [remote.storagePath]);
  });
}

Future<_Harness> _harness({
  String ownerId = 'organizer-1',
  String userId = 'organizer-1',
  bool consentEnabled = true,
}) async {
  final database = await openTestDatabase();
  await database.insert(
    DatabaseConstants.users,
    userValues(id: ownerId, role: 'organizer'),
  );
  await database.insert(
    DatabaseConstants.events,
    eventValues(id: 'event-1', organizerId: ownerId),
  );
  await database.insert(DatabaseConstants.sessions, {
    'id': 'session-1',
    'event_id': 'event-1',
    'title': 'جلسة الاختبار',
    'description': '',
    'starts_at': '2026-05-01T10:00:00.000Z',
    'ends_at': '2026-05-01T11:00:00.000Z',
  });
  final directory = await Directory.systemTemp.createTemp('cloud-attachment-');
  addTearDown(() => directory.delete(recursive: true));
  final fileStore = LocalSessionAttachmentFileStore(
    scopeId: userId,
    supportDirectory: () async => directory,
    opener: (path) async {
      _FakeFileOpener.lastOpenedPath = path;
    },
  );
  final gateway = _FakeGateway(consentEnabled: consentEnabled);
  final repository = SessionAttachmentRepositoryImpl(
    database: database,
    picker: _FakePicker(_source('برنامج.pdf', _pdfBytes)),
    fileStore: fileStore,
    now: () => DateTime.utc(2026, 5, 1, 9),
    idGenerator: () => 'local-file-1',
  );
  final service = SessionAttachmentCloudService(
    database: database,
    localRepository: repository,
    fileStore: fileStore,
    gateway: gateway,
    userId: userId,
    now: () => DateTime.utc(2026, 5, 1, 12),
  );
  return _Harness(
    database: database,
    repository: repository,
    fileStore: fileStore,
    gateway: gateway,
    service: service,
  );
}

CloudSessionAttachment _remoteAttachment({
  String eventId = 'event-1',
  String sessionId = 'session-1',
  String id = 'cloud-file-1',
  String? hash,
  Uint8List? bytes,
}) => CloudSessionAttachment(
  eventId: eventId,
  sessionId: sessionId,
  id: id,
  fileName: 'مادة.pdf',
  extension: 'pdf',
  mimeType: 'application/pdf',
  sizeBytes: (bytes ?? _pdfBytes).length,
  sha256: hash ?? sha256.convert(bytes ?? _pdfBytes).toString(),
  storagePath: 'events/$eventId/session_attachments/$sessionId/$id.pdf',
  uploadedAt: DateTime.utc(2026, 5, 1, 10),
);

PickedSessionAttachment _source(String name, List<int> bytes) =>
    PickedSessionAttachment(
      name: name,
      sizeBytes: bytes.length,
      openRead: () => Stream<List<int>>.value(bytes),
    );

final class _Harness {
  const _Harness({
    required this.database,
    required this.repository,
    required this.fileStore,
    required this.gateway,
    required this.service,
  });

  final LocalDatabase database;
  final SessionAttachmentRepositoryImpl repository;
  final LocalSessionAttachmentFileStore fileStore;
  final _FakeGateway gateway;
  final SessionAttachmentCloudService service;
}

final class _FakePicker implements SessionAttachmentPicker {
  const _FakePicker(this.file);
  final PickedSessionAttachment file;

  @override
  Future<PickedSessionAttachment?> pickOne() async => file;
}

final class _FakeGateway implements SessionAttachmentCloudGateway {
  _FakeGateway({required bool consentEnabled})
    : consent = AttachmentCloudConsent(
        available: true,
        enabled: consentEnabled,
      );

  AttachmentCloudConsent consent;
  final uploaded = <({CloudSessionAttachment attachment, List<int> bytes})>[];
  final setConsentCalls = <bool>[];
  final deleted = <String>[];
  Uint8List downloadBytes = _pdfBytes;
  int readConsentCount = 0;
  int downloadCount = 0;

  @override
  Future<AttachmentCloudConsent> readConsent(String eventId) async {
    readConsentCount++;
    return consent;
  }

  @override
  Future<void> setConsent(String eventId, {required bool enabled}) async {
    setConsentCalls.add(enabled);
    consent = AttachmentCloudConsent(available: true, enabled: enabled);
  }

  @override
  Future<List<CloudSessionAttachment>> listForSession({
    required String eventId,
    required String sessionId,
  }) async => [];

  @override
  Future<void> upload(
    CloudSessionAttachment attachment,
    Uint8List bytes,
  ) async {
    uploaded.add((attachment: attachment, bytes: bytes));
  }

  @override
  Future<Uint8List> download(CloudSessionAttachment attachment) async {
    downloadCount++;
    return downloadBytes;
  }

  @override
  Future<void> delete(CloudSessionAttachment attachment) async {
    deleted.add(attachment.storagePath);
  }
}

final class _FakeFileOpener {
  static String? lastOpenedPath;
}
