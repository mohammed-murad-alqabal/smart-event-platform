import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';

class MyTicketsPage extends StatelessWidget {
  const MyTicketsPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تذاكري')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
            Row(children: [const CircleAvatar(backgroundColor: AppColors.brand, child: Icon(Icons.event, color: Colors.white)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('ملتقى التقنية والابتكار', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), const Text('18 أكتوبر 2026 · القاعة الرئيسية', style: TextStyle(color: AppColors.muted))]))]),
            const SizedBox(height: 22),
            Container(width: 190, height: 190, color: Colors.white, padding: const EdgeInsets.all(8), child: const Center(child: Icon(Icons.qr_code_2, size: 168, color: Colors.black))),
            const SizedBox(height: 12),
            const Text('التذكرة صالحة', style: TextStyle(color: AppColors.success, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            const Text('يتم التحقق من الرمز محلياً عند الدخول', style: TextStyle(color: AppColors.muted)),
          ]))),
        ]),
      );
}
