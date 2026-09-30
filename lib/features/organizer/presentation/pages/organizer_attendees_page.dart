import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/organizer_management_service.dart';

class OrganizerAttendeesPage extends ConsumerStatefulWidget {
  const OrganizerAttendeesPage({super.key, this.initialEventId});

  final String? initialEventId;

  @override
  ConsumerState<OrganizerAttendeesPage> createState() =>
      _OrganizerAttendeesPageState();
}

class _OrganizerAttendeesPageState
    extends ConsumerState<OrganizerAttendeesPage> {
  final searchController = TextEditingController();
  String? selectedEventId;
  String filter = 'all';

  @override
  void initState() {
    super.initState();
    selectedEventId = widget.initialEventId;
    searchController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('إدارة المشاركين')),
    body: ref
        .watch(organizerEventsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyStateView(
            title: 'تعذر تحميل فعالياتك',
            message: _message(error),
            icon: Icons.error_outline,
          ),
          data: (events) {
            final validSelection =
                events.any((event) => event.id == selectedEventId)
                ? selectedEventId
                : null;
            if (validSelection != selectedEventId) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => selectedEventId = validSelection);
              });
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: DropdownButtonFormField<String?>(
                    initialValue: validSelection,
                    decoration: const InputDecoration(labelText: 'الفعالية'),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('كل فعالياتي'),
                      ),
                      ...events.map(
                        (event) => DropdownMenuItem<String?>(
                          value: event.id,
                          child: Text(event.title),
                        ),
                      ),
                    ],
                    onChanged: (value) =>
                        setState(() => selectedEventId = value),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: TextField(
                    controller: searchController,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'بحث بالاسم أو البريد',
                      suffixIcon: Icon(Icons.manage_search),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'all', label: Text('الكل')),
                      ButtonSegment(value: 'attended', label: Text('حضر')),
                      ButtonSegment(value: 'pending', label: Text('لم يحضر')),
                    ],
                    selected: {filter},
                    onSelectionChanged: (value) =>
                        setState(() => filter = value.first),
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: ref
                      .watch(organizerAttendeesProvider(validSelection))
                      .when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, _) => EmptyStateView(
                          title: 'تعذر تحميل المشاركين',
                          message: _message(error),
                          icon: Icons.error_outline,
                        ),
                        data: (attendees) =>
                            _AttendeeList(attendees: _filtered(attendees)),
                      ),
                ),
              ],
            );
          },
        ),
  );

  List<OrganizerAttendee> _filtered(List<OrganizerAttendee> attendees) {
    final query = searchController.text.trim().toLowerCase();
    return attendees.where((attendee) {
      final matchesSearch =
          query.isEmpty ||
          attendee.name.toLowerCase().contains(query) ||
          attendee.email.toLowerCase().contains(query);
      final matchesFilter =
          filter == 'all' ||
          (filter == 'attended' && attendee.hasAttended) ||
          (filter == 'pending' && !attendee.hasAttended);
      return matchesSearch && matchesFilter;
    }).toList();
  }

  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _AttendeeList extends StatelessWidget {
  const _AttendeeList({required this.attendees});

  final List<OrganizerAttendee> attendees;

  @override
  Widget build(BuildContext context) {
    if (attendees.isEmpty) {
      return const EmptyStateView(
        title: 'لا توجد نتائج',
        message: 'لا توجد تسجيلات مطابقة للفلاتر الحالية.',
        icon: Icons.people_outline,
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: attendees.length,
      itemBuilder: (context, index) {
        final attendee = attendees[index];
        final attended = attendee.hasAttended;
        return Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: attended ? AppColors.success : AppColors.brand,
              child: Icon(
                attended ? Icons.check : Icons.person,
                color: Colors.white,
              ),
            ),
            title: Text(
              attendee.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${attendee.email}\n${attendee.eventTitle} • ${attendee.attendedSessions} جلسة حضور',
            ),
            isThreeLine: true,
            trailing: Chip(
              avatar: Icon(
                attended ? Icons.check_circle : Icons.event_available,
                size: 16,
                color: attended ? AppColors.success : AppColors.accent,
              ),
              label: Text(attended ? 'حضر' : 'مسجل'),
            ),
          ),
        );
      },
    );
  }
}
