import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../features/program/domain/entities/room.dart';
import '../../../../features/program/domain/entities/speaker.dart';

class OrganizerResourcesPage extends ConsumerStatefulWidget {
  const OrganizerResourcesPage({super.key, required this.eventId});
  final String eventId;

  @override
  ConsumerState<OrganizerResourcesPage> createState() =>
      _OrganizerResourcesPageState();
}

class _OrganizerResourcesPageState extends ConsumerState<OrganizerResourcesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this);
  String? _busyId;
  Object? _operationError;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.eventId.trim().isEmpty) {
      return const Scaffold(
        body: Center(child: Text('معرّف الفعالية غير صالح.')),
      );
    }
    final rooms = ref.watch(organizerRoomsProvider(widget.eventId));
    final speakers = ref.watch(organizerSpeakersProvider(widget.eventId));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
          title: const Text('إدارة القاعات والمتحدثين'),
          backgroundColor: AppColors.brand,
          foregroundColor: Colors.white,
          systemOverlayStyle: SystemUiOverlayStyle.light.copyWith(
            statusBarColor: AppColors.brand,
          ),
          actions: [
            IconButton(
              tooltip: 'إعادة التحميل',
              onPressed: () {
                ref.invalidate(organizerRoomsProvider(widget.eventId));
                ref.invalidate(organizerSpeakersProvider(widget.eventId));
              },
              icon: const Icon(Icons.refresh),
            ),
          ],
          bottom: TabBar(
            controller: _tabs,
            isScrollable: false,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            indicatorSize: TabBarIndicatorSize.tab,
            indicatorWeight: 3,
            dividerColor: Colors.transparent,
            labelPadding: const EdgeInsets.symmetric(horizontal: 8),
            tabs: const [
              Tab(
                height: 68,
                icon: Icon(Icons.meeting_room_outlined),
                text: 'القاعات',
              ),
              Tab(
                height: 68,
                icon: Icon(Icons.person_outline),
                text: 'المتحدثون',
              ),
            ],
          ),
        ),
        body: Column(
          children: [
            if (_operationError != null)
              MaterialBanner(
                content: Text(
                  'تعذر تنفيذ العملية: ${_message(_operationError!)}',
                ),
                actions: [
                  TextButton(
                    onPressed: () => setState(() => _operationError = null),
                    child: const Text('إغلاق'),
                  ),
                ],
              ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [_roomsView(rooms), _speakersView(speakers)],
              ),
            ),
          ],
        ),
        floatingActionButton: AnimatedBuilder(
          animation: _tabs,
          builder: (_, __) => FloatingActionButton.extended(
            onPressed: _busyId == null
                ? () => _openEditor(context, room: _tabs.index == 0)
                : null,
            icon: const Icon(Icons.add),
            label: Text(_tabs.index == 0 ? 'إضافة قاعة' : 'إضافة متحدث'),
          ),
        ),
      ),
    );
  }

  Widget _roomsView(AsyncValue<List<Room>> state) => state.when(
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (error, _) => _ErrorView(
      message: _message(error),
      onRetry: () => ref.invalidate(organizerRoomsProvider(widget.eventId)),
    ),
    data: (items) => items.isEmpty
        ? const _EmptyView(
            icon: Icons.meeting_room_outlined,
            title: 'لا توجد قاعات',
            message: 'أضف أول قاعة لتسهيل تنظيم جلسات الفعالية.',
          )
        : _resourceList(
            items,
            (room) => ListTile(
              leading: const CircleAvatar(
                child: Icon(Icons.meeting_room_outlined),
              ),
              title: Text(room.name),
              subtitle: Text('السعة: ${room.capacity} شخص'),
              trailing: _actions(
                id: room.id,
                onEdit: () =>
                    _openEditor(context, room: true, initialRoom: room),
                onDelete: () => _deleteRoom(room),
              ),
            ),
          ),
  );

  Widget _speakersView(AsyncValue<List<Speaker>> state) => state.when(
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (error, _) => _ErrorView(
      message: _message(error),
      onRetry: () => ref.invalidate(organizerSpeakersProvider(widget.eventId)),
    ),
    data: (items) => items.isEmpty
        ? const _EmptyView(
            icon: Icons.person_outline,
            title: 'لا يوجد متحدثون',
            message: 'أضف المتحدثين ونبذة اختيارية عن كل منهم.',
          )
        : _resourceList(
            items,
            (speaker) => ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(speaker.name),
              subtitle: Text(
                speaker.bio.trim().isEmpty ? 'لا توجد نبذة' : speaker.bio,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: _actions(
                id: speaker.id,
                onEdit: () =>
                    _openEditor(context, room: false, initialSpeaker: speaker),
                onDelete: () => _deleteSpeaker(speaker),
              ),
            ),
          ),
  );

  Widget _resourceList<T>(List<T> items, Widget Function(T) builder) =>
      ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (_, index) => Card(child: builder(items[index])),
      );

  Widget _actions({
    required String id,
    required VoidCallback onEdit,
    required VoidCallback onDelete,
  }) {
    final busy = _busyId == id;
    return busy
        ? const SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : PopupMenuButton<String>(
            onSelected: (value) => value == 'edit' ? onEdit() : onDelete(),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('تعديل')),
              PopupMenuItem(value: 'delete', child: Text('حذف')),
            ],
          );
  }

  Future<void> _openEditor(
    BuildContext context, {
    required bool room,
    Room? initialRoom,
    Speaker? initialSpeaker,
  }) async {
    final result = await showDialog<Object?>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ResourceEditorDialog(
        eventId: widget.eventId,
        room: room,
        initialRoom: initialRoom,
        initialSpeaker: initialSpeaker,
      ),
    );
    if (result == null || !mounted) return;
    try {
      final user = await ref.read(currentUserProvider.future);
      final data = await ref.read(localAppDataProvider.future);
      if (user == null) throw StateError('يجب تسجيل الدخول أولاً.');
      if (room) {
        final value = result as Room;
        if (initialRoom == null) {
          await data.organizerManagement.createRoom(actor: user, room: value);
        } else {
          await data.organizerManagement.updateRoom(actor: user, room: value);
        }
      } else {
        final value = result as Speaker;
        if (initialSpeaker == null) {
          await data.organizerManagement.createSpeaker(
            actor: user,
            speaker: value,
          );
        } else {
          await data.organizerManagement.updateSpeaker(
            actor: user,
            speaker: value,
          );
        }
      }
      _invalidateAll();
    } catch (error) {
      if (mounted) setState(() => _operationError = error);
    }
  }

  Future<void> _deleteRoom(Room room) async {
    if (!await _confirmDelete('القاعة', room.name)) return;
    await _performDelete(room.id, () async {
      final user = await ref.read(currentUserProvider.future);
      final data = await ref.read(localAppDataProvider.future);
      if (user == null) throw StateError('يجب تسجيل الدخول أولاً.');
      await data.organizerManagement.deleteRoom(actor: user, roomId: room.id);
    });
  }

  Future<void> _deleteSpeaker(Speaker speaker) async {
    if (!await _confirmDelete('المتحدث', speaker.name)) return;
    await _performDelete(speaker.id, () async {
      final user = await ref.read(currentUserProvider.future);
      final data = await ref.read(localAppDataProvider.future);
      if (user == null) throw StateError('يجب تسجيل الدخول أولاً.');
      await data.organizerManagement.deleteSpeaker(
        actor: user,
        speakerId: speaker.id,
      );
    });
  }

  Future<void> _performDelete(String id, Future<void> Function() action) async {
    setState(() {
      _busyId = id;
      _operationError = null;
    });
    try {
      await action();
      _invalidateAll();
    } catch (error) {
      if (mounted) setState(() => _operationError = error);
    }
    if (mounted) setState(() => _busyId = null);
  }

  Future<bool> _confirmDelete(String type, String name) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text('حذف $type؟'),
          content: Text('سيتم حذف «$name» من الفعالية محلياً.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ) ??
      false;

  void _invalidateAll() {
    ref.invalidate(organizerRoomsProvider(widget.eventId));
    ref.invalidate(organizerSpeakersProvider(widget.eventId));
    ref.invalidate(organizerSessionsProvider(widget.eventId));
    ref.invalidate(organizerEventReportProvider);
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Exception: ', '');
}

class _ResourceEditorDialog extends StatefulWidget {
  const _ResourceEditorDialog({
    required this.eventId,
    required this.room,
    this.initialRoom,
    this.initialSpeaker,
  });
  final String eventId;
  final bool room;
  final Room? initialRoom;
  final Speaker? initialSpeaker;
  @override
  State<_ResourceEditorDialog> createState() => _ResourceEditorDialogState();
}

class _ResourceEditorDialogState extends State<_ResourceEditorDialog> {
  late final _name = TextEditingController(
    text: widget.initialRoom?.name ?? widget.initialSpeaker?.name ?? '',
  );
  late final _capacity = TextEditingController(
    text: widget.initialRoom?.capacity.toString() ?? '',
  );
  late final _bio = TextEditingController(
    text: widget.initialSpeaker?.bio ?? '',
  );
  final _formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    _name.dispose();
    _capacity.dispose();
    _bio.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      '${widget.initialRoom == null && widget.initialSpeaker == null ? 'إضافة' : 'تعديل'} ${widget.room ? 'قاعة' : 'متحدث'}',
    ),
    content: Form(
      key: _formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'الاسم'),
              validator: (value) =>
                  value == null || value.trim().isEmpty ? 'الاسم مطلوب' : null,
            ),
            if (widget.room) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _capacity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'السعة'),
                validator: (value) {
                  final capacity = int.tryParse(value?.trim() ?? '');
                  return capacity == null || capacity <= 0
                      ? 'أدخل سعة موجبة'
                      : null;
                },
              ),
            ] else ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _bio,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'نبذة (اختيارية)'),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(onPressed: _save, child: const Text('حفظ')),
    ],
  );

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final id =
        widget.initialRoom?.id ??
        widget.initialSpeaker?.id ??
        DateTime.now().microsecondsSinceEpoch.toString();
    Navigator.pop(
      context,
      widget.room
          ? Room(
              id: id,
              eventId: widget.initialRoom?.eventId ?? widget.eventId,
              name: _name.text.trim(),
              capacity: int.parse(_capacity.text.trim()),
            )
          : Speaker(
              id: id,
              eventId: widget.initialSpeaker?.eventId ?? widget.eventId,
              name: _name.text.trim(),
              bio: _bio.text.trim(),
            ),
    );
  }
}

class _EmptyView extends StatelessWidget {
  const _EmptyView({
    required this.icon,
    required this.title,
    required this.message,
  });
  final IconData icon;
  final String title;
  final String message;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: AppColors.brand),
          const SizedBox(height: 12),
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 6),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline, size: 48),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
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
