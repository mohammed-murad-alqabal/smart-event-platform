import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../features/program/domain/entities/session.dart';
import '../../../../shared/widgets/ui_components.dart';

class OrganizerSessionsPage extends ConsumerWidget {
  const OrganizerSessionsPage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('إدارة الجلسات')),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () => _openEditor(context, ref, eventId: eventId),
      icon: const Icon(Icons.add),
      label: const Text('جلسة جديدة'),
    ),
    body: ref
        .watch(organizerSessionsProvider(eventId))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyStateView(
            title: 'تعذر تحميل الجلسات',
            message: _message(error),
            icon: Icons.error_outline,
          ),
          data: (sessions) => sessions.isEmpty
              ? const EmptyStateView(
                  title: 'لا توجد جلسات',
                  message: 'أضف الجلسات التي ستظهر ضمن برنامج الفعالية.',
                  icon: Icons.schedule_outlined,
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                  itemCount: sessions.length,
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    return Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          child: Icon(Icons.play_arrow),
                        ),
                        title: Text(session.title),
                        subtitle: Text(
                          '${_time(session.startsAt)} - ${_time(session.endsAt)}\n${session.description}',
                        ),
                        isThreeLine: session.description.isNotEmpty,
                        trailing: PopupMenuButton<String>(
                          onSelected: (value) async {
                            if (value == 'edit') {
                              _openEditor(
                                context,
                                ref,
                                eventId: eventId,
                                initial: session,
                              );
                            } else if (value == 'delete') {
                              await _delete(context, ref, session);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('تعديل')),
                            PopupMenuItem(value: 'delete', child: Text('حذف')),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
  );

  static String _time(DateTime value) =>
      '${value.day}/${value.month} ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';

  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  static Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    Session session,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الجلسة؟'),
        content: Text('سيتم حذف «${session.title}» من البرنامج المحلي.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref
        .read(organizerSessionControllerProvider.notifier)
        .delete(eventId: session.eventId, sessionId: session.id);
    if (!context.mounted) return;
    final state = ref.read(organizerSessionControllerProvider);
    state.whenOrNull(
      error: (error, _) =>
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(_message(error)))),
    );
  }

  static Future<void> _openEditor(
    BuildContext context,
    WidgetRef ref, {
    required String eventId,
    Session? initial,
  }) async {
    final rooms = await ref.read(organizerRoomsProvider(eventId).future);
    final speakers = await ref.read(organizerSpeakersProvider(eventId).future);
    final title = TextEditingController(text: initial?.title ?? '');
    final description = TextEditingController(text: initial?.description ?? '');
    final startsAt = TextEditingController(text: _iso(initial?.startsAt));
    final endsAt = TextEditingController(text: _iso(initial?.endsAt));
    final maxAttendees = TextEditingController(
      text: initial?.maxAttendees?.toString() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    String? roomId = initial?.roomId;
    String? speakerId = initial?.speakerId;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(initial == null ? 'جلسة جديدة' : 'تعديل الجلسة'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: title,
                  decoration: const InputDecoration(labelText: 'عنوان الجلسة'),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'العنوان مطلوب.'
                      : null,
                ),
                TextField(
                  controller: description,
                  decoration: const InputDecoration(labelText: 'الوصف'),
                ),
                TextFormField(
                  controller: startsAt,
                  decoration: const InputDecoration(labelText: 'البداية ISO'),
                ),
                TextFormField(
                  controller: endsAt,
                  decoration: const InputDecoration(labelText: 'النهاية ISO'),
                ),
                TextField(
                  controller: maxAttendees,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'الحد الأقصى (اختياري)',
                  ),
                ),
                DropdownButtonFormField<String?>(
                  initialValue: rooms.any((room) => room.id == roomId)
                      ? roomId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'القاعة (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون قاعة'),
                    ),
                    ...rooms.map(
                      (room) => DropdownMenuItem<String?>(
                        value: room.id,
                        child: Text('${room.name} (${room.capacity})'),
                      ),
                    ),
                  ],
                  onChanged: (value) => roomId = value,
                ),
                DropdownButtonFormField<String?>(
                  initialValue:
                      speakers.any((speaker) => speaker.id == speakerId)
                      ? speakerId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'المتحدث (اختياري)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('بدون متحدث'),
                    ),
                    ...speakers.map(
                      (speaker) => DropdownMenuItem<String?>(
                        value: speaker.id,
                        child: Text(speaker.name),
                      ),
                    ),
                  ],
                  onChanged: (value) => speakerId = value,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final start = DateTime.tryParse(startsAt.text.trim())?.toUtc();
              final end = DateTime.tryParse(endsAt.text.trim())?.toUtc();
              if (start == null || end == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('أدخل تاريخي البداية والنهاية بصيغة ISO.'),
                  ),
                );
                return;
              }
              final session = Session(
                id:
                    initial?.id ??
                    'session-${DateTime.now().microsecondsSinceEpoch}',
                eventId: eventId,
                roomId: roomId,
                speakerId: speakerId,
                title: title.text.trim(),
                description: description.text.trim(),
                startsAt: start,
                endsAt: end,
                maxAttendees: maxAttendees.text.trim().isEmpty
                    ? null
                    : int.tryParse(maxAttendees.text.trim()),
              );
              await ref
                  .read(organizerSessionControllerProvider.notifier)
                  .save(session, update: initial != null);
              if (dialogContext.mounted) Navigator.pop(dialogContext, true);
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    title.dispose();
    description.dispose();
    startsAt.dispose();
    endsAt.dispose();
    maxAttendees.dispose();
    if (result == true) ref.invalidate(organizerSessionsProvider(eventId));
  }

  static String _iso(DateTime? value) => value?.toUtc().toIso8601String() ?? '';
}
