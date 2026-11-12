class CloudSessionAttachment {
  const CloudSessionAttachment({
    required this.eventId,
    required this.sessionId,
    required this.id,
    required this.fileName,
    required this.extension,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256,
    required this.storagePath,
    required this.uploadedAt,
  });

  final String eventId;
  final String sessionId;
  final String id;
  final String fileName;
  final String extension;
  final String mimeType;
  final int sizeBytes;
  final String sha256;
  final String storagePath;
  final DateTime uploadedAt;
}

class AttachmentCloudConsent {
  const AttachmentCloudConsent({
    required this.available,
    required this.enabled,
    this.consentedAt,
  });

  final bool available;
  final bool enabled;
  final DateTime? consentedAt;
}
