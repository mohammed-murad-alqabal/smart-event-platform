import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../events/data/repositories/public_event_gateway.dart';
import '../../../events/domain/entities/event.dart';
import '../../../tickets/data/services/ticket_pdf_service.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/organizer_management_service.dart';

class OrganizerAttendeesPage extends ConsumerStatefulWidget {
  const OrganizerAttendeesPage({
    super.key,
    this.initialEventId,
    this.embedded = false,
  });

  final String? initialEventId;
  final bool embedded;

  @override
  ConsumerState<OrganizerAttendeesPage> createState() =>
      _OrganizerAttendeesPageState();
}

class _OrganizerAttendeesPageState
    extends ConsumerState<OrganizerAttendeesPage> {
  final searchController = TextEditingController();
  String? selectedEventId;
  String filter = 'all';
  bool _exportingBadges = false;

  @override
  void initState() {
    super.initState();
    selectedEventId = widget.initialEventId;
    searchController.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    searchController.removeListener(_onSearchChanged);
    searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final content = Directionality(
      textDirection: TextDirection.rtl,
      child: _content(),
    );
    if (widget.embedded) return content;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const DesignHeader(title: 'المشاركون', organizer: true),
              const OfflineBanner(),
              Expanded(child: content),
            ],
          ),
        ),
        bottomNavigationBar: DesignBottomNav(
          selectedIndex: 2,
          organizer: true,
          onTap: _navigateFromBottomNav,
        ),
      ),
    );
  }

  Widget _content() => ref
      .watch(organizerEventsProvider)
      .when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: _message(error),
          onRetry: () => ref.invalidate(organizerEventsProvider),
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
          if (events.isEmpty) {
            return const EmptyStateView(
              title: 'لا توجد فعاليات',
              message: 'أضف فعالية من لوحة المنظم لتظهر تسجيلات المشاركين هنا.',
              icon: Icons.event_busy_outlined,
            );
          }

          final attendeesAsync = ref.watch(
            organizerAttendeesProvider(validSelection),
          );
          final cloudPublishedSelection =
              validSelection != null &&
              events.any(
                (event) => event.id == validSelection && event.isPublished,
              );
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String?>(
                        initialValue: validSelection,
                        decoration: const InputDecoration(
                          labelText: 'الفعالية',
                          prefixIcon: Icon(Icons.event_outlined),
                        ),
                        items: [
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('كل فعالياتي'),
                          ),
                          ...events.map(
                            (event) => DropdownMenuItem<String?>(
                              value: event.id,
                              child: Text(
                                event.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (value) =>
                            setState(() => selectedEventId = value),
                      ),
                    ),
                    IconButton(
                      tooltip: 'تحديث المشاركين',
                      onPressed: () {
                        ref.invalidate(
                          organizerAttendeesProvider(validSelection),
                        );
                        if (cloudPublishedSelection) {
                          ref.invalidate(
                            organizerPublicEventSummaryProvider(validSelection),
                          );
                        }
                      },
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ),
              if (!cloudPublishedSelection)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: TextField(
                    controller: searchController,
                    textInputAction: TextInputAction.search,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'ابحث عن مشارك...',
                      suffixIcon: Icon(Icons.manage_search),
                    ),
                  ),
                ),
              if (!cloudPublishedSelection)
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
                child: cloudPublishedSelection
                    ? _PublicAggregateOnly(
                        eventId: validSelection,
                        summary: ref.watch(
                          organizerPublicEventSummaryProvider(validSelection),
                        ),
                        onRetry: () => ref.invalidate(
                          organizerPublicEventSummaryProvider(validSelection),
                        ),
                      )
                    : attendeesAsync.when(
                        loading: () => const LoadingView(
                          message: 'جاري قراءة المشاركين من SQLite...',
                        ),
                        error: (error, _) => ErrorView(
                          message: _message(error),
                          onRetry: () => ref.invalidate(
                            organizerAttendeesProvider(validSelection),
                          ),
                        ),
                        data: (attendees) {
                          final filtered = _filtered(attendees);
                          final selectedEvent = validSelection == null
                              ? null
                              : events.firstWhere(
                                  (event) => event.id == validSelection,
                                );
                          return Column(
                            children: [
                              _AttendeeSummary(attendees: filtered),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  4,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        if (selectedEvent != null)
                                          OutlinedButton.icon(
                                            onPressed: _exportingBadges
                                                ? null
                                                : () => _exportBadges(
                                                    selectedEvent,
                                                  ),
                                            icon: _exportingBadges
                                                ? const SizedBox.square(
                                                    dimension: 18,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2,
                                                        ),
                                                  )
                                                : const Icon(
                                                    Icons.qr_code_2_outlined,
                                                  ),
                                            label: Text(
                                              _exportingBadges
                                                  ? 'جارٍ إنشاء PDF…'
                                                  : 'PDF بطاقات التذاكر',
                                            ),
                                          ),
                                        OutlinedButton.icon(
                                          onPressed: filtered.isEmpty
                                              ? null
                                              : () => _exportCsv(filtered),
                                          icon: const Icon(
                                            Icons.download_outlined,
                                          ),
                                          label: const Text('تصدير CSV المحلي'),
                                        ),
                                      ],
                                    ),
                                    if (selectedEvent != null)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 6),
                                        child: Text(
                                          'يشمل التذاكر الصادرة الموجودة محلياً لهذا الحساب فقط؛ لا تتاح قائمة المشاركين السحابية هنا.',
                                          style: TextStyle(
                                            color: AppColors.muted,
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Expanded(
                                child: _AttendeeList(attendees: filtered),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          );
        },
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

  Future<void> _exportCsv(List<OrganizerAttendee> attendees) async {
    try {
      final base = await getApplicationDocumentsDirectory();
      final directory = Directory('${base.path}/reports');
      await directory.create(recursive: true);
      final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;
      final eventPart = selectedEventId == null
          ? 'all'
          : _safe(selectedEventId!);
      final file = File(
        '${directory.path}/organizer_attendees_${eventPart}_$timestamp.csv',
      );
      final rows = <List<String>>[
        [
          'name',
          'email',
          'event',
          'registered_at',
          'ticket_status',
          'attended_sessions',
        ],
        ...attendees.map(
          (attendee) => [
            attendee.name,
            attendee.email,
            attendee.eventTitle,
            attendee.registeredAt.toIso8601String(),
            attendee.ticketStatus ?? 'missing',
            '${attendee.attendedSessions}',
          ],
        ),
      ];
      await file.writeAsString(
        rows.map((row) => row.map(_escapeCsv).join(',')).join('\n'),
        encoding: utf8,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ ملف المشاركين محلياً: ${file.path}')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر تصدير المشاركين: ${_message(error)}')),
      );
    }
  }

  Future<void> _exportBadges(Event event) async {
    if (_exportingBadges) return;
    setState(() => _exportingBadges = true);
    try {
      final actor = await ref.read(currentUserProvider.future);
      if (actor == null) throw StateError('يجب تسجيل الدخول أولاً.');
      final data = await ref.read(localAppDataProvider.future);
      final records = await data.organizerManagement.listIssuedBadgeRecords(
        actor: actor,
        eventId: event.id,
      );
      if (!mounted) return;
      if (records.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لا توجد تذاكر صادرة محفوظة محلياً لهذه الفعالية.'),
          ),
        );
        return;
      }

      final service = ref.read(ticketPdfServiceProvider);
      final file = await service.exportBatch(
        event: event,
        badges: records
            .map(
              (record) => TicketBadgePdfEntry(
                participantName: record.participantName,
                ticketId: record.ticketId,
                qrNonce: record.qrNonce,
              ),
            )
            .toList(growable: false),
      );
      if (!mounted) return;
      try {
        await service.open(file);
      } on Object catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'تم حفظ ${records.length} بطاقة PDF، لكن تعذر فتحها: ${file.path} — ${_message(error)}',
            ),
          ),
        );
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('تم إنشاء وفتح PDF يضم ${records.length} بطاقة.'),
          ),
        );
      }
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر إنشاء PDF للبطاقات: ${_message(error)}')),
      );
    } finally {
      if (mounted) setState(() => _exportingBadges = false);
    }
  }

  void _navigateFromBottomNav(int value) {
    final route = switch (value) {
      0 => AppRoutes.organizer,
      1 => AppRoutes.organizer,
      3 => AppRoutes.exportReports,
      4 => AppRoutes.settings,
      _ => null,
    };
    if (route != null) Navigator.pushReplacementNamed(context, route);
  }

  static String _escapeCsv(String value) => '"${value.replaceAll('"', '""')}"';
  static String _safe(String value) =>
      value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _PublicAggregateOnly extends StatelessWidget {
  const _PublicAggregateOnly({
    required this.eventId,
    required this.summary,
    required this.onRetry,
  });

  final String eventId;
  final AsyncValue<OrganizerEventSummary> summary;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => summary.when(
    loading: () => const LoadingView(message: 'جاري جلب الإجمالي السحابي...'),
    error: (error, _) => ErrorView(
      message: error.toString().replaceFirst('Bad state: ', ''),
      onRetry: onRetry,
    ),
    data: (value) => Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              _SummaryCard(
                label: 'إجمالي المسجلين',
                value: '${value.registeredCount}',
                color: AppColors.brand,
              ),
              const SizedBox(width: 8),
              _SummaryCard(
                label: 'المقاعد المتبقية',
                value: '${value.remainingCapacity}',
                color: AppColors.success,
              ),
              const SizedBox(width: 8),
              _SummaryCard(
                label: 'السعة',
                value: '${value.capacity}',
                color: AppColors.accent,
              ),
            ],
          ),
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 20, vertical: 6),
          child: Text(
            'تعرض هذه الصفحة العدد الإجمالي فقط وفق سياسة الخصوصية؛ لا تُتاح أسماء المشاركين أو معلوماتهم ولا تصدير roster للفعاليات المنشورة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12, height: 1.5),
          ),
        ),
        Expanded(
          child: EmptyStateView(
            title: 'قائمة الأفراد غير متاحة',
            message: 'رقم الفعالية: $eventId',
            icon: Icons.privacy_tip_outlined,
          ),
        ),
      ],
    ),
  );
}

class _AttendeeSummary extends StatelessWidget {
  const _AttendeeSummary({required this.attendees});

  final List<OrganizerAttendee> attendees;

  @override
  Widget build(BuildContext context) {
    final attended = attendees.where((item) => item.hasAttended).length;
    final pending = attendees.length - attended;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _SummaryCard(
            label: 'الكل',
            value: '${attendees.length}',
            color: AppColors.brand,
          ),
          const SizedBox(width: 8),
          _SummaryCard(
            label: 'حضر',
            value: '$attended',
            color: AppColors.success,
          ),
          const SizedBox(width: 8),
          _SummaryCard(
            label: 'لم يحضر',
            value: '$pending',
            color: AppColors.accent,
          ),
        ],
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: DesignCard(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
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
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: attendees.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final attendee = attendees[index];
        final attended = attendee.hasAttended;
        final ticket = attendee.ticketStatus ?? 'لا توجد تذكرة';
        return Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 5,
            ),
            leading: CircleAvatar(
              backgroundColor: attended ? AppColors.success : AppColors.brand,
              child: Text(
                attendee.name.trim().isEmpty
                    ? '?'
                    : attendee.name.trim().substring(0, 1),
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            title: Text(
              attendee.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${attendee.email}\n${attendee.eventTitle}\n$ticket • ${attendee.attendedSessions} جلسة حضور',
            ),
            isThreeLine: true,
            trailing: StatusPill(
              label: attended ? 'حضر' : 'لم يحضر',
              color: attended ? AppColors.success : AppColors.muted,
              icon: attended ? Icons.check_circle : Icons.schedule_outlined,
            ),
          ),
        );
      },
    );
  }
}
