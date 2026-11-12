import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../lib/core/database/database_constants.dart';
import '../../../lib/core/database/local_database.dart';
import '../../../lib/core/database/sqflite_local_database.dart';
import '../../../lib/features/program/domain/entities/cloud_session_attachment.dart';
import '../../../lib/features/program/data/repositories/session_attachment_repository_impl.dart';
import '../../../lib/features/program/data/services/session_attachment_file_store.dart';
import '../../../lib/features/program/data/services/session_attachment_picker.dart';
import '../../helpers/database_test_support.dart';

final _pdfBytes = utf8.encode('%PDF-1.7\nlocal test document\n');

void main() {
  test(
    'ينسخ PDF إلى المخزن الخاص ويربطه بالجلسة ويفتحه بعد الاستعادة',
    () async {
      final database = await _databaseWithSession();
      final picker = _FakePicker(_source('برنامج.pdf', _pdfBytes));
      final store = _FakeStore();
      final repository = _repository(database, picker, store);

      final added = await repository.addFromPicker('session-1');
      expect(added, isNotNull);
      expect(added!.fileName, 'برنامج.pdf');
      expect(added.extension, 'pdf');
      expect(added.mimeType, 'application/pdf');
      expect(added.sizeBytes, _pdfBytes.length);
      expect(added.sha256, sha256.convert(_pdfBytes).toString());

      final restored = await repository.listForSession('session-1');
      expect(restored, hasLength(1));
      expect(restored.single.isAvailable, isTrue);
      await repository.open(added.id);
      expect(store.openCount, 1);
    },
  );

  test('يحفظ النسخة السحابية بعد تطابق الحجم وبصمة SHA-256 محلياً', () async {
    final database = await _databaseWithSession();
    final store = _FakeStore();
    final repository = _repository(database, _FakePicker(null), store);
    final remote = _cloudAttachment();

    final downloaded = await repository.addDownloaded(
      remote,
      Uint8List.fromList(_pdfBytes),
    );

    expect(downloaded.id, startsWith('cloud-'));
    expect(downloaded.fileName, remote.fileName);
    expect(downloaded.sha256, remote.sha256);
    expect(await repository.listForSession('session-1'), hasLength(1));
    expect(store.files, hasLength(1));
  });

  test(
    'يعيد تنزيل النسخة المحلية المفقودة أو التالفة بدلاً من إرجاع سجل فقط',
    () async {
      final database = await _databaseWithSession();
      final store = _FakeStore();
      final repository = _repository(database, _FakePicker(null), store);
      final remote = _cloudAttachment();
      final first = await repository.addDownloaded(
        remote,
        Uint8List.fromList(_pdfBytes),
      );
      final row = await database.findById(
        DatabaseConstants.sessionAttachments,
        first.id,
      );
      final relativePath = row!['relative_path']! as String;

      final corruptBytes = List<int>.from(_pdfBytes)..[0] ^= 0xff;
      store.files[relativePath] = corruptBytes;
      await expectLater(
        repository.open(first.id),
        throwsA(isA<SessionAttachmentFailure>()),
      );
      final repairedCorrupt = await repository.addDownloaded(
        remote,
        Uint8List.fromList(_pdfBytes),
      );
      expect(repairedCorrupt.id, first.id);
      expect(store.files[relativePath], _pdfBytes);

      await store.delete(relativePath);
      final repairedMissing = await repository.addDownloaded(
        remote,
        Uint8List.fromList(_pdfBytes),
      );
      expect(repairedMissing.id, first.id);
      expect(store.files[relativePath], _pdfBytes);
      expect(
        (await repository.listForSession('session-1')).single.isAvailable,
        isTrue,
      );
    },
  );

  test(
    'يسلسل تنزيلات متزامنة لنفس session وSHA دون حذف الملف المكتوب',
    () async {
      final database = await _databaseWithSession();
      final store = _FakeStore();
      final repository = _repository(database, _FakePicker(null), store);
      final bytes = Uint8List.fromList(_pdfBytes);

      final results = await Future.wait([
        repository.addDownloaded(_cloudAttachment(id: 'cloud-object-a'), bytes),
        repository.addDownloaded(_cloudAttachment(id: 'cloud-object-b'), bytes),
      ]);

      expect(results, hasLength(2));
      expect(results[0].id, results[1].id);
      expect(store.files, hasLength(1));
      expect(store.files.values.single, _pdfBytes);
      expect(
        await database.query(DatabaseConstants.sessionAttachments),
        hasLength(1),
      );
    },
  );

  test(
    'ينتظر list/reconcile اكتمال حفظ الملف قبل تنظيف الملفات اليتيمة',
    () async {
      final database = await _databaseWithSession();
      final store = _FakeStore()..pauseAfterWrite = true;
      final repository = _repository(
        database,
        _FakePicker(_source('race.pdf', _pdfBytes)),
        store,
      );

      final adding = repository.addFromPicker('session-1');
      await store.saveWritten.future;
      var listFinished = false;
      final listing = repository.listForSession('session-1').then((items) {
        listFinished = true;
        return items;
      });
      await Future<void>.delayed(Duration.zero);
      expect(listFinished, isFalse);

      store.allowSaveReturn.complete();
      final added = await adding;
      final items = await listing;
      expect(items, hasLength(1));
      expect(items.single.id, added!.id);
      expect(items.single.isAvailable, isTrue);
      expect(store.files, hasLength(1));
    },
  );

  test('لا يتداخل حذف المرفق مع إصلاح النسخة السحابية نفسها', () async {
    final database = await _databaseWithSession();
    final store = _FakeStore();
    final repository = _repository(database, _FakePicker(null), store);
    final remote = _cloudAttachment();
    final original = await repository.addDownloaded(
      remote,
      Uint8List.fromList(_pdfBytes),
    );
    final originalRow = await database.findById(
      DatabaseConstants.sessionAttachments,
      original.id,
    );
    final relativePath = originalRow!['relative_path']! as String;
    store.files[relativePath] = List<int>.from(_pdfBytes)..[0] ^= 0xff;

    store.pauseAfterWrite = true;
    final repair = repository.addDownloaded(
      remote,
      Uint8List.fromList(_pdfBytes),
    );
    await store.saveWritten.future;
    var deleteFinished = false;
    final deletion = repository.delete(original.id).then((_) {
      deleteFinished = true;
    });
    await Future<void>.delayed(Duration.zero);
    expect(deleteFinished, isFalse);
    expect(store.deleteCount, 1);
    expect(
      (await database.findById(
        DatabaseConstants.sessionAttachments,
        original.id,
      ))?['status'],
      'active',
    );

    store.allowSaveReturn.complete();
    await repair;
    await deletion;
    expect(
      await database.findById(
        DatabaseConstants.sessionAttachments,
        original.id,
      ),
      isNull,
    );
    expect(store.files, isEmpty);
    expect(store.deleteCount, 2);
  });

  test(
    'يرفض ملفاً سحابياً ببصمة مختلفة ولا يترك ملفاً محلياً يتيماً',
    () async {
      final database = await _databaseWithSession();
      final store = _FakeStore();
      final repository = _repository(database, _FakePicker(null), store);

      await expectLater(
        repository.addDownloaded(
          _cloudAttachment(hash: 'f' * 64),
          Uint8List.fromList(_pdfBytes),
        ),
        throwsA(isA<SessionAttachmentFailure>()),
      );

      expect(store.files, isEmpty);
      expect(await repository.listForSession('session-1'), isEmpty);
    },
  );

  test('يرفض metadata تربط الملف بفعالية أخرى', () async {
    final database = await _databaseWithSession();
    final repository = _repository(database, _FakePicker(null), _FakeStore());

    await expectLater(
      repository.addDownloaded(
        _cloudAttachment(eventId: 'event-other'),
        Uint8List.fromList(_pdfBytes),
      ),
      throwsA(isA<SessionAttachmentFailure>()),
    );
  });

  test('يبقى المرفق قابلاً للفتح بعد إغلاق SQLite وإعادة فتحها', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final databasePath =
        '${Directory.systemTemp.path}/session-attachment-${DateTime.now().microsecondsSinceEpoch}.sqlite';
    final supportDirectory = await Directory.systemTemp.createTemp(
      'session-attachment-support-',
    );
    final firstDatabase = SqfliteLocalDatabase(databasePath: databasePath);
    SqfliteLocalDatabase? reopenedDatabase;
    var wasOpened = false;
    final store = LocalSessionAttachmentFileStore(
      supportDirectory: () async => supportDirectory,
      opener: (_) async {
        wasOpened = true;
      },
    );

    try {
      await firstDatabase.open();
      await firstDatabase.insert(DatabaseConstants.users, userValues());
      await firstDatabase.insert(DatabaseConstants.events, eventValues());
      await firstDatabase.insert(DatabaseConstants.sessions, {
        'id': 'session-1',
        'event_id': 'event-1',
        'title': 'جلسة دائمة',
        'description': '',
        'starts_at': '2026-05-01T10:00:00.000Z',
        'ends_at': '2026-05-01T11:00:00.000Z',
      });
      final firstRepository = SessionAttachmentRepositoryImpl(
        database: firstDatabase,
        picker: _FakePicker(_source('agenda.pdf', _pdfBytes)),
        fileStore: store,
        idGenerator: () => 'persistent-attachment',
      );
      final added = (await firstRepository.addFromPicker('session-1'))!;
      await firstDatabase.close();

      reopenedDatabase = SqfliteLocalDatabase(databasePath: databasePath);
      await reopenedDatabase.open();
      final restoredRepository = SessionAttachmentRepositoryImpl(
        database: reopenedDatabase,
        picker: _FakePicker(null),
        fileStore: store,
      );
      final restored = await restoredRepository.listForSession('session-1');
      expect(restored, hasLength(1));
      expect(restored.single.id, added.id);
      expect(restored.single.isAvailable, isTrue);
      await restoredRepository.open(added.id);
      expect(wasOpened, isTrue);

      final reopened = reopenedDatabase;
      final attachmentRow = await reopened.findById(
        DatabaseConstants.sessionAttachments,
        added.id,
      );
      final relativePath = attachmentRow!['relative_path']! as String;
      await reopened.delete(
        DatabaseConstants.sessions,
        where: 'id = ?',
        whereArgs: ['session-1'],
      );
      await restoredRepository.reconcileOrphanFiles();
      expect(await store.exists(relativePath), isFalse);
    } finally {
      await firstDatabase.close();
      await reopenedDatabase?.close();
      await databaseFactoryFfi.deleteDatabase(databasePath);
      await supportDirectory.delete(recursive: true);
    }
  });

  test('يرفض الامتداد غير المسموح والحجم غير المقبول قبل التخزين', () async {
    final database = await _databaseWithSession();
    final store = _FakeStore();
    final invalidExtension = _repository(
      database,
      _FakePicker(_source('malware.exe', _pdfBytes)),
      store,
    );
    await expectLater(
      invalidExtension.addFromPicker('session-1'),
      throwsA(isA<SessionAttachmentFailure>()),
    );

    final tooLarge = _repository(
      database,
      _FakePicker(
        PickedSessionAttachment(
          name: 'large.pdf',
          sizeBytes: SessionAttachmentRepositoryImpl.maxFileSizeBytes + 1,
          openRead: () => Stream<List<int>>.value(_pdfBytes),
        ),
      ),
      store,
    );
    await expectLater(
      tooLarge.addFromPicker('session-1'),
      throwsA(isA<SessionAttachmentFailure>()),
    );
    expect(store.files, isEmpty);
  });

  test(
    'يقيس الحجم من التدفق إذا لم يقدمه المنتقي ويرفض التدفق الفارغ',
    () async {
      final database = await _databaseWithSession();
      final store = _FakeStore();
      final unknownSizeRepository = _repository(
        database,
        _FakePicker(
          PickedSessionAttachment(
            name: 'unknown-size.pdf',
            sizeBytes: null,
            openRead: () => Stream<List<int>>.value(_pdfBytes),
          ),
        ),
        store,
        id: 'unknown-size',
      );
      final added = await unknownSizeRepository.addFromPicker('session-1');
      expect(added?.sizeBytes, _pdfBytes.length);

      final emptyRepository = _repository(
        database,
        _FakePicker(
          PickedSessionAttachment(
            name: 'empty.pdf',
            sizeBytes: null,
            openRead: () => const Stream<List<int>>.empty(),
          ),
        ),
        store,
        id: 'empty',
      );
      await expectLater(
        emptyRepository.addFromPicker('session-1'),
        throwsA(isA<SessionAttachmentFailure>()),
      );
      expect(store.files, hasLength(1));
    },
  );

  test('يعيد null عند إلغاء منتقي الملفات دون تغيير قاعدة البيانات', () async {
    final database = await _databaseWithSession();
    final repository = _repository(database, _FakePicker(null), _FakeStore());

    expect(await repository.addFromPicker('session-1'), isNull);
    expect(await database.query(DatabaseConstants.sessionAttachments), isEmpty);
  });

  test('يمنع إرفاق المحتوى نفسه مرتين للجلسة ويحذف النسخة المؤقتة', () async {
    final database = await _databaseWithSession();
    final store = _FakeStore();
    final first = _repository(
      database,
      _FakePicker(_source('first.pdf', _pdfBytes)),
      store,
      id: 'first',
    );
    final second = _repository(
      database,
      _FakePicker(_source('renamed.pdf', _pdfBytes)),
      store,
      id: 'second',
    );

    await first.addFromPicker('session-1');
    await expectLater(
      second.addFromPicker('session-1'),
      throwsA(isA<SessionAttachmentFailure>()),
    );
    expect(store.files, hasLength(1));
    expect(
      await database.query(DatabaseConstants.sessionAttachments),
      hasLength(1),
    );
  });

  test(
    'يحتفظ بحذف المرفق المعلّق ويعيد المحاولة دون فقد سجل التنظيف',
    () async {
      final database = await _databaseWithSession();
      final store = _FakeStore();
      final repository = _repository(
        database,
        _FakePicker(_source('deck.pptx', _pdfBytes)),
        store,
      );
      final added = (await repository.addFromPicker('session-1'))!;

      store.failDelete = true;
      await expectLater(
        repository.delete(added.id),
        throwsA(isA<SessionAttachmentFailure>()),
      );
      expect(
        (await database.findById(
          DatabaseConstants.sessionAttachments,
          added.id,
        ))?['status'],
        'pending_delete',
      );
      expect(await repository.listForSession('session-1'), isEmpty);
      expect(store.files, hasLength(1));

      store.failDelete = false;
      await repository.reconcileOrphanFiles();
      expect(
        await database.findById(DatabaseConstants.sessionAttachments, added.id),
        isNull,
      );
      expect(store.files, isEmpty);
    },
  );

  test('يتحقق المخزن من ترويسة الملف ويحذف الملفات غير المشار إليها', () async {
    final directory = await Directory.systemTemp.createTemp('session-files-');
    addTearDown(() => directory.delete(recursive: true));
    String? openedPath;
    final store = LocalSessionAttachmentFileStore(
      supportDirectory: () async => directory,
      opener: (path) async {
        openedPath = path;
      },
    );

    final saved = await store.save(
      sessionId: 'session-1',
      attachmentId: 'attachment-1',
      extension: 'pdf',
      expectedSizeBytes: _pdfBytes.length,
      contents: Stream<List<int>>.value(_pdfBytes),
    );
    expect(saved.sha256, sha256.convert(_pdfBytes).toString());
    expect(await store.exists(saved.relativePath), isTrue);
    await store.open(saved.relativePath);
    expect(openedPath, isNotNull);

    final pptxBytes = <int>[0x50, 0x4b, 0x03, 0x04, 0x00, 0x00];
    final pptx = await store.save(
      sessionId: 'session-1',
      attachmentId: 'deck-pptx',
      extension: 'pptx',
      expectedSizeBytes: pptxBytes.length,
      contents: Stream<List<int>>.value(pptxBytes),
    );
    expect(await store.exists(pptx.relativePath), isTrue);

    final pptBytes = <int>[
      0xd0,
      0xcf,
      0x11,
      0xe0,
      0xa1,
      0xb1,
      0x1a,
      0xe1,
      0x00,
    ];
    final ppt = await store.save(
      sessionId: 'session-1',
      attachmentId: 'deck-ppt',
      extension: 'ppt',
      expectedSizeBytes: pptBytes.length,
      contents: Stream<List<int>>.value(pptBytes),
    );
    expect(await store.exists(ppt.relativePath), isTrue);

    await expectLater(
      store.save(
        sessionId: 'session-1',
        attachmentId: 'bad-file',
        extension: 'pptx',
        expectedSizeBytes: _pdfBytes.length,
        contents: Stream<List<int>>.value(_pdfBytes),
      ),
      throwsA(isA<FileSystemException>()),
    );
    await store.removeUnreferenced({});
    expect(await store.exists(saved.relativePath), isFalse);
  });

  test('يوقف التدفق عند تجاوز 25 MiB وينظف النسخة المؤقتة', () async {
    final directory = await Directory.systemTemp.createTemp(
      'session-large-file-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = LocalSessionAttachmentFileStore(
      supportDirectory: () async => directory,
      opener: (_) async {},
    );
    final chunk = List<int>.filled(1024 * 1024, 0x41);

    await expectLater(
      store.save(
        sessionId: 'session-1',
        attachmentId: 'oversized',
        extension: 'pdf',
        expectedSizeBytes: null,
        contents: Stream<List<int>>.fromIterable(
          List<List<int>>.filled(26, chunk),
        ),
      ),
      throwsA(isA<FileSystemException>()),
    );

    final materials = Directory('${directory.path}/session_materials');
    final remainingFiles = <FileSystemEntity>[];
    if (await materials.exists()) {
      remainingFiles.addAll(
        await materials
            .list(recursive: true)
            .where((entity) => entity is File)
            .toList(),
      );
    }
    expect(remainingFiles, isEmpty);
  });

  test('لا يحذف تنظيف نطاق مستخدم ملفات نطاق مستخدم آخر', () async {
    final directory = await Directory.systemTemp.createTemp(
      'session-scope-files-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final organizerStore = LocalSessionAttachmentFileStore(
      scopeId: 'organizer-1',
      supportDirectory: () async => directory,
      opener: (_) async {},
    );
    final participantStore = LocalSessionAttachmentFileStore(
      scopeId: 'participant-1',
      supportDirectory: () async => directory,
      opener: (_) async {},
    );
    final organizerFile = await organizerStore.save(
      sessionId: 'session-1',
      attachmentId: 'same-id',
      extension: 'pdf',
      expectedSizeBytes: _pdfBytes.length,
      contents: Stream<List<int>>.value(_pdfBytes),
    );
    final participantFile = await participantStore.save(
      sessionId: 'session-1',
      attachmentId: 'same-id',
      extension: 'pdf',
      expectedSizeBytes: _pdfBytes.length,
      contents: Stream<List<int>>.value(_pdfBytes),
    );

    await organizerStore.removeUnreferenced({});

    expect(await organizerStore.exists(organizerFile.relativePath), isFalse);
    expect(await participantStore.exists(participantFile.relativePath), isTrue);
  });

  test('يرفض مسارات فتح تتجاوز مجلد التطبيق', () async {
    final directory = await Directory.systemTemp.createTemp('session-path-');
    addTearDown(() => directory.delete(recursive: true));
    final store = LocalSessionAttachmentFileStore(
      supportDirectory: () async => directory,
      opener: (_) async {},
    );

    await expectLater(
      store.open('../../outside.pdf'),
      throwsA(isA<ArgumentError>()),
    );
  });
}

Future<LocalDatabase> _databaseWithSession() async {
  final database = await openTestDatabase();
  await database.insert(DatabaseConstants.users, userValues());
  await database.insert(DatabaseConstants.events, eventValues());
  await database.insert(DatabaseConstants.sessions, {
    'id': 'session-1',
    'event_id': 'event-1',
    'title': 'جلسة اختبار',
    'description': '',
    'starts_at': '2026-05-01T10:00:00.000Z',
    'ends_at': '2026-05-01T11:00:00.000Z',
  });
  return database;
}

CloudSessionAttachment _cloudAttachment({
  String eventId = 'event-1',
  String sessionId = 'session-1',
  String id = 'cloud-attachment-1',
  String? hash,
}) => CloudSessionAttachment(
  eventId: eventId,
  sessionId: sessionId,
  id: id,
  fileName: 'برنامج.pdf',
  extension: 'pdf',
  mimeType: 'application/pdf',
  sizeBytes: _pdfBytes.length,
  sha256: hash ?? sha256.convert(_pdfBytes).toString(),
  storagePath: 'events/$eventId/session_attachments/$sessionId/$id.pdf',
  uploadedAt: DateTime.utc(2026, 5, 1, 10),
);

SessionAttachmentRepositoryImpl _repository(
  LocalDatabase database,
  _FakePicker picker,
  _FakeStore store, {
  String id = 'attachment-id',
}) => SessionAttachmentRepositoryImpl(
  database: database,
  picker: picker,
  fileStore: store,
  now: () => DateTime.utc(2026, 5, 1, 9),
  idGenerator: () => id,
);

PickedSessionAttachment _source(String name, List<int> bytes) =>
    PickedSessionAttachment(
      name: name,
      sizeBytes: bytes.length,
      openRead: () => Stream<List<int>>.value(bytes),
    );

final class _FakePicker implements SessionAttachmentPicker {
  _FakePicker(this.selected);
  final PickedSessionAttachment? selected;

  @override
  Future<PickedSessionAttachment?> pickOne() async => selected;
}

final class _FakeStore implements SessionAttachmentFileStore {
  final Map<String, List<int>> files = {};
  final Completer<void> saveWritten = Completer<void>();
  final Completer<void> allowSaveReturn = Completer<void>();
  bool pauseAfterWrite = false;
  bool failDelete = false;
  int openCount = 0;
  int deleteCount = 0;

  @override
  Future<StoredSessionAttachmentFile> save({
    required String sessionId,
    required String attachmentId,
    required String extension,
    required int? expectedSizeBytes,
    required Stream<List<int>> contents,
  }) async {
    final bytes = <int>[];
    await for (final chunk in contents) {
      bytes.addAll(chunk);
    }
    if (bytes.isEmpty ||
        bytes.length > SessionAttachmentRepositoryImpl.maxFileSizeBytes ||
        (expectedSizeBytes != null && bytes.length != expectedSizeBytes)) {
      throw const FileSystemException('حجم غير متطابق.');
    }
    final relativePath =
        'session_materials/$sessionId/$attachmentId.$extension';
    files[relativePath] = bytes;
    if (pauseAfterWrite) {
      if (!saveWritten.isCompleted) saveWritten.complete();
      await allowSaveReturn.future;
    }
    return StoredSessionAttachmentFile(
      relativePath: relativePath,
      sha256: sha256.convert(bytes).toString(),
      sizeBytes: bytes.length,
    );
  }

  @override
  Future<bool> exists(String relativePath) async =>
      files.containsKey(relativePath);

  @override
  Future<Uint8List> readBytes(String relativePath) async {
    final bytes = files[relativePath];
    if (bytes == null) throw const FileSystemException('غير موجود.');
    return Uint8List.fromList(bytes);
  }

  @override
  Future<void> open(String relativePath) async {
    if (!files.containsKey(relativePath)) {
      throw const FileSystemException('غير موجود.');
    }
    openCount++;
  }

  @override
  Future<void> delete(String relativePath) async {
    deleteCount++;
    if (failDelete) throw const FileSystemException('فشل مؤقت.');
    files.remove(relativePath);
  }

  @override
  Future<void> removeUnreferenced(Set<String> referencedRelativePaths) async {
    files.removeWhere((path, _) => !referencedRelativePaths.contains(path));
  }
}
