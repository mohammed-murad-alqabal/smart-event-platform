import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../features/program/domain/entities/room.dart';
import '../../../../features/program/domain/entities/session.dart';
import '../../../../features/program/domain/entities/speaker.dart';
import '../widgets/session_attachments_dialog.dart';
import '../../../../shared/widgets/ui_components.dart';

class OrganizerSessionsPage extends ConsumerStatefulWidget {
  const OrganizerSessionsPage({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<OrganizerSessionsPage> createState() =>
      _OrganizerSessionsPageState();
}

class _OrganizerSessionsPageState extends ConsumerState<OrganizerSessionsPage> {
  String? _deletingSessionId;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: widget.eventId.trim().isEmpty
            ? _InvalidEventView(onBack: () => Navigator.maybePop(context))
            : SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    _SessionsHeader(
                      onBack: () => Navigator.maybePop(context),
                      onAdd: () => _openEditor(context),
                    ),
                    Expanded(child: _sessionsContent(context)),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _sessionsContent(BuildContext context) {
    final eventAsync = ref.watch(eventProvider(widget.eventId));
    final sessionsAsync = ref.watch(organizerSessionsProvider(widget.eventId));
    final roomsAsync = ref.watch(organizerRoomsProvider(widget.eventId));
    final speakersAsync = ref.watch(organizerSpeakersProvider(widget.eventId));

    return eventAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => _PageError(
        title: 'تعذر تحميل الفعالية',
        message: _message(error),
        onRetry: () => ref.invalidate(eventProvider(widget.eventId)),
      ),
      data: (event) {
        if (event == null) {
          return const EmptyStateView(
            title: 'الفعالية غير موجودة',
            message: 'تعذر العثور على الفعالية المطلوبة.',
            icon: Icons.event_busy_outlined,
          );
        }
        return sessionsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => _PageError(
            title: 'تعذر تحميل الجلسات',
            message: _message(error),
            onRetry: () =>
                ref.invalidate(organizerSessionsProvider(widget.eventId)),
          ),
          data: (sessions) {
            final rooms = roomsAsync.valueOrNull ?? const <Room>[];
            final speakers = speakersAsync.valueOrNull ?? const <Speaker>[];
            final auxiliaryError = _auxiliaryDataMessage(
              roomsAsync,
              speakersAsync,
            );
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                  child: _EventSelectorLabel(
                    title: event.title,
                    onManageResources: () => Navigator.pushNamed(
                      context,
                      AppRoutes.manageResources,
                      arguments: widget.eventId,
                    ),
                  ),
                ),
                if (auxiliaryError != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                    child: _InlineWarning(
                      message: auxiliaryError,
                      onRetry: () {
                        ref.invalidate(organizerRoomsProvider(widget.eventId));
                        ref.invalidate(
                          organizerSpeakersProvider(widget.eventId),
                        );
                      },
                    ),
                  ),
                Expanded(
                  child: sessions.isEmpty
                      ? const EmptyStateView(
                          title: 'لا توجد جلسات',
                          message:
                              'أضف الجلسات التي ستظهر ضمن برنامج الفعالية.',
                          icon: Icons.schedule_outlined,
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                          itemCount: sessions.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) => _SessionCard(
                            session: sessions[index],
                            number: index + 1,
                            roomName: _roomName(sessions[index], rooms),
                            speakerName: _speakerName(
                              sessions[index],
                              speakers,
                            ),
                            deleting: _deletingSessionId == sessions[index].id,
                            onMaterials: () {
                              showSessionAttachmentsDialog(
                                context,
                                eventId: event.id,
                                sessionId: sessions[index].id,
                                sessionTitle: sessions[index].title,
                              );
                            },
                            onEdit: () => _openEditor(
                              context,
                              initial: sessions[index],
                              event: event,
                              rooms: roomsAsync.hasError ? null : rooms,
                              speakers: speakersAsync.hasError
                                  ? null
                                  : speakers,
                            ),
                            onScan: () => Navigator.pushNamed(
                              context,
                              AppRoutes.qrScanner,
                              arguments: sessions[index].id,
                            ),
                            onDelete: () => _delete(context, sessions[index]),
                          ),
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String? _roomName(Session session, List<Room> rooms) {
    final roomId = session.roomId;
    if (roomId == null) return null;
    for (final room in rooms) {
      if (room.id == roomId) return room.name;
    }
    return null;
  }

  String? _speakerName(Session session, List<Speaker> speakers) {
    final speakerId = session.speakerId;
    if (speakerId == null) return null;
    for (final speaker in speakers) {
      if (speaker.id == speakerId) return speaker.name;
    }
    return null;
  }

  String? _auxiliaryDataMessage(
    AsyncValue<List<Room>> rooms,
    AsyncValue<List<Speaker>> speakers,
  ) {
    final failures = <String>[];
    if (rooms.hasError) failures.add('القاعات');
    if (speakers.hasError) failures.add('المتحدثون');
    if (failures.isEmpty) return null;
    return 'تعذر تحميل ${failures.join(' و')}؛ يمكنك إعادة المحاولة.';
  }

  Future<void> _openEditor(
    BuildContext context, {
    Session? initial,
    Event? event,
    List<Room>? rooms,
    List<Speaker>? speakers,
  }) async {
    List<Room> loadedRooms = rooms ?? const <Room>[];
    List<Speaker> loadedSpeakers = speakers ?? const <Speaker>[];
    Event? loadedEvent = event;

    if (loadedEvent == null || rooms == null || speakers == null) {
      try {
        loadedEvent ??= await ref.read(eventProvider(widget.eventId).future);
        loadedRooms = await ref.read(
          organizerRoomsProvider(widget.eventId).future,
        );
        loadedSpeakers = await ref.read(
          organizerSpeakersProvider(widget.eventId).future,
        );
      } catch (error) {
        if (!context.mounted) return;
        await _showLoadError(context, error);
        return;
      }
    }

    if (loadedEvent == null) {
      if (!context.mounted) return;
      await _showLoadError(context, StateError('الفعالية غير موجودة.'));
      return;
    }

    if (!context.mounted) return;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _SessionEditorDialog(
        event: loadedEvent!,
        eventId: widget.eventId,
        initial: initial,
        rooms: loadedRooms,
        speakers: loadedSpeakers,
        ref: ref,
      ),
    );
    if (saved == true && mounted) {
      ref.invalidate(organizerSessionsProvider(widget.eventId));
    }
  }

  Future<void> _showLoadError(BuildContext context, Object error) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('تعذر تحميل بيانات الجلسة'),
        content: Text(
          'تعذر تحميل القاعات أو المتحدثين. لم يتم فتح نموذج الحفظ.\n\n${_message(error)}',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('حسنًا'),
          ),
        ],
      ),
    );
  }

  Future<void> _delete(BuildContext context, Session session) async {
    if (_deletingSessionId != null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الجلسة؟'),
        content: Text('سيتم حذف «${session.title}» من البرنامج المحلي.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _deletingSessionId = session.id);
    try {
      await ref
          .read(organizerSessionControllerProvider.notifier)
          .delete(eventId: session.eventId, sessionId: session.id);
      final state = ref.read(organizerSessionControllerProvider);
      if (!mounted) return;
      if (state is AsyncData<void>) {
        ref.invalidate(organizerSessionsProvider(widget.eventId));
      } else {
        _showErrorSnackBar(context, state.error ?? 'تعذر حذف الجلسة.');
      }
    } catch (error) {
      if (mounted) _showErrorSnackBar(context, error);
    } finally {
      if (mounted) setState(() => _deletingSessionId = null);
    }
  }

  void _showErrorSnackBar(BuildContext context, Object error) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تعذر تنفيذ العملية: ${_message(error)}')),
    );
  }
}

class _SessionsHeader extends StatelessWidget {
  const _SessionsHeader({required this.onBack, required this.onAdd});

  final VoidCallback onBack;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: _HeaderClipper(),
      child: Container(
        height: 190,
        color: AppColors.brand,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        child: Stack(
          children: [
            Align(
              alignment: Alignment.topRight,
              child: IconButton(
                onPressed: onBack,
                tooltip: 'رجوع',
                color: Colors.white,
                icon: const Icon(Icons.arrow_forward, size: 32),
              ),
            ),
            Align(
              alignment: Alignment.topLeft,
              child: FilledButton.icon(
                onPressed: onAdd,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                icon: const Icon(Icons.add, size: 21),
                label: const Text('إضافة'),
              ),
            ),
            Align(
              alignment: const Alignment(0, .18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'إدارة الجلسات',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(width: 36, height: 2, color: AppColors.accent),
                      const SizedBox(width: 14),
                      const Text(
                        'Smart Event Platform',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontFamily: 'Roboto',
                        ),
                      ),
                      const SizedBox(width: 14),
                      Container(width: 36, height: 2, color: AppColors.accent),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()..lineTo(0, size.height - 18);
    path.quadraticBezierTo(
      size.width * .5,
      size.height + 16,
      size.width,
      size.height - 18,
    );
    path.lineTo(size.width, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _EventSelectorLabel extends StatelessWidget {
  const _EventSelectorLabel({
    required this.title,
    required this.onManageResources,
  });

  final String title;
  final VoidCallback onManageResources;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE4E7EC)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A101828),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.event_outlined, color: AppColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.brand,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: onManageResources,
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('الموارد'),
          ),
        ],
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.number,
    required this.roomName,
    required this.speakerName,
    required this.deleting,
    required this.onMaterials,
    required this.onEdit,
    required this.onScan,
    required this.onDelete,
  });

  final Session session;
  final int number;
  final String? roomName;
  final String? speakerName;
  final bool deleting;
  final VoidCallback onMaterials;
  final VoidCallback onEdit;
  final VoidCallback onScan;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SessionNumber(number: number),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          session.title,
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            color: AppColors.brand,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _SessionMeta(
                    icon: Icons.schedule_outlined,
                    text:
                        '${_time(session.startsAt)} - ${_time(session.endsAt)}',
                  ),
                  if (roomName != null) ...[
                    const SizedBox(height: 7),
                    _SessionMeta(
                      icon: Icons.location_on_outlined,
                      text: roomName!,
                    ),
                  ],
                  if (speakerName != null) ...[
                    const SizedBox(height: 7),
                    _SessionMeta(
                      icon: Icons.person_outline,
                      text: speakerName!,
                    ),
                  ],
                  if (session.maxAttendees != null) ...[
                    const SizedBox(height: 7),
                    _SessionMeta(
                      icon: Icons.groups_outlined,
                      text: 'الحد الأقصى: ${session.maxAttendees} مقعد',
                    ),
                  ],
                  if (session.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      session.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              children: [
                _ActionButton(
                  tooltip: 'تعديل',
                  icon: Icons.edit_outlined,
                  color: AppColors.brand,
                  onPressed: deleting ? null : onEdit,
                ),
                const SizedBox(height: 8),
                _ActionButton(
                  tooltip: 'إدارة المواد',
                  icon: Icons.attach_file_outlined,
                  color: AppColors.brand,
                  onPressed: deleting ? null : onMaterials,
                ),
                const SizedBox(height: 8),
                _ActionButton(
                  tooltip: 'حذف',
                  icon: deleting ? null : Icons.delete_outline,
                  color: AppColors.danger,
                  onPressed: deleting ? null : onDelete,
                  busy: deleting,
                ),
                const SizedBox(height: 8),
                _AttendanceScanButton(onPressed: deleting ? null : onScan),
              ],
            ),
          ],
        ),
      ),
    );
  }

  static String _time(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final period = local.hour < 12 ? 'ص' : 'م';
    return '${hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')} $period';
  }
}

class _AttendanceScanButton extends StatelessWidget {
  const _AttendanceScanButton({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      height: 42,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.brand,
          side: const BorderSide(color: AppColors.brand),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        icon: const Icon(Icons.qr_code_scanner_outlined, size: 18),
        label: const Text('مسح الحضور', style: TextStyle(fontSize: 11)),
      ),
    );
  }
}

class _SessionNumber extends StatelessWidget {
  const _SessionNumber({required this.number});

  final int number;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.brand,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        number.toString().padLeft(2, '0'),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
      ),
    );
  }
}

class _SessionMeta extends StatelessWidget {
  const _SessionMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.start,
      children: [
        Icon(icon, size: 19, color: AppColors.brand),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            textAlign: TextAlign.right,
            style: const TextStyle(color: AppColors.muted, fontSize: 14),
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
    this.busy = false,
  });

  final String tooltip;
  final IconData? icon;
  final Color color;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color),
          padding: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: busy
            ? SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(strokeWidth: 2, color: color),
              )
            : Tooltip(message: tooltip, child: Icon(icon)),
      ),
    );
  }
}

class _SessionEditorDialog extends StatefulWidget {
  const _SessionEditorDialog({
    required this.event,
    required this.eventId,
    required this.initial,
    required this.rooms,
    required this.speakers,
    required this.ref,
  });

  final Event event;
  final String eventId;
  final Session? initial;
  final List<Room> rooms;
  final List<Speaker> speakers;
  final WidgetRef ref;

  @override
  State<_SessionEditorDialog> createState() => _SessionEditorDialogState();
}

class _SessionEditorDialogState extends State<_SessionEditorDialog> {
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _startsAt;
  late final TextEditingController _endsAt;
  late final TextEditingController _maxAttendees;
  final _formKey = GlobalKey<FormState>();

  late DateTime? _startValue;
  late DateTime? _endValue;
  String? _roomId;
  String? _speakerId;
  String? _saveError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _title = TextEditingController(text: initial?.title ?? '');
    _description = TextEditingController(text: initial?.description ?? '');
    _startValue = initial?.startsAt.toLocal();
    _endValue = initial?.endsAt.toLocal();
    _startsAt = TextEditingController(text: _displayDateTime(_startValue));
    _endsAt = TextEditingController(text: _displayDateTime(_endValue));
    _maxAttendees = TextEditingController(
      text: initial?.maxAttendees?.toString() ?? '',
    );
    _roomId = widget.rooms.any((room) => room.id == initial?.roomId)
        ? initial?.roomId
        : null;
    _speakerId =
        widget.speakers.any((speaker) => speaker.id == initial?.speakerId)
        ? initial?.speakerId
        : null;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _startsAt.dispose();
    _endsAt.dispose();
    _maxAttendees.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'جلسة جديدة' : 'تعديل الجلسة'),
      content: SizedBox(
        width: 520,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_saveError != null) ...[
                  _DialogError(message: _saveError!),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _title,
                  enabled: !_saving,
                  decoration: const InputDecoration(labelText: 'عنوان الجلسة'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'عنوان الجلسة مطلوب.'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _description,
                  enabled: !_saving,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'الوصف (اختياري)',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _startsAt,
                  readOnly: true,
                  enabled: !_saving,
                  onTap: _pickStart,
                  decoration: const InputDecoration(
                    labelText: 'بداية الجلسة',
                    suffixIcon: Icon(Icons.calendar_month_outlined),
                  ),
                  validator: (_) => _validateStart(),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _endsAt,
                  readOnly: true,
                  enabled: !_saving,
                  onTap: _pickEnd,
                  decoration: const InputDecoration(
                    labelText: 'نهاية الجلسة',
                    suffixIcon: Icon(Icons.calendar_month_outlined),
                  ),
                  validator: (_) => _validateEnd(),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _maxAttendees,
                  enabled: !_saving,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'الحد الأقصى للمقاعد (اختياري)',
                    helperText: 'سعة الفعالية: ${widget.event.capacity} مقعد',
                  ),
                  validator: _validateCapacity,
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: _roomId,
                  decoration: const InputDecoration(
                    labelText: 'القاعة (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون قاعة'),
                    ),
                    ...widget.rooms.map(
                      (room) => DropdownMenuItem<String?>(
                        value: room.id,
                        child: Text('${room.name} (${room.capacity} مقعد)'),
                      ),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _roomId = value),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String?>(
                  initialValue: _speakerId,
                  decoration: const InputDecoration(
                    labelText: 'المتحدث (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون متحدث'),
                    ),
                    ...widget.speakers.map(
                      (speaker) => DropdownMenuItem<String?>(
                        value: speaker.id,
                        child: Text(speaker.name),
                      ),
                    ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _speakerId = value),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('حفظ'),
        ),
      ],
    );
  }

  Future<void> _pickStart() async {
    final picked = await _pickDateTime(
      _startValue ?? widget.event.startsAt.toLocal(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _startValue = picked;
      _startsAt.text = _displayDateTime(picked);
      _saveError = null;
    });
  }

  Future<void> _pickEnd() async {
    final picked = await _pickDateTime(
      _endValue ?? widget.event.endsAt.toLocal(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _endValue = picked;
      _endsAt.text = _displayDateTime(picked);
      _saveError = null;
    });
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final firstDate = DateTime(2000);
    final lastDate = DateTime(2100);
    final date = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(firstDate)
          ? firstDate
          : initial.isAfter(lastDate)
          ? lastDate
          : initial,
      firstDate: firstDate,
      lastDate: lastDate,
      helpText: 'اختر تاريخ الجلسة',
      cancelText: 'إلغاء',
      confirmText: 'اختيار',
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
      helpText: 'اختر وقت الجلسة',
      cancelText: 'إلغاء',
      confirmText: 'اختيار',
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  String? _validateStart() {
    if (_startValue == null) return 'اختر تاريخ ووقت البداية.';
    final start = _startValue!;
    if (start.isBefore(widget.event.startsAt.toLocal()) ||
        start.isAfter(widget.event.endsAt.toLocal())) {
      return 'يجب أن تقع الجلسة داخل فترة الفعالية.';
    }
    return null;
  }

  String? _validateEnd() {
    if (_endValue == null) return 'اختر تاريخ ووقت النهاية.';
    final end = _endValue!;
    if (_startValue != null && !end.isAfter(_startValue!)) {
      return 'يجب أن تكون النهاية بعد البداية.';
    }
    if (end.isBefore(widget.event.startsAt.toLocal()) ||
        end.isAfter(widget.event.endsAt.toLocal())) {
      return 'يجب أن تقع الجلسة داخل فترة الفعالية.';
    }
    return null;
  }

  String? _validateCapacity(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty) return null;
    final capacity = int.tryParse(text);
    if (capacity == null || !RegExp(r'^\d+$').hasMatch(text)) {
      return 'أدخل رقمًا صحيحًا موجبًا.';
    }
    if (capacity <= 0) return 'يجب أن تكون السعة أكبر من صفر.';
    if (capacity > widget.event.capacity) {
      return 'لا تتجاوز سعة الفعالية (${widget.event.capacity}).';
    }
    return null;
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    final start = _startValue;
    final end = _endValue;
    if (start == null || end == null) return;
    final maxText = _maxAttendees.text.trim();
    final session = Session(
      id:
          widget.initial?.id ??
          'session-${DateTime.now().microsecondsSinceEpoch}',
      eventId: widget.eventId,
      roomId: _roomId,
      speakerId: _speakerId,
      title: _title.text.trim(),
      description: _description.text.trim(),
      startsAt: start.toUtc(),
      endsAt: end.toUtc(),
      maxAttendees: maxText.isEmpty ? null : int.parse(maxText),
    );

    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.ref
          .read(organizerSessionControllerProvider.notifier)
          .save(session, update: widget.initial != null);
      final state = widget.ref.read(organizerSessionControllerProvider);
      if (!mounted) return;
      if (state is AsyncData<void>) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          _saving = false;
          _saveError = _message(state.error ?? 'تعذر حفظ الجلسة.');
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = _message(error);
      });
    }
  }
}

class _DialogError extends StatelessWidget {
  const _DialogError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineWarning extends StatelessWidget {
  const _InlineWarning({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E8),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_outlined,
            color: AppColors.accent,
            size: 20,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(message)),
          TextButton(onPressed: onRetry, child: const Text('إعادة المحاولة')),
        ],
      ),
    );
  }
}

class _PageError extends StatelessWidget {
  const _PageError({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 52, color: AppColors.danger),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة المحاولة'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvalidEventView extends StatelessWidget {
  const _InvalidEventView({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.event_busy_outlined,
              size: 56,
              color: AppColors.muted,
            ),
            const SizedBox(height: 14),
            const Text(
              'معرّف الفعالية غير صالح.',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onBack,
              icon: const Icon(Icons.arrow_forward),
              label: const Text('رجوع'),
            ),
          ],
        ),
      ),
    );
  }
}

String _displayDateTime(DateTime? value) {
  if (value == null) return '';
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final period = local.hour < 12 ? 'ص' : 'م';
  return '${local.day}/${local.month}/${local.year}  ${hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')} $period';
}

String _message(Object error) {
  final text = error.toString().replaceFirst('Bad state: ', '').trim();
  return text.startsWith('Exception: ')
      ? text.replaceFirst('Exception: ', '')
      : text;
}
