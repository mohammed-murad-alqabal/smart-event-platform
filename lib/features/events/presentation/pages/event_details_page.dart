import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/event_cover.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../program/domain/entities/session.dart';
import '../../../tickets/data/models/ticket_model.dart';
import '../../domain/entities/event.dart';
import '../../domain/registration_policy.dart';

class EventDetailsPage extends ConsumerWidget {
  const EventDetailsPage({super.key, required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogBackendEnabled = ref.watch(
      publicCatalogBackendEnabledProvider,
    );
    final eventState = ref.watch(eventProvider(eventId));
    final sessionsState = ref.watch(sessionsProvider(eventId));
    final registrationCount = ref.watch(
      eventRegistrationCountProvider(eventId),
    );
    final registration = ref.watch(registrationControllerProvider(eventId));
    return Scaffold(
      body: SafeArea(
        child: eventState.when(
          loading: () => const LoadingView(message: 'جارٍ تحميل الفعالية...'),
          error: (_, __) => ErrorView(
            message: 'تعذر قراءة الفعالية المحلية أو من الكتالوج السحابي.',
            onRetry: () => ref.invalidate(eventProvider(eventId)),
          ),
          data: (event) => event == null
              ? const EmptyStateView(
                  title: 'الفعالية غير موجودة',
                  message: 'لم يتم العثور على سجل محلي مطابق.',
                )
              : _EventDetailsBody(
                  event: event,
                  catalogBackendEnabled: catalogBackendEnabled,
                  sessionsState: sessionsState,
                  registrationCount: registrationCount,
                  registration: registration,
                  onRetrySessions: () =>
                      ref.invalidate(sessionsProvider(eventId)),
                  onRegister: () => ref
                      .read(registrationControllerProvider(eventId).notifier)
                      .register(),
                  onCancel: () => _cancel(context, ref),
                  onRetryRegistration: () =>
                      ref.invalidate(registrationControllerProvider(eventId)),
                ),
        ),
      ),
      bottomNavigationBar: DesignBottomNav(
        selectedIndex: 0,
        onTap: (index) => _openParticipantDestination(context, index),
      ),
    );
  }

  void _openParticipantDestination(BuildContext context, int index) {
    final route = switch (index) {
      0 => AppRoutes.home,
      1 => AppRoutes.recommendations,
      2 => AppRoutes.contacts,
      _ => AppRoutes.profile,
    };
    Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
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
          : ref
                    .read(eventProvider(eventId))
                    .valueOrNull
                    ?.isPublicCatalogEvent ==
                true
          ? 'أُلغي المقعد في الكتالوج السحابي.'
          : 'تم إلغاء التسجيل محلياً.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    }
  }
}

class _EventDetailsBody extends StatelessWidget {
  const _EventDetailsBody({
    required this.event,
    required this.catalogBackendEnabled,
    required this.sessionsState,
    required this.registrationCount,
    required this.registration,
    required this.onRetrySessions,
    required this.onRegister,
    required this.onCancel,
    required this.onRetryRegistration,
  });
  final Event event;
  final bool catalogBackendEnabled;
  final AsyncValue<List<Session>> sessionsState;
  final AsyncValue<int> registrationCount;
  final AsyncValue<TicketModel?> registration;
  final VoidCallback onRetrySessions;
  final VoidCallback onRegister;
  final VoidCallback onCancel;
  final VoidCallback onRetryRegistration;

  @override
  Widget build(BuildContext context) => CustomScrollView(
    slivers: [
      SliverAppBar(
        pinned: true,
        expandedHeight: 220,
        centerTitle: true,
        backgroundColor: AppColors.brand,
        foregroundColor: Colors.white,
        title: const Text('تفاصيل الفعالية'),
        flexibleSpace: FlexibleSpaceBar(
          background: Stack(
            fit: StackFit.expand,
            children: [
              EventCover(event: event, height: 220),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      AppColors.brand.withValues(alpha: .72),
                      AppColors.brand.withValues(alpha: .05),
                    ],
                  ),
                ),
              ),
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
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Text(
                  event.description.trim().isEmpty
                      ? 'لا يوجد وصف إضافي لهذه الفعالية.'
                      : event.description,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge
                      ?.copyWith(height: 1.7, color: AppColors.muted),
                ),
              ),
              if (event.organizingEntity.trim().isNotEmpty ||
                  event.purpose.trim().isNotEmpty ||
                  event.targetAudience.trim().isNotEmpty ||
                  event.objectives.isNotEmpty ||
                  event.tracks.isNotEmpty) ...[
                const SizedBox(height: 14),
                _EventMetadataCard(event: event),
              ],
              const SizedBox(height: 18),
              _TagRow(event: event),
              if (event.isPublicCatalogEvent && !catalogBackendEnabled) ...[
                const SizedBox(height: 12),
                const _PublicCatalogUnavailableNotice(),
              ],
              const SizedBox(height: 18),
              _CapacityCard(event: event, registrationCount: registrationCount),
              const SizedBox(height: 18),
              _SessionSummary(
                sessionsState: sessionsState,
                onRetry: onRetrySessions,
              ),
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
                event: event,
                catalogBackendEnabled: catalogBackendEnabled,
                registration: registration,
                registrationCount: registrationCount,
                onRegister: onRegister,
                onCancel: onCancel,
                onRetry: onRetryRegistration,
              ),
              _TicketAction(registration: registration),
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
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            event.title,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          _InfoRow(
            icon: Icons.calendar_month_outlined,
            title: 'التاريخ',
            value: _arabicDate(event.startsAt),
          ),
          _InfoRow(
            icon: Icons.location_on_outlined,
            title: 'الموقع',
            value: event.displayLocation,
          ),
          _InfoRow(
            icon: Icons.schedule_outlined,
            title: 'الوقت',
            value: '${_time(event.startsAt)} – ${_time(event.endsAt)}',
          ),
        ],
      ),
    ),
  );
}

class _EventMetadataCard extends StatelessWidget {
  const _EventMetadataCard({required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'عن الفعالية',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
          ),
          if (event.organizingEntity.trim().isNotEmpty)
            _MetadataLine(
              label: 'الجهة المنظمة',
              value: event.organizingEntity,
            ),
          if (event.purpose.trim().isNotEmpty)
            _MetadataLine(label: 'الغرض', value: event.purpose),
          if (event.targetAudience.trim().isNotEmpty)
            _MetadataLine(
              label: 'الفئة المستهدفة',
              value: event.targetAudience,
            ),
          if (event.objectives.isNotEmpty)
            _MetadataList(label: 'الأهداف', values: event.objectives),
          if (event.tracks.isNotEmpty)
            _MetadataList(label: 'المحاور', values: event.tracks),
        ],
      ),
    ),
  );
}

class _MetadataLine extends StatelessWidget {
  const _MetadataLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: RichText(
      textAlign: TextAlign.right,
      text: TextSpan(
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: AppColors.muted, height: 1.5),
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          TextSpan(text: value),
        ],
      ),
    ),
  );
}

class _MetadataList extends StatelessWidget {
  const _MetadataList({required this.label, required this.values});

  final String label;
  final List<String> values;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        ...values.map(
          (value) => Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text('• $value', textAlign: TextAlign.right),
          ),
        ),
      ],
    ),
  );
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.event});
  final Event event;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.end,
    spacing: 8,
    runSpacing: 8,
    children: [
      _Tag(
        label: _eventStatusLabel(event),
        icon: event.status == 'active'
            ? Icons.event_available_outlined
            : Icons.info_outline,
      ),
      _Tag(label: '${event.capacity} مقعداً', icon: Icons.people_outline),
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

class _PublicCatalogUnavailableNotice extends StatelessWidget {
  const _PublicCatalogUnavailableNotice();

  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFFF4E8),
    child: const Padding(
      padding: EdgeInsets.all(14),
      child: Row(
        children: [
          Icon(Icons.cloud_off_outlined, color: AppColors.accent),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'الكتالوج السحابي غير مفعّل حتى تُنشر قواعد Firestore المراجعة. قد يكون العدد المخزن قديماً؛ لن يتأكد حجز أو إلغاء عبر الإنترنت حالياً.',
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    ),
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
              final progress = event.capacity <= 0
                  ? 0.0
                  : registered / event.capacity;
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
                    value: progress,
                    minHeight: 8,
                    color: remaining == 0 ? AppColors.danger : AppColors.accent,
                    backgroundColor: const Color(0xFFE4E7EC),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${(progress * 100).round()}% مشغولة • $registered مسجل',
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
  const _SessionSummary({required this.sessionsState, required this.onRetry});
  final AsyncValue<List<Session>> sessionsState;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => sessionsState.when(
    loading: () => const Card(
      child: ListTile(
        leading: CircularProgressIndicator(),
        title: Text('جاري قراءة البرنامج...'),
      ),
    ),
    error: (_, __) => Card(
      child: ListTile(
        leading: const Icon(Icons.error_outline, color: AppColors.danger),
        title: const Text('تعذر قراءة البرنامج محلياً.'),
        trailing: IconButton(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          tooltip: 'إعادة المحاولة',
        ),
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
    required this.event,
    required this.catalogBackendEnabled,
    required this.registration,
    required this.registrationCount,
    required this.onRegister,
    required this.onCancel,
    required this.onRetry,
  });
  final Event event;
  final bool catalogBackendEnabled;
  final AsyncValue<TicketModel?> registration;
  final AsyncValue<int> registrationCount;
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
          textAlign: TextAlign.center,
        ),
        OutlinedButton.icon(
          onPressed: onRetry,
          icon: const Icon(Icons.refresh),
          label: const Text('إعادة قراءة حالة التسجيل'),
        ),
      ],
    ),
    data: (ticket) {
      if (ticket != null && ticket.status != 'cancelled') {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ElevatedButton.icon(
              onPressed: null,
              icon: const Icon(Icons.check),
              label: Text(
                event.isPublicCatalogEvent && !catalogBackendEnabled
                    ? 'تذكرة محفوظة محلياً — تعذّر تحديث حالتها'
                    : event.isPublicCatalogEvent
                    ? 'تم تأكيد المقعد (${ticket.status})'
                    : 'تم التسجيل محلياً (${ticket.status})',
              ),
            ),
            TextButton.icon(
              onPressed: event.isPublicCatalogEvent && !catalogBackendEnabled
                  ? null
                  : onCancel,
              icon: const Icon(Icons.cancel_outlined),
              label: Text(
                event.isPublicCatalogEvent && !catalogBackendEnabled
                    ? 'الإلغاء السحابي غير متاح'
                    : 'إلغاء التسجيل',
              ),
            ),
          ],
        );
      }

      final canRegister = _canRegister(
        event,
        registrationCount,
        catalogBackendEnabled: catalogBackendEnabled,
      );
      return ElevatedButton.icon(
        onPressed: canRegister ? onRegister : null,
        icon: const Icon(Icons.how_to_reg),
        label: Text(
          canRegister
              ? ticket == null
                    ? 'التسجيل في الفعالية'
                    : 'إعادة التسجيل'
              : _registrationUnavailableReason(
                  event,
                  registrationCount,
                  catalogBackendEnabled: catalogBackendEnabled,
                ),
        ),
      );
    },
  );
}

class _TicketAction extends StatelessWidget {
  const _TicketAction({required this.registration});
  final AsyncValue<TicketModel?> registration;

  @override
  Widget build(BuildContext context) => registration.when(
    loading: () => const SizedBox.shrink(),
    error: (_, __) => const SizedBox.shrink(),
    data: (ticket) {
      if (ticket == null || ticket.status == 'cancelled') {
        return const SizedBox.shrink();
      }
      return Padding(
        padding: const EdgeInsets.only(top: 2),
        child: TextButton.icon(
          onPressed: () => Navigator.pushNamed(context, AppRoutes.myTicket),
          icon: const Icon(Icons.qr_code_2),
          label: const Text('إظهار تذكرتي'),
        ),
      );
    },
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Icon(icon, color: AppColors.brand, size: 22),
        const SizedBox(width: 10),
        Expanded(
          child: Text(title, style: const TextStyle(color: AppColors.muted)),
        ),
        const SizedBox(width: 10),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.left,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

bool _canRegister(
  Event event,
  AsyncValue<int> registrationCount, {
  required bool catalogBackendEnabled,
}) {
  if (event.isPublicCatalogEvent && !catalogBackendEnabled) return false;
  final now = DateTime.now().toUtc();
  if (!RegistrationPolicy.isOpen(
    status: event.status,
    publicRegistrationEnabled: event.publicRegistrationEnabled,
    startsAt: event.startsAt,
    closesAt: event.registrationClosesAt,
    now: now,
  )) {
    return false;
  }
  return registrationCount.maybeWhen(
    data: (count) => event.capacity > 0 && count < event.capacity,
    orElse: () => true,
  );
}

String _registrationUnavailableReason(
  Event event,
  AsyncValue<int> registrationCount, {
  required bool catalogBackendEnabled,
}) {
  if (event.isPublicCatalogEvent && !catalogBackendEnabled) {
    return 'الحجز السحابي غير متاح في هذه النسخة';
  }
  final now = DateTime.now().toUtc();
  if (!event.publicRegistrationEnabled) return 'التسجيل العام مغلق';
  if (event.status != 'active') return _eventStatusLabel(event);
  if (!event.startsAt.isAfter(now)) return 'بدأت الفعالية';
  final closesAt = event.registrationClosesAt;
  if (closesAt != null && !closesAt.isAfter(now)) return 'التسجيل مغلق';
  if (registrationCount case AsyncData(:final value)
      when event.capacity <= 0 || value >= event.capacity) {
    return 'اكتملت السعة';
  }
  return 'التسجيل غير متاح حالياً';
}

String _eventStatusLabel(Event event) {
  if (event.status == 'active') {
    final now = DateTime.now().toUtc();
    final closesAt = event.registrationClosesAt;
    if (event.startsAt.isAfter(now) &&
        (closesAt == null || closesAt.isAfter(now))) {
      return 'مفتوحة للتسجيل';
    }
    if (event.startsAt.isBefore(now) && event.endsAt.isAfter(now)) {
      return 'نشطة الآن';
    }
  }
  return switch (event.status) {
    'draft' => 'مسودة',
    'completed' => 'مكتملة',
    'cancelled' => 'ملغاة',
    _ => event.status,
  };
}

String _arabicDate(DateTime value) {
  final local = value.toLocal();
  const weekdays = [
    'الأحد',
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
  ];
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  return '${weekdays[local.weekday % 7]} ${local.day} ${months[local.month - 1]} ${local.year}';
}

String _time(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final suffix = local.hour < 12 ? 'ص' : 'م';
  return '$hour:${local.minute.toString().padLeft(2, '0')} $suffix';
}
