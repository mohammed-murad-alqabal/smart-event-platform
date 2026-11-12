import 'dart:io';

import 'package:file_picker/file_picker.dart';

final class PickedSessionAttachment {
  const PickedSessionAttachment({
    required this.name,
    required this.sizeBytes,
    required this.openRead,
  });

  final String name;
  final int? sizeBytes;
  final Stream<List<int>> Function() openRead;
}

abstract interface class SessionAttachmentPicker {
  Future<PickedSessionAttachment?> pickOne();
}

final class FilePickerSessionAttachmentPicker
    implements SessionAttachmentPicker {
  const FilePickerSessionAttachmentPicker();

  static const allowedExtensions = <String>['pdf', 'ppt', 'pptx'];

  @override
  Future<PickedSessionAttachment?> pickOne() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      allowMultiple: false,
      withData: false,
      withReadStream: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    final stream = file.readStream;
    if (stream != null) {
      return PickedSessionAttachment(
        name: file.name,
        sizeBytes: file.size > 0 ? file.size : null,
        openRead: () => stream,
      );
    }

    final path = file.path;
    if (path != null) {
      return PickedSessionAttachment(
        name: file.name,
        sizeBytes: file.size > 0 ? file.size : null,
        openRead: () => File(path).openRead(),
      );
    }

    final bytes = file.bytes;
    if (bytes != null) {
      return PickedSessionAttachment(
        name: file.name,
        sizeBytes: file.size > 0 ? file.size : null,
        openRead: () => Stream<List<int>>.value(bytes),
      );
    }

    throw const FileSystemException(
      'تعذر قراءة الملف الذي اخترته. اختره من الجهاز مرة أخرى.',
    );
  }
}
