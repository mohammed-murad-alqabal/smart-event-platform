import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../events/domain/entities/event.dart';
import '../../data/models/ticket_model.dart';

class MyTicketsPage extends ConsumerWidget {
  const MyTicketsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _TicketsScaffold(
      child: ref
          .watch(currentTicketsProvider)
          .when(
            loading: () =>
                const LoadingView(message: 'جارٍ تحميل تذاكرك المحلية...'),
            error: (error, _) => ErrorView(
              message: 'تعذر تحميل التذاكر المحلية: $error',
              onRetry: () => ref.invalidate(currentTicketsProvider),
            ),
            data: (tickets) => _TicketsContent(tickets: tickets),
          ),
    );
  }
}

class _TicketsScaffold extends StatelessWidget {
  const _TicketsScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.brand,
        body: SafeArea(
          child: Column(
            children: [
              const _TicketsHeader(),
              Expanded(
                child: ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(30),
                  ),
                  child: ColoredBox(color: AppColors.surface, child: child),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TicketsHeader extends StatelessWidget {
  const _TicketsHeader();

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    return SizedBox(
      height: 118,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (canPop)
            PositionedDirectional(
              start: 10,
              top: 18,
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                color: Colors.white,
                tooltip: 'رجوع',
                icon: const Icon(Icons.arrow_forward_ios_rounded),
              ),
            ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _AccentLine(width: canPop ? 34 : 42),
              const SizedBox(width: 14),
              const Text(
                'تذاكري',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 14),
              _AccentLine(width: canPop ? 34 : 42),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccentLine extends StatelessWidget {
  const _AccentLine({required this.width});

  final double width;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: 3,
    decoration: BoxDecoration(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(10),
    ),
  );
}

class _TicketsContent extends ConsumerWidget {
  const _TicketsContent({required this.tickets});

  final List<TicketModel> tickets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (tickets.isEmpty) {
      return const SingleChildScrollView(
        padding: EdgeInsets.all(28),
        child: SizedBox(
          height: 300,
          child: EmptyStateView(
            title: 'لا توجد تذاكر',
            message: 'سجّل في فعالية لتصدر تذكرتك المحلية.',
            icon: Icons.confirmation_num_outlined,
          ),
        ),
      );
    }

    final entries = tickets
        .map(
          (ticket) => _TicketEntry(
            ticket: ticket,
            eventState: ref.watch(ticketEventProvider(ticket)),
          ),
        )
        .toList();
    final active = entries.where((entry) => entry.isActive).toList()
      ..sort((a, b) => a.event!.startsAt.compareTo(b.event!.startsAt));
    final past = entries.where((entry) => entry.isPast).toList()
      ..sort((a, b) => b.sortDate.compareTo(a.sortDate));
    final unresolved = entries.where((entry) => entry.isUnresolved).toList();
    final userName = ref.watch(currentUserProvider).valueOrNull?.name;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 22, 16, 28),
      children: [
        if (active.isNotEmpty) ...[
          const _SectionHeading(
            title: 'تذاكر نشطة',
            icon: Icons.confirmation_num_outlined,
          ),
          const SizedBox(height: 12),
          _TicketCard(entry: active.first, userName: userName, featured: true),
          if (active.length > 1) ...[
            const SizedBox(height: 14),
            ...active
                .skip(1)
                .map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TicketCard(entry: entry, userName: userName),
                  ),
                ),
          ],
        ],
        if (unresolved.isNotEmpty) ...[
          if (active.isNotEmpty) const SizedBox(height: 10),
          const _SectionHeading(
            title: 'تذاكر تحتاج إلى التحقق',
            icon: Icons.warning_amber_rounded,
          ),
          const SizedBox(height: 12),
          ...unresolved.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _UnresolvedTicketCard(entry: entry),
            ),
          ),
        ],
        if (past.isNotEmpty) ...[
          if (active.isNotEmpty || unresolved.isNotEmpty)
            const SizedBox(height: 10),
          const _SectionHeading(
            title: 'فعاليات سابقة',
            icon: Icons.history_rounded,
          ),
          const SizedBox(height: 12),
          ...past.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _TicketCard(entry: entry, userName: userName),
            ),
          ),
        ],
        const SizedBox(height: 12),
        const _AttendanceHistory(),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const _HeadingMarker(),
        const SizedBox(width: 9),
        Icon(icon, color: AppColors.brand, size: 21),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _HeadingMarker extends StatelessWidget {
  const _HeadingMarker();

  @override
  Widget build(BuildContext context) => Container(
    width: 5,
    height: 25,
    decoration: BoxDecoration(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(4),
    ),
  );
}

class _TicketEntry {
  const _TicketEntry({required this.ticket, required this.eventState});

  final TicketModel ticket;
  final AsyncValue<Event?> eventState;

  Event? get event => eventState.valueOrNull;

  bool get isUnresolved =>
      eventState.hasError ||
      (!eventState.hasValue && eventState.isLoading) ||
      (eventState.hasValue && event == null);

  bool get isActive {
    final linkedEvent = event;
    if (linkedEvent == null || ticket.status != 'issued') return false;
    final now = DateTime.now();
    return linkedEvent.status == 'active' && linkedEvent.endsAt.isAfter(now);
  }

  bool get isPast => !isUnresolved && !isActive;

  DateTime get sortDate => event?.endsAt ?? ticket.issuedAt;
}

class _TicketCard extends ConsumerWidget {
  const _TicketCard({
    required this.entry,
    this.userName,
    this.featured = false,
  });

  final _TicketEntry entry;
  final String? userName;
  final bool featured;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = entry.event!;
    final body = featured
        ? _FeaturedTicketBody(
            ticket: entry.ticket,
            event: event,
            userName: userName,
            onExport: () => _exportTicket(
              context,
              ref,
              entry.ticket,
              event,
              participantName: userName,
            ),
            onDetails: () => _openEvent(context, event),
          )
        : _CompactTicketBody(
            ticket: entry.ticket,
            event: event,
            onExport: () => _exportTicket(
              context,
              ref,
              entry.ticket,
              event,
              participantName: userName,
            ),
            onDetails: () => _openEvent(context, event),
          );
    return ClipPath(
      clipper: const _TicketClipper(),
      child: Material(
        color: Colors.white,
        child: entry.isPast ? Opacity(opacity: .62, child: body) : body,
      ),
    );
  }
}

class _FeaturedTicketBody extends StatelessWidget {
  const _FeaturedTicketBody({
    required this.ticket,
    required this.event,
    required this.userName,
    required this.onExport,
    required this.onDetails,
  });

  final TicketModel ticket;
  final Event event;
  final String? userName;
  final VoidCallback onExport;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 142,
              padding: const EdgeInsets.fromLTRB(10, 22, 10, 16),
              decoration: const BoxDecoration(
                color: AppColors.brand,
                borderRadius: BorderRadius.all(Radius.circular(18)),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _QrCode(ticket: ticket, size: 108, framed: true),
                  const SizedBox(height: 12),
                  const Text(
                    'رمز الدخول الرقمي',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 8, 8),
                  child: _TicketDetails(
                    ticket: ticket,
                    event: event,
                    userName: userName,
                    featured: true,
                    onExport: onExport,
                    onDetails: onDetails,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactTicketBody extends StatelessWidget {
  const _CompactTicketBody({
    required this.ticket,
    required this.event,
    required this.onExport,
    required this.onDetails,
  });

  final TicketModel ticket;
  final Event event;
  final VoidCallback onExport;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 14, 14, 12),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _QrCode(ticket: ticket, size: 78, framed: false),
            const SizedBox(width: 12),
            Container(width: 1, height: 82, color: const Color(0xFFE4E7EC)),
            const SizedBox(width: 12),
            Expanded(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: _TicketDetails(
                  ticket: ticket,
                  event: event,
                  featured: false,
                  onExport: onExport,
                  onDetails: onDetails,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TicketDetails extends StatelessWidget {
  const _TicketDetails({
    required this.ticket,
    required this.event,
    required this.featured,
    required this.onExport,
    required this.onDetails,
    this.userName,
  });

  final TicketModel ticket;
  final Event event;
  final bool featured;
  final String? userName;
  final VoidCallback onExport;
  final VoidCallback onDetails;

  @override
  Widget build(BuildContext context) {
    final isActive =
        ticket.status == 'issued' &&
        event.status == 'active' &&
        event.endsAt.isAfter(DateTime.now());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                event.title,
                maxLines: featured ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.brand,
                  fontSize: featured ? 20 : 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 8),
            _StatusPill(
              label: _ticketStatusLabel(ticket.status, active: isActive),
              active: isActive,
            ),
          ],
        ),
        SizedBox(height: featured ? 13 : 8),
        _MetaLine(
          icon: Icons.calendar_month_outlined,
          text: _formatDateTime(event.startsAt),
        ),
        const SizedBox(height: 6),
        _MetaLine(
          icon: Icons.location_on_outlined,
          text: event.displayLocation,
        ),
        if (featured) ...[
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFE4E7EC)),
          const SizedBox(height: 10),
          Text(
            'اسم الحضور',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 2),
          Text(
            userName ?? 'المشارك',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.brand,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        const SizedBox(height: 7),
        Text(
          'رقم التذكرة: ${ticket.id}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.muted, fontSize: 11),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.start,
          spacing: 2,
          runSpacing: 0,
          children: [
            TextButton.icon(
              onPressed: onDetails,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.event_outlined, size: 16),
              label: const Text('التفاصيل'),
            ),
            TextButton.icon(
              onPressed: onExport,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 30),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
              label: const Text('PDF'),
            ),
          ],
        ),
      ],
    );
  }
}

class _UnresolvedTicketCard extends ConsumerWidget {
  const _UnresolvedTicketCard({required this.entry});

  final _TicketEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loading = !entry.eventState.hasValue && entry.eventState.isLoading;
    final hasError = entry.eventState.hasError;
    final message = hasError
        ? 'تعذر تحميل تفاصيل الفعالية المرتبطة بهذه التذكرة.'
        : 'تفاصيل الفعالية غير متاحة محلياً بعد.';
    return ClipPath(
      clipper: const _TicketClipper(),
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Row(
          children: [
            Icon(
              loading ? Icons.hourglass_top_rounded : Icons.error_outline,
              color: loading ? AppColors.accent : AppColors.danger,
              size: 30,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'التذكرة ${_ticketStatusLabel(entry.ticket.status)}',
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    loading ? 'جارٍ تحميل بيانات الفعالية...' : message,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'لن يظهر QR أو التصدير حتى يمكن التحقق من الفعالية.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: AppColors.danger),
                  ),
                ],
              ),
            ),
            if (!loading)
              IconButton(
                onPressed: () =>
                    ref.invalidate(ticketEventProvider(entry.ticket)),
                tooltip: 'إعادة تحميل الفعالية',
                color: AppColors.brand,
                icon: const Icon(Icons.refresh_rounded),
              ),
          ],
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.success : AppColors.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _MetaLine extends StatelessWidget {
  const _MetaLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 17, color: AppColors.brand),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: AppColors.muted, fontSize: 13),
        ),
      ),
    ],
  );
}

class _QrCode extends StatelessWidget {
  const _QrCode({
    required this.ticket,
    required this.size,
    required this.framed,
  });

  final TicketModel ticket;
  final double size;
  final bool framed;

  @override
  Widget build(BuildContext context) {
    final data =
        'smart-event://ticket?nonce=${Uri.encodeComponent(ticket.qrNonce)}';
    final qr = QrImageView(
      data: data,
      version: QrVersions.auto,
      size: size,
      backgroundColor: Colors.white,
      eyeStyle: const QrEyeStyle(
        eyeShape: QrEyeShape.square,
        color: AppColors.brand,
      ),
      dataModuleStyle: const QrDataModuleStyle(
        dataModuleShape: QrDataModuleShape.square,
        color: AppColors.brand,
      ),
    );
    if (!framed) {
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFFE4E7EC)),
        ),
        child: Padding(padding: const EdgeInsets.all(6), child: qr),
      );
    }
    return CustomPaint(
      painter: const _QrCornersPainter(),
      child: Padding(padding: const EdgeInsets.all(14), child: qr),
    );
  }
}

class _QrCornersPainter extends CustomPainter {
  const _QrCornersPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.accent
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const radius = 15.0;
    const length = 26.0;
    final path = Path()
      ..moveTo(2, length)
      ..lineTo(2, radius)
      ..quadraticBezierTo(2, 2, radius, 2)
      ..lineTo(length, 2)
      ..moveTo(size.width - length, 2)
      ..lineTo(size.width - radius, 2)
      ..quadraticBezierTo(size.width - 2, 2, size.width - 2, radius)
      ..lineTo(size.width - 2, length)
      ..moveTo(2, size.height - length)
      ..lineTo(2, size.height - radius)
      ..quadraticBezierTo(2, size.height - 2, radius, size.height - 2)
      ..lineTo(length, size.height - 2)
      ..moveTo(size.width - length, size.height - 2)
      ..lineTo(size.width - radius, size.height - 2)
      ..quadraticBezierTo(
        size.width - 2,
        size.height - 2,
        size.width - 2,
        size.height - radius,
      )
      ..lineTo(size.width - 2, size.height - length);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    final outer = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22)),
      );
    final notches = Path()
      ..addOval(
        Rect.fromCircle(center: Offset(0, size.height * .27), radius: 10),
      )
      ..addOval(
        Rect.fromCircle(center: Offset(0, size.height * .73), radius: 10),
      )
      ..addOval(
        Rect.fromCircle(
          center: Offset(size.width, size.height * .27),
          radius: 10,
        ),
      )
      ..addOval(
        Rect.fromCircle(
          center: Offset(size.width, size.height * .73),
          radius: 10,
        ),
      );
    return Path.combine(PathOperation.difference, outer, notches);
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _AttendanceHistory extends ConsumerWidget {
  const _AttendanceHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _SectionHeading(
          title: 'سجل حضوري',
          icon: Icons.fact_check_outlined,
        ),
        const SizedBox(height: 10),
        ref
            .watch(participantAttendanceProvider)
            .when(
              loading: () => const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, _) => _AttendanceError(
                error: error,
                onRetry: () => ref.invalidate(participantAttendanceProvider),
              ),
              data: (records) => records.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        'لم يتم تسجيل حضور بعد.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  : Column(
                      children: records
                          .map(
                            (record) => Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: const Icon(
                                  Icons.check_circle,
                                  color: AppColors.success,
                                ),
                                title: Text(record.eventTitle),
                                subtitle: Text(record.sessionTitle),
                                trailing: Text(
                                  '${record.checkedInAt.day}/${record.checkedInAt.month}\n${record.checkedInAt.hour.toString().padLeft(2, '0')}:${record.checkedInAt.minute.toString().padLeft(2, '0')}',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ),
                          )
                          .toList(),
                    ),
            ),
      ],
    );
  }
}

class _AttendanceError extends StatelessWidget {
  const _AttendanceError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFFF4F2),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'تعذر تحميل سجل الحضور: $error',
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
          IconButton(
            onPressed: onRetry,
            tooltip: 'إعادة المحاولة',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
    ),
  );
}

Future<void> _exportTicket(
  BuildContext context,
  WidgetRef ref,
  TicketModel ticket,
  Event event, {
  String? participantName,
}) async {
  try {
    final service = ref.read(ticketPdfServiceProvider);
    final file = await service.export(
      ticket: ticket,
      event: event,
      participantName: participantName,
    );
    try {
      await service.open(file);
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'حُفظ ملف التذكرة، لكن تعذر فتحه: ${file.path} — $error',
          ),
        ),
      );
      return;
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم إنشاء التذكرة وفتح PDF للمعاينة.')),
      );
    }
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('تعذر تصدير التذكرة: $error')));
    }
  }
}

void _openEvent(BuildContext context, Event event) {
  Navigator.pushNamed(context, AppRoutes.eventDetails, arguments: event.id);
}

String _ticketStatusLabel(String status, {bool active = false}) {
  if (active) return 'فعالة';
  return switch (status) {
    'issued' => 'صادرة',
    'used' => 'مستخدمة',
    'cancelled' => 'ملغاة',
    'expired' => 'منتهية',
    _ => status,
  };
}

String _formatDateTime(DateTime value) {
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
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final period = value.hour < 12 ? 'ص' : 'م';
  final minute = value.minute.toString().padLeft(2, '0');
  return '${value.day} ${months[value.month - 1]} ${value.year} — $hour:$minute $period';
}
