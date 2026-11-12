import 'dart:typed_data';

import '../entities/cloud_session_attachment.dart';

class SessionAttachmentCloudException implements Exception {
  const SessionAttachmentCloudException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract interface class SessionAttachmentCloudGateway {
  Future<AttachmentCloudConsent> readConsent(String eventId);

  Future<void> setConsent(String eventId, {required bool enabled});

  Future<List<CloudSessionAttachment>> listForSession({
    required String eventId,
    required String sessionId,
  });

  Future<void> upload(CloudSessionAttachment attachment, Uint8List bytes);

  Future<Uint8List> download(CloudSessionAttachment attachment);

  Future<void> delete(CloudSessionAttachment attachment);
}
