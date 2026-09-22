import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/entities/session.dart';

class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key, required this.eventId});
  final String eventId;
  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  final saved = <String>{};
  late Future<List<Session>> sessions;

  @override
  void initState() { super.initState(); sessions = LocalDataScope.of(context).data.listSessions(widget.eventId); }

  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('برنامج الفعالية')), body: FutureBuilder<List<Session>>(future: sessions, builder: (context, snapshot) {
    if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
    if (snapshot.hasError) return const EmptyStateView(title: 'تعذر تحميل الجلسات', message: 'حدث خطأ أثناء قراءة البرنامج المحلي.', icon: Icons.error_outline);
    final items = snapshot.data ?? const <Session>[];
    if (items.isEmpty) return const EmptyStateView(title: 'لا توجد جلسات', message: 'لم تتم إضافة جلسات لهذه الفعالية بعد.');
    return ListView.separated(padding: const EdgeInsets.all(16), itemCount: items.length, separatorBuilder: (_, __) => const SizedBox(height: 10), itemBuilder: (context, index) {
      final session = items[index]; final isSaved = saved.contains(session.id);
      return Card(child: ListTile(contentPadding: const EdgeInsets.all(14), leading: CircleAvatar(backgroundColor: AppColors.brand, child: Text('${session.startsAt.hour}:${session.startsAt.minute.toString().padLeft(2, '0')}', style: const TextStyle(color: Colors.white, fontSize: 11))), title: Text(session.title, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Padding(padding: const EdgeInsets.only(top: 8), child: Text(session.description)), trailing: IconButton(onPressed: () async { if (isSaved) { setState(() => saved.remove(session.id)); } else { await LocalDataScope.of(context).data.saveSessionForUser(userId: 'participant-demo', sessionId: session.id); if (mounted) setState(() => saved.add(session.id)); } }, icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border, color: isSaved ? AppColors.accent : null))));
    });
  }));
}
