import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/design_system.dart';

void _notice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.brand,
    body: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.event_available, color: Colors.white, size: 92),
          const SizedBox(height: 24),
          const Text(
            'نظام إدارة الفعاليات الذكي',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Smart Event Platform',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontFamily: 'Roboto',
            ),
          ),
          const SizedBox(height: 70),
          const StatusPill(
            label: 'يعمل دون إنترنت',
            color: Colors.white,
            icon: Icons.cloud_off,
          ),
          const SizedBox(height: 34),
          SizedBox(
            width: 170,
            child: LinearProgressIndicator(
              color: AppColors.accent,
              backgroundColor: Colors.white24,
            ),
          ),
        ],
      ),
    ),
  );
}

class RegistrationPage extends StatelessWidget {
  const RegistrationPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'إنشاء حساب جديد',
    header: false,
    child: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 12),
        const Icon(Icons.person_add_alt_1, color: AppColors.brand, size: 58),
        const SizedBox(height: 18),
        const Text(
          'أنشئ حسابك المحلي',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.bold,
            color: AppColors.brand,
          ),
        ),
        const SizedBox(height: 24),
        const TextField(
          decoration: InputDecoration(
            labelText: 'الاسم الكامل',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 14),
        const TextField(
          decoration: InputDecoration(
            labelText: 'البريد الإلكتروني',
            prefixIcon: Icon(Icons.email_outlined),
          ),
        ),
        const SizedBox(height: 14),
        const TextField(
          obscureText: true,
          decoration: InputDecoration(
            labelText: 'كلمة المرور',
            prefixIcon: Icon(Icons.lock_outline),
          ),
        ),
        const SizedBox(height: 22),
        ElevatedButton(
          onPressed: () => _notice(context, 'تم إنشاء الحساب محلياً'),
          child: const Text('إنشاء الحساب'),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('لدي حساب بالفعل'),
        ),
      ],
    ),
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'الملف الشخصي',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const CircleAvatar(
          radius: 48,
          backgroundColor: AppColors.brand,
          child: Icon(Icons.person, color: Colors.white, size: 50),
        ),
        const SizedBox(height: 12),
        const Text(
          'محمد مراد',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: AppColors.brand,
          ),
        ),
        const Text(
          'مشارك',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 24),
        const DesignCard(
          child: Column(
            children: [
              ListTile(
                leading: Icon(Icons.email_outlined),
                title: Text('البريد الإلكتروني'),
                subtitle: Text('participant@example.test'),
              ),
              Divider(height: 1),
              ListTile(
                leading: Icon(Icons.phone_outlined),
                title: Text('رقم الهاتف'),
                subtitle: Text('+967 777 000 000'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: () => _notice(context, 'تم حفظ التعديلات محلياً'),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('تعديل الملف'),
        ),
      ],
    ),
  );
}

class DigitalBadgePage extends StatelessWidget {
  const DigitalBadgePage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'بطاقة الدخول',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DesignCard(
          child: Column(
            children: [
              const StatusPill(label: 'تذكرة صالحة'),
              const SizedBox(height: 14),
              const Text(
                'ملتقى التقنية والابتكار',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 20,
                  color: AppColors.brand,
                ),
              ),
              const SizedBox(height: 6),
              const Text('محمد مراد'),
              const SizedBox(height: 20),
              const FakeQrCode(),
              const SizedBox(height: 12),
              const Text(
                'اعرض الرمز عند الدخول',
                style: TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ElevatedButton.icon(
          onPressed: () => _notice(context, 'تم تجهيز البطاقة للمشاركة'),
          icon: const Icon(Icons.share_outlined),
          label: const Text('مشاركة البطاقة'),
        ),
      ],
    ),
  );
}

class BusinessCardScannerPage extends StatelessWidget {
  const BusinessCardScannerPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'مسح بطاقة العمل',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DesignCard(
          child: Column(
            children: [
              Container(
                height: 260,
                decoration: BoxDecoration(
                  color: AppColors.brand.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.accent, width: 2),
                ),
                child: const Center(
                  child: Icon(
                    Icons.document_scanner_outlined,
                    size: 82,
                    color: AppColors.brand,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'ضع البطاقة داخل الإطار ثم التقط صورة',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ElevatedButton.icon(
          onPressed: () =>
              _notice(context, 'تم استخراج البيانات؛ راجعها قبل الحفظ'),
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('التقاط البطاقة'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(onPressed: () {}, child: const Text('فتح الكاميرا')),
      ],
    ),
  );
}

class ContactsPage extends StatelessWidget {
  const ContactsPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'جهات الاتصال',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DesignSectionTitle('شبكة علاقاتك', action: 'إضافة'),
        const SizedBox(height: 12),
        ...[
          'سارة أحمد|مديرة منتجات|شركة التقنية',
          'علي محمد|مطور برمجيات|مختبر الابتكار',
          'نورا حسن|باحثة|جامعة صنعاء',
        ].map((item) {
          final parts = item.split('|');
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DesignCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: AppColors.brand,
                  child: Icon(Icons.person, color: Colors.white),
                ),
                title: Text(
                  parts[0],
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('${parts[1]} • ${parts[2]}'),
                trailing: const Icon(Icons.chevron_left),
              ),
            ),
          );
        }),
      ],
    ),
  );
}

class OrganizerCreateEventPage extends StatelessWidget {
  const OrganizerCreateEventPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'إنشاء فعالية جديدة',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const TextField(
          decoration: InputDecoration(
            labelText: 'اسم الفعالية',
            prefixIcon: Icon(Icons.event_outlined),
          ),
        ),
        const SizedBox(height: 12),
        const TextField(
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'وصف الفعالية',
            prefixIcon: Icon(Icons.notes_outlined),
          ),
        ),
        const SizedBox(height: 12),
        const TextField(
          decoration: InputDecoration(
            labelText: 'الموقع',
            prefixIcon: Icon(Icons.location_on_outlined),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: const TextField(
                decoration: InputDecoration(labelText: 'السعة'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: const TextField(
                decoration: InputDecoration(labelText: 'التاريخ'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        ElevatedButton.icon(
          onPressed: () => _notice(context, 'تم حفظ الفعالية محلياً'),
          icon: const Icon(Icons.save_outlined),
          label: const Text('إنشاء الفعالية'),
        ),
      ],
    ),
  );
}

class ManageSessionsPage extends StatelessWidget {
  const ManageSessionsPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'إدارة الجلسات',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DesignSectionTitle('جلسات الفعالية', action: 'إضافة جلسة'),
        const SizedBox(height: 12),
        ...[
          'الجلسة الافتتاحية|10:00 ص|القاعة الرئيسية',
          'الذكاء الاصطناعي في الأعمال|12:00 م|قاعة 201',
          'التجربة الرقمية للمشارك|02:00 م|قاعة 202',
        ].map((item) {
          final p = item.split('|');
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DesignCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const CircleAvatar(
                  backgroundColor: AppColors.brand,
                  child: Icon(Icons.play_arrow, color: Colors.white),
                ),
                title: Text(
                  p[0],
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text('${p[1]} • ${p[2]}'),
                trailing: const Icon(Icons.edit_outlined),
              ),
            ),
          );
        }),
      ],
    ),
  );
}

class AttendeesPage extends StatelessWidget {
  const AttendeesPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'إدارة المشاركين',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DesignSectionTitle('قائمة المسجلين'),
        const SizedBox(height: 12),
        TextField(
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'ابحث عن مشارك',
          ),
        ),
        const SizedBox(height: 12),
        ...['محمد مراد', 'سارة أحمد', 'علي محمد', 'نورا حسن'].map(
          (name) => DesignCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(name),
              subtitle: const Text('مسجل • لم يسجل الحضور بعد'),
              trailing: const StatusPill(
                label: 'مسجل',
                color: AppColors.accent,
                icon: Icons.event_available,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class QrScannerPage extends StatelessWidget {
  const QrScannerPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'ماسح الدخول',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          height: 330,
          decoration: BoxDecoration(
            color: AppColors.brand,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(Icons.qr_code_scanner, color: Colors.white, size: 150),
              Positioned(
                top: 24,
                child: Container(
                  width: 230,
                  height: 230,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.accent, width: 4),
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const DesignCard(
          child: Column(
            children: [
              StatusPill(
                label: 'بانتظار مسح رمز QR',
                color: AppColors.muted,
                icon: Icons.qr_code_scanner,
              ),
              SizedBox(height: 12),
              Text('سيظهر اسم حامل التذكرة ونتيجة التحقق هنا'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: () => _notice(context, 'محاكاة: تم التحقق بنجاح'),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('مسح الرمز التالي'),
        ),
      ],
    ),
  );
}

class AttendanceLogPage extends StatelessWidget {
  const AttendanceLogPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'سجل الحضور',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DesignCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '342',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        color: AppColors.brand,
                      ),
                    ),
                    Text('حضور مسجل'),
                  ],
                ),
              ),
              StatusPill(label: '83%', color: AppColors.success),
            ],
          ),
        ),
        const SizedBox(height: 16),
        ...[
          'محمد مراد|الجلسة الافتتاحية|10:05 ص',
          'سارة أحمد|الذكاء الاصطناعي|10:08 ص',
          'علي محمد|التجربة الرقمية|10:12 ص',
        ].map((item) {
          final p = item.split('|');
          return DesignCard(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.check_circle, color: AppColors.success),
              title: Text(p[0]),
              subtitle: Text('${p[1]} • ${p[2]}'),
            ),
          );
        }),
      ],
    ),
  );
}

class RatingsFeedbackPage extends StatelessWidget {
  const RatingsFeedbackPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'التقييمات والملاحظات',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DesignCard(
          child: Row(
            children: [
              Text(
                '4.6',
                style: TextStyle(
                  fontSize: 42,
                  fontWeight: FontWeight.bold,
                  color: AppColors.brand,
                ),
              ),
              SizedBox(width: 16),
              Text(
                '★★★★★',
                style: TextStyle(color: AppColors.accent, fontSize: 24),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const DesignSectionTitle('متوسط تقييم الجلسات'),
        const SizedBox(height: 10),
        ...[
          'الجلسة الافتتاحية|4.8',
          'الذكاء الاصطناعي|4.6',
          'التجربة الرقمية|4.2',
        ].map((item) {
          final p = item.split('|');
          return DesignCard(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    p[0],
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  '${p[1]} ★',
                  style: const TextStyle(
                    color: AppColors.accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          );
        }),
      ],
    ),
  );
}

class ExportReportsPage extends StatelessWidget {
  const ExportReportsPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'التقارير',
    organizer: true,
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DesignSectionTitle('تقارير محلية جاهزة'),
        const SizedBox(height: 12),
        ...[
          'ملخص الفعالية',
          'سجل الحضور',
          'تقييمات الجلسات',
          'قائمة المشاركين',
        ].map(
          (title) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DesignCard(
              child: ListTile(
                leading: const Icon(
                  Icons.description_outlined,
                  color: AppColors.brand,
                ),
                title: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                trailing: OutlinedButton(
                  onPressed: () =>
                      _notice(context, 'سيتم تصدير التقرير محلياً'),
                  child: const Text('تصدير'),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'الإعدادات',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DesignSectionTitle('الإعدادات العامة'),
        const SizedBox(height: 8),
        DesignCard(
          child: Column(
            children: [
              SwitchListTile(
                value: true,
                onChanged: (_) {},
                title: const Text('التنبيهات المحلية'),
                secondary: const Icon(Icons.notifications_outlined),
              ),
              const Divider(height: 1),
              SwitchListTile(
                value: true,
                onChanged: (_) {},
                title: const Text('الوضع الداكن'),
                secondary: const Icon(Icons.dark_mode_outlined),
              ),
              const Divider(height: 1),
              ListTile(
                onTap: () {},
                leading: const Icon(Icons.language),
                title: const Text('اللغة'),
                trailing: const Text('العربية'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () =>
              _notice(context, 'البيانات محفوظة محلياً على هذا الجهاز'),
          icon: const Icon(Icons.storage_outlined),
          label: const Text('حول التخزين المحلي'),
        ),
      ],
    ),
  );
}

class OfflineStatusPage extends StatelessWidget {
  const OfflineStatusPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'حالة الاتصال',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const DesignCard(
          child: Column(
            children: [
              StatusPill(
                label: 'وضع Offline-First نشط',
                color: AppColors.success,
                icon: Icons.cloud_off,
              ),
              SizedBox(height: 14),
              Text(
                'تستمر القراءة والكتابة من SQLite دون اتصال بالإنترنت.',
                textAlign: TextAlign.center,
              ),
              SizedBox(height: 16),
              LinearProgressIndicator(value: 1, color: AppColors.success),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const DesignSectionTitle('التخزين المحلي'),
        const SizedBox(height: 10),
        const DesignCard(
          child: ListTile(
            leading: Icon(Icons.storage_outlined, color: AppColors.brand),
            title: Text('قاعدة SQLite على هذا الجهاز'),
            subtitle: Text(
              'لا تُشارك البيانات تلقائياً بين الأجهزة؛ يلزم نقل محلي موثوق عند تغيير الجهاز.',
            ),
          ),
        ),
      ],
    ),
  );
}

class SearchPage extends StatelessWidget {
  const SearchPage({super.key});
  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'البحث',
    child: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const TextField(
          decoration: InputDecoration(
            prefixIcon: Icon(Icons.search),
            hintText: 'ابحث عن فعالية أو جلسة',
          ),
        ),
        const SizedBox(height: 18),
        const DesignSectionTitle('اقتراحات البحث'),
        const SizedBox(height: 10),
        ...[
          'ملتقى التقنية والابتكار',
          'جلسات الذكاء الاصطناعي',
          'ورش ريادة الأعمال',
        ].map(
          (title) => DesignCard(
            child: ListTile(
              leading: const Icon(Icons.history, color: AppColors.muted),
              title: Text(title),
              trailing: const Icon(Icons.north_west),
            ),
          ),
        ),
      ],
    ),
  );
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final notifications = [
      'اقترب موعد الجلسة الافتتاحية',
      'تم إصدار تذكرتك الرقمية',
      'أضيفت جلسة جديدة إلى الفعالية',
    ];
    return PageScaffold(
      title: 'الإشعارات',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final title in notifications)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DesignCard(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.accent,
                    child: Icon(Icons.notifications, color: Colors.white),
                  ),
                  title: Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: const Text('منذ وقت قصير'),
                  trailing: const Icon(Icons.chevron_left),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
