import '../entities/event.dart';

abstract interface class EventRepository {
  Future<List<Event>> list({String? organizerId});
  Future<Event?> findById(String id);
  Future<void> save(Event event);
  Future<void> update(Event event);
  Future<void> delete(String id);
}
