import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../shared/widgets/ui_components.dart';

class OrganizerEventEditorPage extends ConsumerStatefulWidget {
  const OrganizerEventEditorPage({super.key, this.initial});

  final Event? initial;

  @override
  ConsumerState<OrganizerEventEditorPage> createState() =>
      _OrganizerEventEditorPageState();
}

class _OrganizerEventEditorPageState
    extends ConsumerState<OrganizerEventEditorPage> {
  final formKey = GlobalKey<FormState>();
  late final TextEditingController title;
  late final TextEditingController description;
  late final TextEditingController location;
  late final TextEditingController capacity;
  late final TextEditingController startsAt;
  late final TextEditingController endsAt;
  late final TextEditingController closesAt;
  String status = 'draft';

  bool get isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final event = widget.initial;
    title = TextEditingController(text: event?.title ?? '');
    description = TextEditingController(text: event?.description ?? '');
    location = TextEditingController(text: event?.location ?? '');
    capacity = TextEditingController(text: '${event?.capacity ?? 100}');
    startsAt = TextEditingController(text: _format(event?.startsAt));
    endsAt = TextEditingController(text: _format(event?.endsAt));
    closesAt = TextEditingController(
      text: _format(event?.registrationClosesAt),
    );
    status = event?.status ?? 'draft';
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    location.dispose();
    capacity.dispose();
    startsAt.dispose();
    endsAt.dispose();
    closesAt.dispose();
    super.dispose();
  }

  static String _format(DateTime? value) =>
      value?.toUtc().toIso8601String() ?? '';

  DateTime? _parse(String value) => DateTime.tryParse(value.trim())?.toUtc();

  Future<void> _save() async {
    if (!formKey.currentState!.validate()) return;
    final start = _parse(startsAt.text);
    final end = _parse(endsAt.text);
    final close = closesAt.text.trim().isEmpty ? null : _parse(closesAt.text);
    if (start == null ||
        end == null ||
        (closesAt.text.trim().isNotEmpty && close == null)) {
      _notice('استخدم تاريخاً بصيغة ISO مثل 2026-10-18T09:00:00Z.');
      return;
    }
    final user = await ref.read(currentUserProvider.future);
    if (user == null) {
      _notice('يجب تسجيل الدخول كمنظم أولاً.');
      return;
    }
    final old = widget.initial;
    final event = Event(
      id: old?.id ?? 'event-${DateTime.now().microsecondsSinceEpoch}',
      organizerId: user.id,
      title: title.text.trim(),
      description: description.text.trim(),
      startsAt: start,
      endsAt: end,
      registrationClosesAt: close,
      location: location.text.trim(),
      capacity: int.parse(capacity.text.trim()),
      status: status,
      createdAt: old?.createdAt ?? DateTime.now().toUtc(),
    );
    await ref
        .read(organizerEventControllerProvider.notifier)
        .save(event, update: isEditing);
    if (!mounted) return;
    final operation = ref.read(organizerEventControllerProvider);
    operation.whenOrNull(
      data: (_) {
        _notice(
          isEditing ? 'تم تعديل الفعالية محلياً.' : 'تم إنشاء الفعالية محلياً.',
        );
        Navigator.pop(context, true);
      },
      error: (error, _) => _notice(_message(error)),
    );
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  void _notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(isEditing ? 'تعديل الفعالية' : 'إنشاء فعالية')),
    body: Form(
      key: formKey,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const OfflineBanner(),
          const SizedBox(height: 12),
          TextFormField(
            controller: title,
            decoration: const InputDecoration(labelText: 'اسم الفعالية'),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'اسم الفعالية مطلوب.'
                : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: description,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'الوصف'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: location,
            decoration: const InputDecoration(labelText: 'الموقع'),
            validator: (value) =>
                value == null || value.trim().isEmpty ? 'الموقع مطلوب.' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: capacity,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'السعة'),
            validator: (value) => int.tryParse(value?.trim() ?? '') == null
                ? 'أدخل سعة صحيحة.'
                : null,
          ),
          const SizedBox(height: 12),
          _dateField(startsAt, 'البداية *'),
          const SizedBox(height: 12),
          _dateField(endsAt, 'النهاية *'),
          const SizedBox(height: 12),
          _dateField(closesAt, 'إغلاق التسجيل (اختياري)'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: status,
            decoration: const InputDecoration(labelText: 'الحالة'),
            items: const [
              DropdownMenuItem(value: 'draft', child: Text('مسودة')),
              DropdownMenuItem(value: 'active', child: Text('نشطة')),
              DropdownMenuItem(value: 'completed', child: Text('مكتملة')),
              DropdownMenuItem(value: 'archived', child: Text('مؤرشفة')),
            ],
            onChanged: (value) => setState(() => status = value ?? 'draft'),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: ref.watch(organizerEventControllerProvider).isLoading
                ? null
                : _save,
            icon: const Icon(Icons.save_outlined),
            label: Text(isEditing ? 'حفظ التعديلات' : 'إنشاء الفعالية'),
          ),
        ],
      ),
    ),
  );

  Widget _dateField(TextEditingController controller, String label) =>
      TextFormField(
        controller: controller,
        decoration: InputDecoration(labelText: label),
        validator: (value) => label.endsWith('*') && _parse(value ?? '') == null
            ? 'أدخل تاريخاً بصيغة ISO صحيحة.'
            : null,
      );
}
