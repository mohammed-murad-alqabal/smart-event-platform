import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../program/domain/entities/session.dart';
import '../../../tickets/data/models/ticket_model.dart';
import '../../domain/entities/event.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../../shared/widgets/event_cover.dart';

class EventDetailsPage extends ConsumerWidget {
  const EventDetailsPage({super.key, required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventState = ref.watch(eventProvider(eventId));
    final sessionsState = ref.watch(sessionsProvider(eventId));
    final registrationCount = ref.watch(
      eventRegistrationCountProvider(eventId),
    );
    final registration = ref.watch(registrationControllerProvider(eventId));
    return Scaffold(
      body: SafeArea(
        child: eventState.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const EmptyStateView(
            title: 'تعذر العرض',
            message: 'حدث خطأ أثناء قراءة الفعالية المحلية.',
            icon: Icons.error_outline,
          ),
          data: (event) => event == null
              ? const EmptyStateView(
                  title: 'الفعالية غير موجودة',
                  message: 'لم يتم العثور على سجل محلي مطابق.',
                )
              : _EventDetailsBody(
                  event: event,
                  sessionsState: sessionsState,
                  registrationCount: registrationCount,
                  registration: registration,
                  onRegister: () => ref
                      .read(registrationControllerProvider(eventId).notifier)
                      .register(),
                  onCancel: () => _cancel(context, ref),
                  onRetryRegistration: () =>
                      ref.invalidate(registrationControllerProvider(eventId)),
                ),
        ),
      ),
    );
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إلغاء التسجيل؟'),
        content: const Text(
          'ستصبح التذكرة ملغاة ويمكنك إعادة التسجيل لاحقاً إذا توفرت السعة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('تراجع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('إلغاء التسجيل'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(registrationControllerProvider(eventId).notifier).cancel();
    if (context.mounted) {
      final result = ref.read(registrationControllerProvider(eventId));
      final message = result.hasError
          ? 'تعذر إلغاء التسجيل: ${result.error.toString().replaceFirst('Bad state: ', '')}'
          : 'تم إلغاء التسجيل محلياً.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _EventDetailsBody extends StatelessWidget {
  const _EventDetailsBody({
    required this.event,
    required this.sessionsState,
    required this.registrationCount,
    required this.registration,
    required this.onRegister,
    required this.onCancel,
    required this.onRetryRegistration,
  });
  final Event event;
  final AsyncValue<List<Session>> sessionsState;
  final AsyncValue<int> registrationCount;
  final AsyncValue<TicketModel?> registration;
  final VoidCallback onRegister;
  final VoidCallback onCancel;
  final VoidCallback onRetryRegistration;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverAppBar(
        pinned: true,
        expandedHeight: 220,
        backgroundColor: AppColors.brand,
        foregroundColor: Colors.white,
        title: const Text('تفاصيل الفعالية'),
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(
            fit: StackFit.expand,
            children: [
              EventCover(event: event, height: 220),
              Container(color: AppColors.brand.withValues(alpha: .32)),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Transform.translate(
                offset: const Offset(0, -28),
                child: _EventSummaryCard(event: event),
              ),
              Text(
                event.description,
                style: Theme.of(context).textTheme.bodyLarge
                    ?.copyWith(height: 1.6),
              ),
              const SizedBox(height: 18),
              _TagRow(event: event),
              const SizedBox(height: 18),
              _CapacityCard(event: event, registrationCount: registrationCount),
              const SizedBox(height: 18),
              _SessionSummary(sessionsState: sessionsState),
              const SizedBox(height: 18),
              OutlinedButton.icon(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.sessions,
                  arguments: event.id,
                ),
                icon: const Icon(Icons.view_agenda_outlined),
                label: const Text('عرض البرنامج والجلسات'),
              ),
              const SizedBox(height: 10),
              _RegistrationAction(
                registration: registration,
                onRegister: onRegister,
                onCancel: onCancel,
                onRetry: onRetryRegistration,
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.myTicket),
                icon: const Icon(Icons.qr_code_2),
                label: const Text('فتح تذكرتي'),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

class _EventSummaryCard extends StatelessWidget {
  const _EventSummaryCard({required this.event});
  final Event event;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 3,
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            event.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          _InfoTile(
            icon: Icons.calendar_month,
            title: 'التاريخ',
            value: _date(event.startsAt),
          ),
          _InfoTile(
            icon: Icons.location_on,
            title: 'الموقع',
            value: event.location,
          ),
          _InfoTile(
            icon: Icons.schedule,
            title: 'الوقت',
            value: '${_time(event.startsAt)} - ${_time(event.endsAt)}',
          ),
        ],
      ),
    ),
  );
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.event});
  final Event event;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      _Tag(label: 'فعالية محلية', icon: Icons.wifi_off),
      _Tag(
        label: event.status == 'active' ? 'مفتوحة للتسجيل' : event.status,
        icon: Icons.event_available,
      ),
      _Tag(label: '${event.capacity} مقعد', icon: Icons.people_outline),
    ],
  );
}

class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.icon});
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: Icon(icon, size: 17, color: AppColors.accent),
    label: Text(label),
    side: const BorderSide(color: AppColors.accent),
    backgroundColor: Colors.white,
  );
}

class _CapacityCard extends StatelessWidget {
  const _CapacityCard({required this.event, required this.registrationCount});
  final Event event;
  final AsyncValue<int> registrationCount;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          registrationCount.when(
            loading: () => const ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('السعة المتاحة'),
              subtitle: Text('جارٍ قراءة التسجيلات المحلية...'),
            ),
            error: (_, _) => const ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('السعة المتاحة'),
              subtitle: Text('تعذر قراءة عدد التسجيلات المحلية.'),
            ),
            data: (count) {
              final registered = count.clamp(0, event.capacity);
              final remaining = (event.capacity - registered).clamp(
                0,
                event.capacity,
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'المقاعد المتبقية',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      Text(
                        '$remaining من ${event.capacity}',
                        style: const TextStyle(
                          color: AppColors.brand,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  LinearProgressIndicator(
                    value: registered / event.capacity,
                    minHeight: 8,
                    color: remaining == 0 ? AppColors.danger : AppColors.accent,
                    backgroundColor: const Color(0xFFE4E7EC),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$registered مسجل • $remaining مقعد متاح',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _SessionSummary extends StatelessWidget {
  const _SessionSummary({required this.sessionsState});
  final AsyncValue<List<Session>> sessionsState;

  @override
  Widget build(BuildContext context) => sessionsState.when(
    loading: () => const Card(
      child: ListTile(
        leading: CircularProgressIndicator(),
        title: Text('جاري قراءة البرنامج...'),
      ),
    ),
    error: (_, __) => const Card(
      child: ListTile(
        leading: Icon(Icons.info_outline),
        title: Text('عدد الجلسات غير متاح محلياً'),
      ),
    ),
    data: (sessions) => Card(
      child: ListTile(
        leading: const Icon(
          Icons.view_agenda_outlined,
          color: AppColors.accent,
        ),
        title: const Text('عدد الجلسات'),
        trailing: Text(
          '${sessions.length}',
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.brand,
          ),
        ),
      ),
    ),
  );
}

class _RegistrationAction extends StatelessWidget {
  const _RegistrationAction({
    required this.registration,
    required this.onRegister,
    required this.onCancel,
    required this.onRetry,
  });
  final AsyncValue<TicketModel?> registration;
  final VoidCallback onRegister;
  final VoidCallback onCancel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => registration.when(
    loading: () => const SizedBox(
      height: 52,
      child: Center(child: CircularProgressIndicator()),
    ),
    error: (error, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          error.toString().replaceFirst('Bad state: ', ''),
          style: const TextStyle(color: AppColors.danger),
        ),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة قراءة حالة التسجيل'),
        ),
      ],
    ),
    data: (ticket) => ticket == null || ticket.status == 'cancelled'
        ? ElevatedButton.icon(
            onPressed: onRegister,
            icon: const Icon(Icons.how_to_reg),
            label: Text(
              ticket == null ? 'التسجيل في الفعالية' : 'إعادة التسجيل',
            ),
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ElevatedButton.icon(
                onPressed: null,
                icon: const Icon(Icons.check),
                label: Text('تم التسجيل محلياً (${ticket.status})'),
              ),
              TextButton.icon(
                onPressed: onCancel,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('إلغاء التسجيل'),
              ),
            ],
          ),
  );
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: CircleAvatar(
      backgroundColor: AppColors.brand.withValues(alpha: .1),
      child: Icon(icon, color: AppColors.brand),
    ),
    title: Text(title, style: const TextStyle(color: AppColors.muted)),
    subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
  );
}

String _date(DateTime value) => '${value.day}/${value.month}/${value.year}';
String _time(DateTime value) =>
    '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
