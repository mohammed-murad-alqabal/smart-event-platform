# مطابقة تصاميم الواجهات مع تنفيذ Flutter

تمت مراجعة أصول `design/ui/assets/screens/` وعددها 25 شاشة. يميز هذا السجل بين الواجهة الإنتاجية الفعلية و`reference scaffold` حتى لا تُعد الصفحات الثابتة أو التجريبية تنفيذًا نهائيًا.

## القواعد المرئية المعتمدة

- **الاتجاه:** RTL وMobile-First.
- **الهوية:** `#004C4C` للرأس والهوية، و`#E36414` للأفعال والحالات النشطة.
- **الخلفية:** `#F7F9F9` مع بطاقات بيضاء وحواف مستديرة.
- **التنقل:** أربع وجهات للمشارك وخمس وجهات للمنظم.
- **الحالات:** تحميل، فراغ، خطأ، نجاح، Offline، ورفض الصلاحية برسالة نصية لا تعتمد على اللون وحده.
- **الخصوصية:** OCR يعرض نتيجة للمراجعة قبل الحفظ، والمزامنة السحابية غير مفعلة في MVP المحلي.

## سجل التنفيذ

| # | التصميم | المسار/التنفيذ | الحالة |
|---:|---|---|---|
| 1 | Splash Screen | `SplashPage` — `/splash` | مرجع بصري؛ ليست نقطة بدء التطبيق بعد |
| 2 | Login Screen | `LoginPage` | منفذ ومربوط |
| 3 | Registration Screen | `RegistrationPage` — `/register` | مرجع شكلي؛ الربط المحلي الكامل لاحق |
| 4 | Profile Screen | `ProfilePage` — `/profile` | مرجع شكلي؛ يوجد محتوى ملف داخل `HomePage` |
| 5 | Home Screen | `HomePage` + رأس البحث و`DesignBottomNav` | منفذ وظيفياً وبصرياً ضمن P0 |
| 6 | Event Details | `EventDetailsPage` | منفذ وظيفياً وبصرياً ضمن P0 |
| 7 | Sessions List | `SessionsPage` | منفذ وظيفياً |
| 8 | Digital Badge QR | `MyTicketsPage` + QR فعلي؛ `DigitalBadgePage` مرجع | منفذ وظيفياً؛ المرجع القديم غير إنتاجي |
| 9 | Recommendations | `RecommendationsPage` | منفذ وظيفياً من SQLite |
| 10 | Session Details & Rating | `SessionsPage` + `RateSessionDialog` | منفذ وظيفياً بعد الحضور |
| 11 | Business Card OCR | `BusinessCardOcrPage` — `/contacts/ocr` | منفذ فعلياً مع معاينة وتأكيد حفظ محلي ضمن P1 |
| 12 | Contacts / Networking | `ContactsPage` — `/contacts` | مرجع/حالة فارغة؛ CRUD مستقل لاحق |
| 13 | Organizer Dashboard | `OrganizerDashboardPage` | منفذ وظيفياً وبصرياً ضمن P0 |
| 14 | Create Event | `OrganizerCreateEventPage` — `/organizer/events/create` | منفذ بصرياً؛ CRUD الكامل مرحلة لاحقة |
| 15 | Manage Sessions | `ManageSessionsPage` — `/organizer/sessions` | منفذ بصرياً؛ CRUD الكامل مرحلة لاحقة |
| 16 | Attendees Management | `AttendeesPage` — `/organizer/attendees` | منفذ بصرياً |
| 17 | QR Scanner | `QrScannerPage` — `/organizer/scan` | منفذ فعلياً عبر mobile_scanner وخدمة تحقق SQLite |
| 18 | Attendance Log | `AttendanceLogPage` — `/organizer/attendance` | منفذ بصرياً مع سجل محلي قائم |
| 19 | Ratings & Feedback | `RatingsFeedbackPage` — `/organizer/ratings` | منفذ بصرياً مع تقييم المشارك قائم |
| 20 | Export Reports | `OrganizerReportsPage` — `/organizer/reports` | منفذ محلياً ببطاقات معاينة وCSV؛ PDF/JSON عبر مسار التقارير العام |
| 21 | Settings | `SettingsPage` — `/settings` | منفذ مع توضيح التخزين المحلي |
| 22 | Offline Status | `OfflineStatusPage` — `/offline` | منفذ ومطابق لقرار Offline-First |
| 23 | Search | بحث محلي داخل `HomePage`؛ `SearchPage` مرجع | منفذ جزئياً؛ التصفية المحلية متاحة في الشاشة الرئيسية |
| 24 | Notifications | `NotificationsPage` — `/notifications` | مرجع بصري؛ إعداد التذكيرات المحلي منفذ، والمركز الكامل لاحق |
| 25 | My Tickets | `MyTicketsPage` | منفذ وظيفياً مع SQLite |

## المكونات المشتركة

نفذت المكونات التالية في `lib/shared/widgets/design_system.dart`:

- `DesignHeader`
- `DesignSectionTitle`
- `DesignCard`
- `StatusPill`
- `FakeQrCode`
- `DesignBottomNav`
- `MetricTile`
- `PageScaffold`

## حدود المرحلة

الصفحات الجديدة تغطي التصميم البصري والتنقل والحالات الأساسية، وأضيفت خدمات الكاميرا وQR وOCR الفعلية مع اختبارات وحدة. يبقى اختبار العدسة الفعلية وإعداد ملفات منصات Android/iOS خطوة تشغيلية مستقلة. لا تعرض الواجهة وعداً بمزامنة سحابية، وتبقى SQLite مصدر الحقيقة في النسخة الحالية.
