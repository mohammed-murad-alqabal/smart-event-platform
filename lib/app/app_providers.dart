import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'local_app_data.dart';
import '../features/events/domain/entities/event.dart';
import '../features/program/domain/entities/session.dart';
import '../features/tickets/data/models/ticket_model.dart';

final localAppDataProvider = FutureProvider<LocalAppData>((ref) async {
  final data = await LocalAppData.open();
  ref.onDispose(() => data.database.close());
  return data;
});

final eventsProvider = FutureProvider<List<Event>>((ref) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.listEvents();
});

final organizerEventsProvider = FutureProvider<List<Event>>((ref) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.listEvents(organizerId: 'organizer-demo');
});

final eventProvider = FutureProvider.family<Event?, String>((ref, eventId) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.events.findById(eventId);
});

final sessionsProvider = FutureProvider.family<List<Session>, String>((ref, eventId) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.listSessions(eventId);
});

final currentTicketProvider = FutureProvider<TicketModel?>((ref) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.currentTicket('participant-demo');
});

final ticketEventProvider = FutureProvider.family<Event?, TicketModel>((ref, ticket) async {
  final data = await ref.watch(localAppDataProvider.future);
  return data.eventForTicket(ticket);
});

class RegistrationController extends FamilyAsyncNotifier<TicketModel?, String> {
  late String _eventId;

  @override
  Future<TicketModel?> build(String eventId) async {
    _eventId = eventId;
    return null;
  }

  Future<void> register() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final data = await ref.read(localAppDataProvider.future);
      final ticket = await data.registerForEvent(eventId: _eventId, userId: 'participant-demo');
      ref.invalidate(currentTicketProvider);
      return ticket;
    });
  }
}

final registrationControllerProvider = AsyncNotifierProviderFamily<RegistrationController, TicketModel?, String>(RegistrationController.new);

class SavedSessionController extends FamilyAsyncNotifier<bool, String> {
  late String _sessionId;

  @override
  Future<bool> build(String sessionId) async {
    _sessionId = sessionId;
    return false;
  }

  Future<void> save() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final data = await ref.read(localAppDataProvider.future);
      await data.saveSessionForUser(userId: 'participant-demo', sessionId: _sessionId);
      return true;
    });
  }
}

final savedSessionControllerProvider = AsyncNotifierProviderFamily<SavedSessionController, bool, String>(SavedSessionController.new);
