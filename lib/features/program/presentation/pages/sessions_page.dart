import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/ui_components.dart';

class SessionsPage extends ConsumerWidget {
  const SessionsPage({super.key, required this.eventId});
  final String eventId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(appBar: AppBar(title: const Text('برنامج الفعالية')), body: ref.watch(sessionsProvider(eventId)).when(loading: () => const Center(child: CircularProgressIndicator()), error: (_, __) => const EmptyStateView(title: 'تعذر تحميل الجلسات', message: 'حدث خطأ أثناء قراءة البرنامج المحلي.', icon: Icons.error_outline), data: (sessions) => sessions.isEmpty ? const EmptyStateView(title: 'لا توجد جلسات', message: 'لم تتم إضافة جلسات لهذه الفعالية بعد.') : ListView.separated(padding: const EdgeInsets.all(16), itemCount: sessions.length, separatorBuilder: (_, __) => const SizedBox(height: 10), itemBuilder: (context, index) {
    final session = sessions[index];
    final saved = ref.watch(savedSessionControllerProvider(session.id));
    return Card(child: ListTile(contentPadding: const EdgeInsets.all(14), leading: CircleAvatar(backgroundColor: AppColors.brand, child: Text('${session.startsAt.hour}:${session.startsAt.minute.toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white, fontSize: 11))), title: Text(session.title, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Padding(padding: const EdgeInsets.only(top: 8), child: Text(session.description)), trailing: saved.when(data: (isSaved) => IconButton(onPressed: isSaved ? null : () => ref.read(savedSessionControllerProvider(session.id).notifier).save(), icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border, color: isSaved ? AppColors.accent : null)), loading: () => const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)), error: (_, __) => IconButton(onPressed: () => ref.read(savedSessionControllerProvider(session.id).notifier).save(), icon: const Icon(Icons.refresh))));
  }));
}
