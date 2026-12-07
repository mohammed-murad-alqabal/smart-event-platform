import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

final class StoredSessionAttachmentFile {
  const StoredSessionAttachmentFile({
    required this.relativePath,
    required this.sha256,
    required this.sizeBytes,
  });

  final String relativePath;
  final String sha256;
  final int sizeBytes;
}

abstract interface class SessionAttachmentFileStore {
  Future<StoredSessionAttachmentFile> save({
    required String sessionId,
    required String attachmentId,
    required String extension,
    required int? expectedSizeBytes,
    required Stream<List<int>> contents,
  });

  Future<bool> exists(String relativePath);

  Future<Uint8List> readBytes(String relativePath);

  Future<void> open(String relativePath);

  Future<void> delete(String relativePath);

  Future<void> removeUnreferenced(Set<String> referencedRelativePaths);
}

final class LocalSessionAttachmentFileStore
    implements SessionAttachmentFileStore {
  LocalSessionAttachmentFileStore({
    String scopeId = 'guest',
    Future<Directory> Function()? supportDirectory,
    Future<void> Function(String path)? opener,
  }) : _scopeId = scopeId,
       _supportDirectory = supportDirectory ?? getApplicationSupportDirectory,
       _opener = opener;

  final String _scopeId;
  final Future<Directory> Function() _supportDirectory;
  final Future<void> Function(String path)? _opener;
  Future<Directory>? _rootFuture;

  static const maxFileSizeBytes = 25 * 1024 * 1024;

  String get _scopeSegment =>
      base64Url.encode(utf8.encode(_scopeId)).replaceAll('=', '');

  String _scopePath(Directory root) => _scopeId == 'device'
      ? p.join(root.path, 'session_materials')
      : p.join(root.path, 'session_materials', _scopeSegment);

  String _writePath(Directory root) => _scopeId == 'device'
      ? p.join(root.path, 'session_materials', _scopeSegment)
      : _scopePath(root);

  Future<Directory> get _root async => _rootFuture ??= _supportDirectory();

  @override
  Future<StoredSessionAttachmentFile> save({
    required String sessionId,
    required String attachmentId,
    required String extension,
    required int? expectedSizeBytes,
    required Stream<List<int>> contents,
  }) async {
    if (expectedSizeBytes != null &&
        (expectedSizeBytes < 1 || expectedSizeBytes > maxFileSizeBytes)) {
      throw const FileSystemException('حجم الملف غير مسموح.');
    }
    final root = await _root;
    final sessionSegment = base64Url
        .encode(utf8.encode(sessionId))
        .replaceAll('=', '');
    final directory = Directory(p.join(_writePath(root), sessionSegment));
    await directory.create(recursive: true);

    final normalizedExtension = extension.toLowerCase();
    final temporary = File(p.join(directory.path, '.$attachmentId.part'));
    final destination = File(
      p.join(directory.path, '$attachmentId.$normalizedExtension'),
    );
    try {
      var actualSize = 0;
      final sink = temporary.openWrite();
      try {
        await for (final chunk in contents) {
          actualSize += chunk.length;
          if (actualSize > maxFileSizeBytes) {
            throw const FileSystemException(
              'الحد الأقصى لحجم الملف هو 25 MiB.',
            );
          }
          sink.add(chunk);
        }
        await sink.flush();
      } finally {
        await sink.close();
      }
      if (actualSize == 0) {
        throw const FileSystemException('الملف فارغ.');
      }
      if (expectedSizeBytes != null && actualSize != expectedSizeBytes) {
        throw const FileSystemException(
          'لم يطابق حجم الملف المختار المحتوى المقروء.',
        );
      }
      if (await temporary.length() != actualSize) {
        throw const FileSystemException('تعذر التحقق من حجم الملف المحفوظ.');
      }
      await _validateSignature(temporary, normalizedExtension, actualSize);
      final digest = sha256.convert(await temporary.readAsBytes()).toString();
      await temporary.rename(destination.path);
      final relativePath = p.relative(destination.path, from: root.path);
      return StoredSessionAttachmentFile(
        relativePath: relativePath,
        sha256: digest,
        sizeBytes: actualSize,
      );
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      if (await destination.exists()) await destination.delete();
      rethrow;
    }
  }

  Future<void> _validateSignature(
    File file,
    String extension,
    int sizeBytes,
  ) async {
    final prefixLength = min(sizeBytes, 1024);
    final prefix = await file.openRead(0, prefixLength).first;
    bool hasSequence(List<int> sequence) {
      for (var start = 0; start + sequence.length <= prefix.length; start++) {
        var matches = true;
        for (var offset = 0; offset < sequence.length; offset++) {
          if (prefix[start + offset] != sequence[offset]) {
            matches = false;
            break;
          }
        }
        if (matches) return true;
      }
      return false;
    }

    final valid = switch (extension) {
      'pdf' => hasSequence(const [0x25, 0x50, 0x44, 0x46, 0x2d]),
      'pptx' =>
        prefix.length >= 4 &&
            prefix[0] == 0x50 &&
            prefix[1] == 0x4b &&
            prefix[2] == 0x03 &&
            prefix[3] == 0x04,
      'ppt' =>
        prefix.length >= 8 &&
            const [0xd0, 0xcf, 0x11, 0xe0, 0xa1, 0xb1, 0x1a, 0xe1]
                .asMap()
                .entries
                .every((entry) => prefix[entry.key] == entry.value),
      _ => false,
    };
    if (!valid) {
      throw const FileSystemException(
        'محتوى الملف لا يطابق امتداد PDF أو PowerPoint المسموح.',
      );
    }
  }

  @override
  Future<bool> exists(String relativePath) async =>
      _resolve(relativePath).then((file) => file.exists());

  @override
  Future<Uint8List> readBytes(String relativePath) async {
    final file = await _resolve(relativePath);
    if (!await file.exists()) {
      throw const FileSystemException('الملف غير موجود على هذا الجهاز.');
    }
    final size = await file.length();
    if (size < 1 || size > maxFileSizeBytes) {
      throw const FileSystemException('حجم الملف المحلي غير صالح للقراءة.');
    }
    return file.readAsBytes();
  }

  @override
  Future<void> open(String relativePath) async {
    final file = await _resolve(relativePath);
    if (!await file.exists()) {
      throw const FileSystemException('الملف غير موجود على هذا الجهاز.');
    }
    final opener = _opener;
    if (opener != null) {
      await opener(file.path);
      return;
    }
    final result = await OpenFilex.open(file.path);
    if (result.type != ResultType.done) {
      throw FileSystemException(
        result.message.isEmpty ? 'تعذر فتح الملف.' : result.message,
      );
    }
  }

  @override
  Future<void> delete(String relativePath) async {
    final file = await _resolve(relativePath);
    if (await file.exists()) await file.delete();
  }

  @override
  Future<void> removeUnreferenced(Set<String> referencedRelativePaths) async {
    final root = await _root;
    // Legacy files remain under their original account directories. Cleanup
    // touches only the device-owned directory created by this version.
    final materials = Directory(_writePath(root));
    if (!await materials.exists()) return;

    await for (final entity in materials.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final relativePath = p.relative(entity.path, from: root.path);
      if (!referencedRelativePaths.contains(relativePath)) {
        await entity.delete();
      }
    }

    final directories = await materials
        .list(recursive: true, followLinks: false)
        .where((entity) => entity is Directory)
        .cast<Directory>()
        .toList();
    directories.sort((a, b) => b.path.length.compareTo(a.path.length));
    for (final directory in directories) {
      if (await directory.list().isEmpty) await directory.delete();
    }
    if (await materials.list().isEmpty) await materials.delete();
  }

  Future<File> _resolve(String relativePath) async {
    final root = await _root;
    final scopePath = _scopePath(root);
    final normalized = p.normalize(relativePath);
    final target = p.normalize(p.join(root.path, normalized));
    if (p.isAbsolute(normalized) ||
        normalized == '.' ||
        normalized.startsWith('..') ||
        !p.isWithin(scopePath, target)) {
      throw ArgumentError.value(relativePath, 'relativePath', 'Invalid path.');
    }
    return File(target);
  }
}
