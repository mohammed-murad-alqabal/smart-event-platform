# طبقة واجهات Flutter

تحتوي هذه المرحلة على أول تنفيذ فعلي لطبقة `presentation` وفق تصاميم `design/ui`.

## المنفذ

- `main.dart`: نقطة تشغيل Flutter.
- `app/app_theme.dart`: الألوان والثيم العربي واتجاه RTL.
- `app/router/app_routes.dart`: مسارات الواجهات الأساسية.
- `features/auth/presentation/pages/login_page.dart`: الدخول واختيار الدور التجريبي.
- `features/events/presentation/pages/home_page.dart`: Shell المشارك والتنقل السفلي والفعاليات.
- `features/events/presentation/pages/event_details_page.dart`: تفاصيل الفعالية والتسجيل المحلي التجريبي.
- `features/program/presentation/pages/sessions_page.dart`: البرنامج وحفظ الجلسات في حالة الشاشة.
- `features/tickets/presentation/pages/my_tickets_page.dart`: التذكرة الرقمية ومرجع QR.
- `features/organizer/presentation/pages/organizer_dashboard_page.dart`: لوحة المنظم والتنقل الإداري.
- `shared/widgets/ui_components.dart`: البطاقات وحالات الفراغ ومؤشر Offline.

## حد المرحلة

البيانات في هذه الشاشات تجريبية وموجودة داخل `app/app_models.dart`. لا تنفذ الواجهة SQL مباشرة. الخطوة التالية هي إنشاء حالات الاستخدام ومزودات الحالة وربطها بعقود المستودعات المحلية، ثم استبدال `DemoEvent` بكيانات المجال.
