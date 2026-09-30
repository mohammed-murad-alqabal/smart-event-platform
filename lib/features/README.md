# طبقة واجهات Flutter

تحتوي هذه المرحلة على أول تنفيذ فعلي لطبقة `presentation` وفق تصاميم `design/ui`.

## المنفذ

- `main.dart`: نقطة تشغيل Flutter.
- `app/app_theme.dart`: الألوان والثيم العربي واتجاه RTL.
- `app/router/app_routes.dart`: مسارات الواجهات الأساسية.
- `features/auth/presentation/pages/login_page.dart`: الدخول المحلي والتحقق من دور الحساب.
- `features/events/presentation/pages/home_page.dart`: Shell المشارك والتنقل السفلي والفعاليات.
- `features/events/presentation/pages/event_details_page.dart`: تفاصيل الفعالية والتسجيل المحلي.
- `features/program/presentation/pages/sessions_page.dart`: البرنامج وحفظ الجلسات في حالة الشاشة.
- `features/tickets/presentation/pages/my_tickets_page.dart`: التذكرة الرقمية ومرجع QR.
- `features/organizer/presentation/pages/organizer_dashboard_page.dart`: لوحة المنظم والتنقل الإداري.
- `shared/widgets/ui_components.dart`: البطاقات وحالات الفراغ ومؤشر Offline.

## مسار البيانات الحالي

تبدأ التهيئة من `app/local_app_data.dart`، حيث تُفتح `SqfliteLocalDatabase` مرة واحدة ويُزرع سجل عرض محلي عند خلو القاعدة. تمر القراءة والكتابة عبر `EventRepositoryImpl` و`SessionRepositoryImpl` و`RegistrationRepositoryImpl` و`TicketRepositoryImpl`، ثم تصل إلى الواجهات عبر `LocalDataScope`. لا تنفذ الواجهة SQL مباشرة.

تستخدم شاشة الفعاليات كيان `Event`، وتستخدم شاشة الجلسات كيان `Session`. يؤدي التسجيل إلى إنشاء `RegistrationModel` ثم `TicketModel` داخل SQLite، بينما يحفظ زر الجلسة سجل `saved_sessions`. البيانات المعروضة ليست `DemoEvent`؛ بل بيانات محلية مزروعة في SQLite عند أول تشغيل فقط.

## حد المرحلة

هذا الربط يثبت مسار Offline-First الأساسي للعرض والتسجيل والتذكرة والبرنامج، مع جلسة مستخدم محلية وخدمة QR/OCR. ما يزال مطلوباً في المراحل التالية إضافة حالات استخدام مستقلة كاملة، واختبارات الجهاز، وإدارة المدير، وCRUD المنظم والتقارير، مع الإبقاء على قاعدة البيانات المحلية مصدر الحقيقة.
