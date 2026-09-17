import 'package:flutter/material.dart';

/// نقطة تجميع التطبيق؛ تُحقن الاعتمادات الفعلية أثناء مرحلة التنفيذ.
class SmartEventApp extends StatelessWidget {
  const SmartEventApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'نظام إدارة الفعاليات الذكي',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF004C4C),
          secondary: const Color(0xFFE36414),
        ),
        fontFamily: 'NotoSansArabic',
        useMaterial3: true,
      ),
      home: const Placeholder(),
    );
  }
}
