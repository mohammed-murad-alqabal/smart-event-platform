# تدقيق واجهة شاشة «تذاكري» — 2026-11-03

## النطاق والحكم

تمت مقارنة `design/ui/assets/screens/25-my-tickets.png` مع التنفيذ الحقيقي `MyTicketsPage`. الشاشة الحالية تعمل كعرض بيانات محلي، لكنها ليست مطابقة لبنية المرجع: المرجع يعرض تذاكر نشطة بتصميم قصاصة، ثم «فعاليات سابقة»، مع رأس teal مخصص وشريط تنقل سفلي؛ التنفيذ يعرض قائمة بطاقات Material عامة داخل `AppBar` ولا يميز الأقسام. لا توجد حاجة إلى Firebase/مزامنة وهمية: مصدر العرض هو SQLite المحلي عبر Riverpod، وQR مبني من `qrNonce` محفوظ فعلياً.

## الفجوات البصرية

- **الرأس والهوية:** `lib/features/tickets/presentation/pages/my_tickets_page.dart:16-17` يستخدم `AppBar(title: ...)`. وبسبب `AppTheme.appBarTheme.centerTitle: false` في `lib/app/app_theme.dart:27-31` لا يظهر عنوان «تذاكري» في منتصف مساحة teal مع الخطين البرتقاليين كما في المرجع. لا توجد مساحة الرأس/المنحنى الخاصة بالتصميم.
- **الخلفية والبنية العامة:** المرجع يضع محتوى أبيض كبيراً فوق خلفية teal ويترك شريطاً سفلياً teal؛ التنفيذ يستخدم `scaffoldBackgroundColor: AppColors.surface` (`#F7F9F9`) وبطاقة قائمة عادية، من دون الحاوية البيضاء المتصلة أو تقسيم الصفحة.
- **بطاقات التذاكر:** `_TicketCard` (`my_tickets_page.dart:64-200`) يبدأ بـ `CircleAvatar` وأيقونة فعالية، ثم `ListTile` للمشارك/الموعد وQR في الأسفل. المرجع يضع QR داخل عمود جانبي teal في البطاقة البارزة، عنوان الفعالية والتاريخ/الوقت والموقع في الجهة الأخرى، وفواصل مقصوصة/نصف دائرية. لا توجد تسمية «رمز الدخول الرقمي»، ولا badge للحالة، ولا ترتيب/أحجام البطاقة البارزة ثم البطاقات المصغرة.
- **النشطة والسابقة:** المرجع يفصل التذاكر النشطة عن «فعاليات سابقة» ويجعل السابقة باهتة مع «منتهية» وأيقونة تقويم. التنفيذ يمرر كل `tickets` في قائمة واحدة (`my_tickets_page.dart:33-58`) ويعرض الحالات داخل نص أسفل البطاقة فقط (`:143-147`)، بلا عنوان قسم أو معالجة لونية/تخطيطية للسابقة.
- **التاريخ والطباعة العربية:** `_eventDate` (`:209-210`) يطبع `day/month/year • HH:mm` بأرقام/فاصل لاتيني، بينما المرجع يستخدم صياغة عربية مثل «25 مايو 2026 — 9:00 ص». الخط `NotoSansArabic` موجود في الثيم و`pubspec.yaml`، لكن أوزان/أحجام ومحاذاة هذه البطاقة لا تعكس المرجع.
- **التنقل السفلي:** الشاشة لا تمرر `bottomNavigationBar`. المرجع يعرض «الرئيسية/التوصيات/جهات الاتصال/الملف» بأيقونات بيضاء والعنصر البرتقالي؛ `DesignBottomNav` موجود في `lib/shared/widgets/design_system.dart:195-233` لكنه غير مستخدم هنا. حالياً الوصول إلى التذاكر يكون من صف «تذاكري» في `_ProfileContent` (`home_page.dart:446-452`) أو من تفاصيل الفعالية.
- **التصدير:** زر `تصدير التذكرة PDF` (`my_tickets_page.dart:170-195`) إضافة عملية مفيدة لكنها ليست في المرجع، وتظهر بعد كل بطاقة. ملف PDF نفسه يطبع عناوين إنجليزية (`ticket_pdf_service.dart:26-39`) ولا يضمّن خط العربية؛ هذا يسبب عدم اتساق مع واجهة عربية حتى لو ظل التصدير المحلي صحيحاً.

## الفجوات الوظيفية والتفاعلية

- **تقسيم البيانات غير موجود:** `currentTicketsProvider` (`app_providers.dart:513-517`) يستدعي `LocalAppData.currentTickets`، الذي يجلب كل تسجيلات المستخدم مرتبة بـ`registrations.created_at DESC` (`local_app_data.dart:198-210`) من دون ربط/تصنيف حسب `Event.startsAt`/`endsAt` أو حالة الفعالية. لذلك لا يمكن إنتاج قسم «النشطة» و«السابقة» من الشاشة الحالية، وقد تظهر تذكرة ملغاة/منتهية ضمن نفس قائمة النشطة. يجب تصنيفاً محلياً حقيقياً يعتمد على `Event` وحالة `TicketModel.status`، لا على بيانات عرض مصطنعة، مع مراعاة أن `tickets.status` محصور في SQLite إلى `issued/used/expired/cancelled` (`database_schema.dart:99-106`).
- **خطأ التحميل بلا إعادة محاولة:** فرع الخطأ في `MyTicketsPage` (`:20-26`) يعرض `EmptyStateView` ثابتة من دون `ref.invalidate(currentTicketsProvider)`. عطل SQLite/التهيئة يبدو كأنه حالة فارغة ولا يملك المستخدم إجراء استرداد. استبداله بـ`ErrorView` مع إعادة المحاولة مع إبقاء رسالة عربية مختصرة.
- **فقدان خطأ ربط الفعالية:** `ticketEventProvider` قد يعيد `null`، وعندها يستخدم `_TicketCard` نصي «تذكرة محلية/بيانات الفعالية غير متاحة» (`:50-52`, `:91-99`) ويستمر كأنه بطاقة صالحة. اعرض حالة «تفاصيل الفعالية غير متاحة محلياً» بوضوح، ولا تسمح بزر تفاصيل فعالية إذا لم يوجد `event`؛ لا تعتبر هذا نجاحاً للتذكرة.
- **زر تفاصيل الفعالية حقيقي ومحمي:** `TextButton` في `my_tickets_page.dart:159-168` يفتح `AppRoutes.eventDetails` بمعرّف الفعالية، والمسار محمي بدور `AppRole.participant` في `app.dart:83-87`. لا توجد فجوة صلاحيات ظاهرة في هذا التفاعل؛ حافظ على الحارس عند إعادة بناء البطاقة.
- **التصدير حقيقي وليس callback خاملاً:** `ticketPdfServiceProvider` (`app_providers.dart:784-787`) يستدعي `TicketPdfService.export`، الذي ينشئ الملف في مجلد مستندات التطبيق (`ticket_pdf_service.dart:11-45`) مع معالجة `try/catch` ورسالة فشل في الصفحة (`my_tickets_page.dart:171-190`). الإجراء الأدنى هو إبقاء هذا السلوك المحلي، وتعريب محتوى PDF/تضمين خط العربية، وإضافة فتح/مشاركة فقط إذا نُفّذت بقدرة منصة فعلية؛ لا تعرض «تم الحفظ» قبل عودة `File` كما هو الآن.
- **QR والتحقق:** `QrImageView` يبني `smart-event://ticket?nonce=...` من nonce التذكرة (`my_tickets_page.dart:128-140`)، و`QrAttendanceService.checkIn` يبحث عن nonce في SQLite ويفحص حالة التذكرة والفعالية والجهة المنظمة قبل كتابة `attendance` (`qr_attendance_service.dart:63-153`). هذا مسار تحقق فعلي؛ لا تستبدله بصورة QR ثابتة أو نجاح زخرفي. عرض QR في التذكرة غير قابل للنقر، وهذا متسق مع كونه رمزاً للمسح عند الدخول.
- **التنقل السفلي عند إضافته:** لا يكفي وضع `DesignBottomNav` بصرياً؛ `HomePage` حالياً يغير `index` محلياً فقط (`home_page.dart:59-62`) و`DesignBottomNav` يقبل callback اختياري. عند إدخاله في شاشة التذاكر، اربط العناصر بمسارات/حالة مشارك حقيقية، وحدد العنصر المختار صراحة، وتجنب callback خامل أو تكرار صفحات فوق بعضها.

## إجراءات تنفيذ دنيا مقترحة

1. أنشئ نموذج عرض محلياً (أو عدّل provider) يعيد `{active, past}` بعد جلب التذكرة والفعالية من SQLite؛ صنّف النشطة حسب دورة الفعالية/`endsAt` وحالات التذكرة، ورتب النشطة زمنياً والسابقة تنازلياً. لا تنشئ سجلات أو مزامنة جديدة.
2. أعد بناء `MyTicketsPage` بهيكل رأس teal مخصص وعنوان مركزي وخطين accent، وحاوية محتوى RTL، ثم بطاقتين code-driven: بطاقة بارزة للتذكرة النشطة وبطاقات أصغر للتذاكر الأخرى، مع شكل القصاصة عبر Flutter layout/clipper لا عبر صورة شاشة بديلة.
3. أضف عنواني القسمين وحالات empty/error مستقلة. استخدم `ErrorView` وإعادة `ref.invalidate(...)` عند فشل القائمة أو بيانات الفعالية، واعرض fallback واضحاً غير قابل للتفاصيل عند فقدان فعالية.
4. أضف `DesignBottomNav` أو غلاف مشارك مشترك فقط مع routing فعلي إلى `HomePage`/التوصيات/جهات الاتصال/الملف؛ لا تغيّر حارس `AppRoutes.myTicket` في `app.dart:93-94`.
5. وحّد formatter عربي للتاريخ/الوقت والحالات (`issued`, `used`, `expired`, `cancelled`) وألوان المرجع، مع إبقاء `NotoSansArabic`. عرّب PDF في `TicketPdfService` وأضف font embedding قبل ادعاء دعم العربية في الملف.
6. أبقِ زر التفاصيل والتصدير، لكن صممهما داخل البطاقة بما لا يطمس تكوين المرجع. التصدير يجب أن يظل ملفاً محلياً قابلاً للفشل برسالة واضحة؛ مشاركة/طباعة الجهاز خطوة لاحقة مرتبطة بقدرة Android وليست نجاحاً افتراضياً.

## حدود التحقق

لم يتم تشغيل تثبيت أو build أو متصفح أو جهاز. لذلك لم أتحقق جهازياً من حجم الخط الفعلي، قصّ البطاقة على مقاسات Android/iOS، صلاحيات مجلد المستندات، فتح ملف PDF/مشاركته، أو مسح QR بالكاميرا. هذه حدود تحقق جهازية وليست فجوات مؤكدة في مسار SQLite. الفجوات المؤكدة أعلاه مستنتجة من المصدر: غياب التقسيم والرأس/الشريط، عدم وجود retry لقائمة التذاكر، fallback الصامت للفعالية المفقودة، وتوطين PDF غير المكتمل.

## الملفات ذات الصلة التي تمت مراجعتها

- `lib/features/tickets/presentation/pages/my_tickets_page.dart`
- `lib/features/tickets/data/models/ticket_model.dart`
- `lib/features/tickets/data/repositories/ticket_repository_impl.dart`
- `lib/features/tickets/data/services/ticket_pdf_service.dart`
- `lib/app/app.dart`
- `lib/app/app_providers.dart`
- `lib/app/local_app_data.dart`
- `lib/app/app_theme.dart`
- `lib/app/router/app_routes.dart`
- `lib/shared/widgets/design_system.dart`
- `lib/shared/widgets/ui_components.dart`
- `lib/shared/widgets/state_views.dart`
- `lib/features/events/presentation/pages/home_page.dart`
- `lib/features/events/presentation/pages/event_details_page.dart`
- `lib/features/attendance/data/services/qr_attendance_service.dart`
- `lib/core/database/database_schema.dart`
