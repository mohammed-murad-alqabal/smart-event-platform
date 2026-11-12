class SessionAttachment {
  const SessionAttachment({
    required this.id,
    required this.sessionId,
    required this.fileName,
    required this.extension,
    required this.mimeType,
    required this.sizeBytes,
    required this.sha256,
    required this.createdAt,
    this.isAvailable = true,
  });

  final String id;
  final String sessionId;
  final String fileName;
  final String extension;
  final String mimeType;
  final int sizeBytes;
  final String sha256;
  final DateTime createdAt;
  final bool isAvailable;

  SessionAttachment withAvailability(bool value) => SessionAttachment(
    id: id,
    sessionId: sessionId,
    fileName: fileName,
    extension: extension,
    mimeType: mimeType,
    sizeBytes: sizeBytes,
    sha256: sha256,
    createdAt: createdAt,
    isAvailable: value,
  );
}
