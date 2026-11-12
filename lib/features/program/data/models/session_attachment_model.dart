import '../../domain/entities/session_attachment.dart';

final class SessionAttachmentModel extends SessionAttachment {
  const SessionAttachmentModel({
    required super.id,
    required super.sessionId,
    required super.fileName,
    required super.extension,
    required super.mimeType,
    required super.sizeBytes,
    required super.sha256,
    required super.createdAt,
    super.isAvailable,
  });

  factory SessionAttachmentModel.fromMap(
    Map<String, Object?> map, {
    bool isAvailable = true,
  }) => SessionAttachmentModel(
    id: map['id']! as String,
    sessionId: map['session_id']! as String,
    fileName: map['file_name']! as String,
    extension: map['extension']! as String,
    mimeType: map['mime_type']! as String,
    sizeBytes: map['size_bytes']! as int,
    sha256: map['sha256']! as String,
    createdAt: DateTime.parse(map['created_at']! as String),
    isAvailable: isAvailable,
  );

  Map<String, Object?> toMap({String status = 'active'}) => {
    'id': id,
    'session_id': sessionId,
    'file_name': fileName,
    'extension': extension,
    'mime_type': mimeType,
    'size_bytes': sizeBytes,
    'sha256': sha256,
    'status': status,
    'created_at': createdAt.toUtc().toIso8601String(),
  };
}
