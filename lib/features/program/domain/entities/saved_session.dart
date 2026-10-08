class SavedSession {
  const SavedSession({
    required this.id,
    required this.userId,
    required this.sessionId,
    required this.savedAt,
  });
  final String id;
  final String userId;
  final String sessionId;
  final DateTime savedAt;
}
