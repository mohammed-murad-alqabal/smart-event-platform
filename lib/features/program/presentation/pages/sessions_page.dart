import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';

class SessionsPage extends StatefulWidget {
  const SessionsPage({super.key});
  @override
  State<SessionsPage> createState() => _SessionsPageState();
}

class _SessionsPageState extends State<SessionsPage> {
  final saved = <int>{};
  final sessions = const [
    ('09:00', 'الافتتاح: مستقبل الفعاليات الذكية', 'د. أحمد العتيبي', 'القاعة الرئيسية'),
    ('11:00', 'بناء تجارب رقمية تتمحور حول المستخدم', 'سارة محمد', 'قاعة الابتكار'),
    ('14:00', 'البيانات المحلية والخصوصية', 'م. خالد القحطاني', 'القاعة الرئيسية'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('برنامج الفعالية')),
        body: ListView.separated(padding: const EdgeInsets.all(16), itemCount: sessions.length, separatorBuilder: (_, __) => const SizedBox(height: 10), itemBuilder: (context, index) {
          final session = sessions[index];
          final isSaved = saved.contains(index);
          return Card(child: ListTile(contentPadding: const EdgeInsets.all(14), leading: CircleAvatar(backgroundColor: AppColors.brand, child: Text(session.$1, style: const TextStyle(color: Colors.white, fontSize: 12))), title: Text(session.$2, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Padding(padding: const EdgeInsets.only(top: 8), child: Text('${session.$3}\n${session.$4}')), trailing: IconButton(onPressed: () => setState(() => isSaved ? saved.remove(index) : saved.add(index)), icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border, color: isSaved ? AppColors.accent : null))));
        }),
      );
}
