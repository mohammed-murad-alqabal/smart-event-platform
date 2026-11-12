import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../shared/widgets/design_system.dart';

class OrganizerEventEditorPage extends ConsumerStatefulWidget {
  const OrganizerEventEditorPage({super.key, this.initial});

  final Event? initial;

  @override
  ConsumerState<OrganizerEventEditorPage> createState() =>
      _OrganizerEventEditorPageState();
}

class _OrganizerEventEditorPageState
    extends ConsumerState<OrganizerEventEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController title;
  late final TextEditingController description;
  late final TextEditingController location;
  late final TextEditingController capacity;
  late final TextEditingController organizingEntity;
  late final TextEditingController purpose;
  late final TextEditingController objectives;
  late final TextEditingController targetAudience;
  late final TextEditingController tracks;
  late final TextEditingController country;
  late final TextEditingController city;
  late final TextEditingController latitude;
  late final TextEditingController longitude;
  late String eventType;
  late int roomCount;
  late bool qrEnabled;
  late bool publicRegistrationEnabled;
  late bool publishToCatalog;
  DateTime? startsAt;
  DateTime? endsAt;
  DateTime? closesAt;
  late String status;
  bool saving = false;
  bool showCloseDate = false;
  String? formError;

  bool get isEditing => widget.initial != null;

  bool get canChangeStatus =>
      !isEditing || status == 'draft' || status == 'active';

  bool get isDirty {
    final event = widget.initial;
    return title.text != (event?.title ?? '') ||
        description.text != (event?.description ?? '') ||
        location.text != (event?.location ?? '') ||
        organizingEntity.text != (event?.organizingEntity ?? '') ||
        purpose.text != (event?.purpose ?? '') ||
        objectives.text != _joinLines(event?.objectives ?? const []) ||
        targetAudience.text != (event?.targetAudience ?? '') ||
        tracks.text != _joinLines(event?.tracks ?? const []) ||
        country.text != (event?.country ?? '') ||
        city.text != (event?.city ?? '') ||
        latitude.text != (event?.latitude?.toString() ?? '') ||
        longitude.text != (event?.longitude?.toString() ?? '') ||
        capacity.text != '${event?.capacity ?? 100}' ||
        eventType != (event?.eventType ?? Event.defaultEventType) ||
        roomCount != (event?.roomCount ?? Event.defaultRoomCount) ||
        qrEnabled != (event?.qrEnabled ?? Event.defaultQrEnabled) ||
        publicRegistrationEnabled !=
            (event?.publicRegistrationEnabled ??
                Event.defaultPublicRegistrationEnabled) ||
        publishToCatalog != (event?.isPublished ?? false) ||
        !_sameDate(startsAt, event?.startsAt) ||
        !_sameDate(endsAt, event?.endsAt) ||
        !_sameDate(closesAt, event?.registrationClosesAt) ||
        status != (event?.status ?? 'draft');
  }

  @override
  void initState() {
    super.initState();
    final event = widget.initial;
    title = TextEditingController(text: event?.title ?? '');
    description = TextEditingController(text: event?.description ?? '');
    location = TextEditingController(text: event?.location ?? '');
    capacity = TextEditingController(text: '${event?.capacity ?? 100}');
    organizingEntity = TextEditingController(
      text: event?.organizingEntity ?? '',
    );
    purpose = TextEditingController(text: event?.purpose ?? '');
    objectives = TextEditingController(
      text: _joinLines(event?.objectives ?? const []),
    );
    targetAudience = TextEditingController(text: event?.targetAudience ?? '');
    tracks = TextEditingController(text: _joinLines(event?.tracks ?? const []));
    country = TextEditingController(text: event?.country ?? '');
    city = TextEditingController(text: event?.city ?? '');
    latitude = TextEditingController(text: event?.latitude?.toString() ?? '');
    longitude = TextEditingController(text: event?.longitude?.toString() ?? '');
    eventType = event?.eventType ?? Event.defaultEventType;
    roomCount = event?.roomCount ?? Event.defaultRoomCount;
    qrEnabled = event?.qrEnabled ?? Event.defaultQrEnabled;
    publicRegistrationEnabled =
        event?.publicRegistrationEnabled ??
        Event.defaultPublicRegistrationEnabled;
    publishToCatalog = event?.isPublished ?? false;
    startsAt = event?.startsAt.toUtc();
    endsAt = event?.endsAt.toUtc();
    closesAt = event?.registrationClosesAt?.toUtc();
    showCloseDate = closesAt != null;
    status = event?.status ?? 'draft';
  }

  @override
  void dispose() {
    title.dispose();
    description.dispose();
    location.dispose();
    capacity.dispose();
    organizingEntity.dispose();
    purpose.dispose();
    objectives.dispose();
    targetAudience.dispose();
    tracks.dispose();
    country.dispose();
    city.dispose();
    latitude.dispose();
    longitude.dispose();
    super.dispose();
  }

  Future<DateTime?> _pickDateTime(DateTime? current) async {
    final seed = current?.toLocal() ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: seed,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'اختر تاريخ الفعالية',
      cancelText: 'إلغاء',
      confirmText: 'متابعة',
    );
    if (date == null || !mounted) return null;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(seed),
      helpText: 'اختر الوقت',
      cancelText: 'إلغاء',
      confirmText: 'تم',
    );
    if (time == null) return null;
    return DateTime(date.year, date.month, date.day, time.hour, time.minute);
  }

  Future<void> _saveAs(String targetStatus) async {
    if (saving || ref.read(organizerEventControllerProvider).isLoading) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final start = startsAt;
    final end = endsAt;
    final close = closesAt;
    if (start == null || end == null) {
      setState(() => formError = 'حدد تاريخ ووقت البداية والنهاية.');
      return;
    }
    if (!end.isAfter(start)) {
      setState(() => formError = 'يجب أن يكون وقت النهاية بعد وقت البداية.');
      return;
    }
    if (close != null && close.isAfter(start)) {
      setState(() => formError = 'يجب أن يغلق التسجيل قبل بداية الفعالية.');
      return;
    }
    final parsedCapacity = int.tryParse(capacity.text.trim());
    if (parsedCapacity == null || parsedCapacity < 1) {
      setState(() => formError = 'يجب أن تكون السعة أكبر من صفر.');
      return;
    }
    final hasLatitude = latitude.text.trim().isNotEmpty;
    final hasLongitude = longitude.text.trim().isNotEmpty;
    final parsedLatitude = _parseCoordinate(latitude.text);
    final parsedLongitude = _parseCoordinate(longitude.text);
    if (hasLatitude != hasLongitude) {
      setState(
        () => formError = 'أدخل خط العرض وخط الطول معاً أو اتركهما فارغين.',
      );
      return;
    }
    if (hasLatitude &&
        (parsedLatitude == null ||
            parsedLongitude == null ||
            parsedLatitude < -90 ||
            parsedLatitude > 90 ||
            parsedLongitude < -180 ||
            parsedLongitude > 180)) {
      setState(() => formError = 'إحداثيات GPS غير صحيحة.');
      return;
    }
    final effectiveStatus = canChangeStatus ? targetStatus : status;
    if (publishToCatalog && effectiveStatus != 'active') {
      setState(() => formError = 'يجب تفعيل الفعالية قبل نشرها للمشاركين.');
      return;
    }

    setState(() {
      saving = true;
      formError = null;
    });
    try {
      final user = await ref.read(currentUserProvider.future);
      if (user == null || user.role != 'organizer') {
        throw StateError('يلزم تسجيل الدخول بحساب منظم لحفظ الفعالية.');
      }
      final old = widget.initial;
      final event = Event(
        id: old?.id ?? 'event-${DateTime.now().microsecondsSinceEpoch}',
        organizerId: user.id,
        title: title.text.trim(),
        description: description.text.trim(),
        startsAt: start.toUtc(),
        endsAt: end.toUtc(),
        registrationClosesAt: close?.toUtc(),
        location: location.text.trim(),
        latitude: parsedLatitude,
        longitude: parsedLongitude,
        organizingEntity: organizingEntity.text.trim(),
        purpose: purpose.text.trim(),
        objectives: _splitLines(objectives.text),
        targetAudience: targetAudience.text.trim(),
        tracks: _splitLines(tracks.text),
        country: country.text.trim(),
        city: city.text.trim(),
        capacity: parsedCapacity,
        eventType: eventType,
        roomCount: roomCount,
        qrEnabled: qrEnabled,
        publicRegistrationEnabled: publicRegistrationEnabled,
        isPublished: publishToCatalog,
        status: effectiveStatus,
        createdAt: old?.createdAt ?? DateTime.now().toUtc(),
      );
      await ref
          .read(organizerEventControllerProvider.notifier)
          .save(event, update: isEditing);
      if (!mounted) return;
      final operation = ref.read(organizerEventControllerProvider);
      if (operation.hasError) {
        setState(() => formError = _message(operation.error!));
        return;
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            publishToCatalog
                ? 'حُفظت الفعالية ونُشرت في كتالوج المشاركين.'
                : 'تم حفظ الفعالية على هذا الجهاز.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => formError = _message(error));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  Future<void> _navigate(int index) async {
    if (isDirty) {
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('تجاهل التعديلات؟'),
          content: const Text(
            'ستفقد التغييرات غير المحفوظة في نموذج الفعالية.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('متابعة التحرير'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('تجاهل والانتقال'),
            ),
          ],
        ),
      );
      if (discard != true || !mounted) return;
    }
    final route = switch (index) {
      0 || 1 => AppRoutes.organizer,
      2 => AppRoutes.attendees,
      3 => AppRoutes.exportReports,
      _ => AppRoutes.settings,
    };
    Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final catalogBackendEnabled = ref.watch(
      publicCatalogBackendEnabledProvider,
    );
    final operation = ref.watch(organizerEventControllerProvider);
    final busy = saving || operation.isLoading;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Column(
            children: [
              _EventEditorHeader(
                title: isEditing ? 'تعديل الفعالية' : 'إنشاء فعالية جديدة',
                onBack: () => Navigator.of(context).maybePop(),
              ),
              Expanded(
                child: Form(
                  key: _formKey,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const _FieldLabel('معلومات الفعالية'),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: title,
                                textDirection: TextDirection.rtl,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  labelText: 'اسم الفعالية',
                                  hintText: 'اكتب اسم الفعالية',
                                  prefixIcon: Icon(Icons.event_outlined),
                                ),
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? 'اسم الفعالية مطلوب.'
                                    : null,
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: const ValueKey('event-organizing-entity'),
                                controller: organizingEntity,
                                textDirection: TextDirection.rtl,
                                maxLength: 200,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  labelText: 'الجهة المنظمة',
                                  hintText: 'اسم المؤسسة أو الجهة',
                                  prefixIcon: Icon(Icons.business_outlined),
                                ),
                              ),
                              const SizedBox(height: 8),
                              DropdownButtonFormField<String>(
                                initialValue: eventType,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  labelText: 'نوع الفعالية',
                                  prefixIcon: Icon(Icons.category_outlined),
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: Event.defaultEventType,
                                    child: Text('مؤتمر'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'workshop',
                                    child: Text('ورشة عمل'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'exhibition',
                                    child: Text('معرض'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'meetup',
                                    child: Text('لقاء'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'training',
                                    child: Text('تدريب'),
                                  ),
                                ],
                                onChanged: busy
                                    ? null
                                    : (value) => setState(
                                        () => eventType = value ?? eventType,
                                      ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: _dateField(
                                      label: 'تاريخ البداية',
                                      value: startsAt,
                                      required: true,
                                      enabled: !busy,
                                      compact: true,
                                      onChanged: (value) => setState(() {
                                        startsAt = value;
                                        formError = null;
                                      }),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _dateField(
                                      label: 'تاريخ النهاية',
                                      value: endsAt,
                                      required: true,
                                      enabled: !busy,
                                      compact: true,
                                      onChanged: (value) => setState(() {
                                        endsAt = value;
                                        formError = null;
                                      }),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      key: const ValueKey('event-country'),
                                      controller: country,
                                      textDirection: TextDirection.rtl,
                                      maxLength: 100,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        counterText: '',
                                        labelText: 'الدولة',
                                        prefixIcon: Icon(Icons.flag_outlined),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      key: const ValueKey('event-city'),
                                      controller: city,
                                      textDirection: TextDirection.rtl,
                                      maxLength: 100,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        counterText: '',
                                        labelText: 'المدينة',
                                        prefixIcon: Icon(
                                          Icons.location_city_outlined,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: const ValueKey('event-address'),
                                controller: location,
                                textDirection: TextDirection.rtl,
                                maxLength: 500,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  labelText: 'العنوان التفصيلي',
                                  hintText: 'المبنى، الشارع، رقم القاعة',
                                  prefixIcon: Icon(Icons.location_on_outlined),
                                ),
                                validator: (value) =>
                                    value == null || value.trim().isEmpty
                                    ? 'الموقع مطلوب.'
                                    : null,
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      key: const ValueKey('event-latitude'),
                                      controller: latitude,
                                      textDirection: TextDirection.ltr,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                            signed: true,
                                          ),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        labelText: 'خط العرض',
                                        hintText: '24.7136',
                                        prefixIcon: Icon(
                                          Icons.my_location_outlined,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextFormField(
                                      key: const ValueKey('event-longitude'),
                                      controller: longitude,
                                      textDirection: TextDirection.ltr,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                            signed: true,
                                          ),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        labelText: 'خط الطول',
                                        hintText: '46.6753',
                                        prefixIcon: Icon(
                                          Icons.explore_outlined,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: 12,
                                  top: 3,
                                ),
                                child: Text(
                                  'إحداثيات GPS: أدخل الإحداثيين معاً أو اتركهما فارغين.',
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: capacity,
                                      textDirection: TextDirection.rtl,
                                      keyboardType: TextInputType.number,
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        contentPadding: EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        labelText: 'السعة',
                                        hintText: '250',
                                        prefixIcon: Icon(Icons.people_outline),
                                      ),
                                      validator: (value) {
                                        final count = int.tryParse(
                                          value?.trim() ?? '',
                                        );
                                        return count == null || count < 1
                                            ? 'أدخل سعة صحيحة أكبر من صفر.'
                                            : null;
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: _RoomCountField(
                                      value: roomCount,
                                      enabled: !busy,
                                      onChanged: (value) =>
                                          setState(() => roomCount = value),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                controller: description,
                                textDirection: TextDirection.rtl,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  labelText: 'الوصف',
                                  hintText: 'أضف نبذة عن الفعالية',
                                  prefixIcon: Icon(Icons.notes_outlined),
                                  alignLabelWithHint: true,
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: const ValueKey('event-purpose'),
                                controller: purpose,
                                textDirection: TextDirection.rtl,
                                maxLength: 2000,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText: 'الغرض من الفعالية',
                                  alignLabelWithHint: true,
                                  prefixIcon: Icon(Icons.flag_circle_outlined),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: const ValueKey('event-objectives'),
                                controller: objectives,
                                textDirection: TextDirection.rtl,
                                maxLines: 3,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText:
                                      'الأهداف التفصيلية (هدف في كل سطر)',
                                  hintText: 'أضف كل هدف في سطر مستقل',
                                  alignLabelWithHint: true,
                                  prefixIcon: Icon(Icons.checklist_outlined),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: const ValueKey('event-target-audience'),
                                controller: targetAudience,
                                textDirection: TextDirection.rtl,
                                maxLength: 300,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText: 'الفئة المستهدفة',
                                  hintText: 'مثال: الطلاب والباحثون',
                                  alignLabelWithHint: true,
                                  prefixIcon: Icon(Icons.groups_outlined),
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextFormField(
                                key: const ValueKey('event-tracks'),
                                controller: tracks,
                                textDirection: TextDirection.rtl,
                                maxLines: 2,
                                decoration: const InputDecoration(
                                  isDense: true,
                                  labelText:
                                      'المحاور الرئيسية (محور في كل سطر)',
                                  hintText: 'أضف كل محور في سطر مستقل',
                                  alignLabelWithHint: true,
                                  prefixIcon: Icon(Icons.topic_outlined),
                                ),
                              ),
                              const SizedBox(height: 4),
                              if (!showCloseDate)
                                Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: TextButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () => setState(
                                            () => showCloseDate = true,
                                          ),
                                    icon: const Icon(
                                      Icons.schedule_outlined,
                                      size: 18,
                                    ),
                                    label: const Text('موعد إغلاق اختياري'),
                                  ),
                                )
                              else ...[
                                _dateField(
                                  label: 'إغلاق التسجيل (اختياري)',
                                  value: closesAt,
                                  required: false,
                                  enabled: !busy,
                                  onChanged: (value) => setState(() {
                                    closesAt = value;
                                    formError = null;
                                  }),
                                  onClear: closesAt == null
                                      ? null
                                      : () => setState(() => closesAt = null),
                                ),
                                const SizedBox(height: 4),
                              ],
                              _EditorSwitch(
                                title: 'تفعيل رموز QR',
                                value: qrEnabled,
                                enabled: !busy,
                                onChanged: (value) =>
                                    setState(() => qrEnabled = value),
                              ),
                              _EditorSwitch(
                                title: 'السماح بالتسجيل العام',
                                value: publicRegistrationEnabled,
                                enabled: !busy,
                                onChanged: (value) => setState(
                                  () => publicRegistrationEnabled = value,
                                ),
                              ),
                              _EditorSwitch(
                                title: 'نشر في كتالوج المشاركين',
                                value: publishToCatalog,
                                enabled: !busy && catalogBackendEnabled,
                                onChanged: (value) =>
                                    setState(() => publishToCatalog = value),
                              ),
                              Padding(
                                padding: EdgeInsetsDirectional.only(
                                  start: 12,
                                  end: 8,
                                  bottom: 6,
                                ),
                                child: Text(
                                  catalogBackendEnabled
                                      ? 'يتطلب اتصالاً وقواعد Firestore المنشورة وحساب منظم معتمداً. تظهر بيانات الفعالية والعدد الإجمالي فقط؛ لا تظهر هويات المشاركين.'
                                      : 'الكتالوج السحابي غير مفعّل حتى تُنشر قواعد Firestore المراجعة ويُفعّل البناء. يمكنك حفظ الفعالية محلياً فقط؛ لا يمكن نشرها أو تأكيد حجوزات عبر الإنترنت.',
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 11,
                                    height: 1.4,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (formError != null) ...[
                                _InlineError(message: formError!),
                                const SizedBox(height: 12),
                                const _LocalSaveNotice(),
                                const SizedBox(height: 8),
                              ],
                              if (canChangeStatus) ...[
                                SizedBox(
                                  height: 50,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: OutlinedButton.icon(
                                          onPressed: busy
                                              ? null
                                              : () => _saveAs('draft'),
                                          icon: const Icon(
                                            Icons.save_as_outlined,
                                            size: 18,
                                          ),
                                          label: const Text('حفظ كمسودة'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: ElevatedButton.icon(
                                          onPressed: busy
                                              ? null
                                              : () => _saveAs('active'),
                                          icon: busy
                                              ? const SizedBox.square(
                                                  dimension: 18,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: Colors.white,
                                                      ),
                                                )
                                              : const Icon(
                                                  Icons.publish_outlined,
                                                  size: 18,
                                                ),
                                          label: Text(
                                            isEditing
                                                ? 'حفظ وتفعيل الفعالية'
                                                : 'إنشاء الفعالية',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else ...[
                                SizedBox(
                                  height: 50,
                                  child: ElevatedButton.icon(
                                    onPressed: busy
                                        ? null
                                        : () => _saveAs(status),
                                    icon: busy
                                        ? const SizedBox.square(
                                            dimension: 18,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                              color: Colors.white,
                                            ),
                                          )
                                        : const Icon(
                                            Icons.save_outlined,
                                            size: 18,
                                          ),
                                    label: const Text(
                                      'حفظ التعديلات',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 6),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              DesignBottomNav(
                selectedIndex: 1,
                organizer: true,
                onTap: busy ? null : _navigate,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dateField({
    required String label,
    required DateTime? value,
    required bool required,
    required bool enabled,
    bool compact = false,
    required ValueChanged<DateTime?> onChanged,
    VoidCallback? onClear,
  }) => FormField<DateTime>(
    initialValue: value,
    validator: (fieldValue) =>
        required && fieldValue == null ? 'حدد $label.' : null,
    builder: (field) => InkWell(
      onTap: enabled
          ? () async {
              final picked = await _pickDateTime(field.value ?? value);
              if (picked == null || !mounted) return;
              final utc = picked.toUtc();
              field.didChange(utc);
              onChanged(utc);
            }
          : null,
      borderRadius: BorderRadius.circular(14),
      child: InputDecorator(
        isEmpty: false,
        decoration: InputDecoration(
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelText: label,
          errorText: field.errorText,
          isDense: compact,
          contentPadding: compact
              ? const EdgeInsets.symmetric(horizontal: 8, vertical: 8)
              : null,
          prefixIcon: Icon(
            Icons.calendar_month_outlined,
            size: compact ? 18 : 24,
          ),
          prefixIconConstraints: compact
              ? const BoxConstraints(minWidth: 32, minHeight: 40)
              : null,
          suffixIcon: onClear == null
              ? compact
                    ? null
                    : const Icon(Icons.access_time_outlined)
              : IconButton(
                  tooltip: 'مسح تاريخ إغلاق التسجيل',
                  onPressed: enabled
                      ? () {
                          field.didChange(null);
                          onClear();
                        }
                      : null,
                  icon: const Icon(Icons.close),
                ),
        ),
        child: Text(
          compact
              ? value == null
                    ? 'اختر التاريخ'
                    : _formatCompactDate(value)
              : value == null
              ? 'اختر التاريخ والوقت'
              : _formatDateTime(value),
          textAlign: TextAlign.right,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: value == null ? AppColors.muted : AppColors.brand,
            fontSize: compact ? 11 : null,
          ),
        ),
      ),
    ),
  );
}

class _EventEditorHeader extends StatelessWidget {
  const _EventEditorHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(14, 8, 14, 16),
    decoration: const BoxDecoration(
      color: AppColors.brand,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    child: Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'العودة',
              onPressed: onBack,
              color: Colors.white,
              icon: const Icon(Icons.arrow_back),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.person_outline, color: Colors.white, size: 18),
                  SizedBox(width: 5),
                  Text(
                    'منظم',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const _EventEditorMark(),
        const SizedBox(height: 2),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _AccentLine(),
            SizedBox(width: 9),
            Text(
              'Smart Event Platform',
              textDirection: TextDirection.ltr,
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontFamily: 'Roboto',
              ),
            ),
            SizedBox(width: 9),
            _AccentLine(),
          ],
        ),
      ],
    ),
  );
}

class _EventEditorMark extends StatelessWidget {
  const _EventEditorMark();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 44,
    height: 44,
    child: Stack(
      alignment: Alignment.center,
      children: [
        const Icon(
          Icons.calendar_month_outlined,
          color: Colors.white,
          size: 38,
        ),
        Container(
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: AppColors.brand,
            border: Border.all(color: AppColors.brand, width: 2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: const Icon(Icons.qr_code_2, color: AppColors.accent, size: 22),
        ),
      ],
    ),
  );
}

class _AccentLine extends StatelessWidget {
  const _AccentLine();

  @override
  Widget build(BuildContext context) => Container(
    width: 30,
    height: 2,
    decoration: BoxDecoration(
      color: AppColors.accent,
      borderRadius: BorderRadius.circular(2),
    ),
  );
}

class _LocalSaveNotice extends StatelessWidget {
  const _LocalSaveNotice();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.brand.withValues(alpha: .06),
      border: Border.all(color: AppColors.brand.withValues(alpha: .16)),
      borderRadius: BorderRadius.circular(10),
    ),
    child: const Row(
      children: [
        Icon(Icons.storage_outlined, color: AppColors.brand, size: 18),
        SizedBox(width: 6),
        Expanded(
          child: Text(
            'تُحفظ التغييرات محلياً أولاً. النشر العام يتطلب اتصالاً وموافقة النشر أعلاه؛ وهو منفصل عن مزامنة بيانات الحساب الخاصة.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.brand, fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 4,
        height: 20,
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(4),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        label,
        style: const TextStyle(
          color: AppColors.brand,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
      ),
    ],
  );
}

class _RoomCountField extends StatelessWidget {
  const _RoomCountField({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final int value;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => InputDecorator(
    decoration: const InputDecoration(
      labelText: 'عدد القاعات',
      prefixIcon: Icon(Icons.meeting_room_outlined),
      contentPadding: EdgeInsetsDirectional.fromSTEB(8, 4, 12, 4),
    ),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: 'زيادة عدد القاعات',
          onPressed: !enabled || value >= 99
              ? null
              : () => onChanged(value + 1),
          color: AppColors.accent,
          constraints: const BoxConstraints.tightFor(width: 28, height: 32),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: const Icon(Icons.add),
        ),
        Text(
          '$value',
          style: const TextStyle(
            color: AppColors.brand,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        IconButton(
          tooltip: 'تقليل عدد القاعات',
          onPressed: !enabled || value <= 1 ? null : () => onChanged(value - 1),
          color: AppColors.brand,
          constraints: const BoxConstraints.tightFor(width: 28, height: 32),
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          icon: const Icon(Icons.remove),
        ),
      ],
    ),
  );
}

class _EditorSwitch extends StatelessWidget {
  const _EditorSwitch({
    required this.title,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final String title;
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile.adaptive(
    contentPadding: EdgeInsets.zero,
    dense: true,
    visualDensity: const VisualDensity(horizontal: -3, vertical: -3),
    controlAffinity: ListTileControlAffinity.leading,
    title: Text(
      title,
      style: const TextStyle(
        color: AppColors.brand,
        fontWeight: FontWeight.w700,
      ),
    ),
    value: value,
    onChanged: enabled ? onChanged : null,
    activeThumbColor: AppColors.accent,
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.danger.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline, color: AppColors.danger),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: const TextStyle(color: AppColors.danger)),
        ),
      ],
    ),
  );
}

bool _sameDate(DateTime? first, DateTime? second) {
  if (first == null || second == null) return first == second;
  return first.toUtc().isAtSameMomentAs(second.toUtc());
}

String _joinLines(Iterable<String> values) => values.join('\n');

List<String> _splitLines(String value) => value
    .split(RegExp(r'\r?\n'))
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .toSet()
    .toList(growable: false);

double? _parseCoordinate(String value) {
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;
  return double.tryParse(_normalizeArabicDigits(trimmed));
}

String _normalizeArabicDigits(String value) {
  final result = StringBuffer();
  for (final rune in value.runes) {
    if (rune >= 0x0660 && rune <= 0x0669) {
      result.writeCharCode(0x30 + rune - 0x0660);
    } else if (rune >= 0x06F0 && rune <= 0x06F9) {
      result.writeCharCode(0x30 + rune - 0x06F0);
    } else if (rune == 0x066B) {
      result.write('.');
    } else if (rune == 0x2212) {
      result.write('-');
    } else {
      result.writeCharCode(rune);
    }
  }
  return result.toString();
}

String _formatCompactDate(DateTime value) {
  final local = value.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month • $hour:$minute';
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
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final period = local.hour < 12 ? 'ص' : 'م';
  final minute = local.minute.toString().padLeft(2, '0');
  return '${local.day} ${months[local.month - 1]} ${local.year} • $hour:$minute $period';
}
