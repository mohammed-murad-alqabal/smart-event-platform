enum AppRole { participant, organizer, admin }

extension AppRoleParsing on AppRole {
  String get storageValue => name;
}

extension AppRoleLabels on AppRole {
  String get label => switch (this) {
    AppRole.participant => 'مشارك',
    AppRole.organizer => 'منظم',
    AppRole.admin => 'مدير',
  };

  String get greeting => switch (this) {
    AppRole.participant => 'مرحباً بك في فعالياتك القادمة',
    AppRole.organizer => 'أدر فعالياتك من مكان واحد',
    AppRole.admin => 'إدارة النظام والصلاحيات',
  };
}

final class DemoEvent {
  const DemoEvent({
    required this.title,
    required this.location,
    required this.date,
    required this.attendees,
    required this.color,
  });

  final String title;
  final String location;
  final String date;
  final String attendees;
  final int color;
}

const demoEvents = <DemoEvent>[
  DemoEvent(
    title: 'ملتقى التقنية والابتكار',
    location: 'قاعة المؤتمرات الرئيسية',
    date: '18 أكتوبر 2026',
    attendees: '285 مشاركاً',
    color: 0xFF004C4C,
  ),
  DemoEvent(
    title: 'يوم ريادة الأعمال',
    location: 'مركز الابتكار الجامعي',
    date: '24 أكتوبر 2026',
    attendees: '120 مشاركاً',
    color: 0xFFE36414,
  ),
  DemoEvent(
    title: 'منتدى البيانات والذكاء الاصطناعي',
    location: 'المسرح الكبير',
    date: '2 نوفمبر 2026',
    attendees: '350 مشاركاً',
    color: 0xFF2F6F8F,
  ),
];
