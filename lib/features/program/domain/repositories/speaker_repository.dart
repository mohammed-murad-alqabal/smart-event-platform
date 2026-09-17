import '../entities/speaker.dart';

abstract interface class SpeakerRepository {
  Future<List<Speaker>> listByEvent(String eventId);
  Future<Speaker?> findById(String id);
  Future<void> save(Speaker speaker);
  Future<void> update(Speaker speaker);
  Future<void> delete(String id);
}
