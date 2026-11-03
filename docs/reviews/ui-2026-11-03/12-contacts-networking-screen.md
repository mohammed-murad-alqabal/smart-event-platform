# تدقيق شاشة جهات الاتصال — 2026-11-03

## النطاق ومسار التنفيذ الفعلي

المرجع هو `design/ui/assets/screens/12-contacts-networking-screen.png`. المسار الفعلي من `lib/app/app.dart:124-125` يحمّل `ContactsPage` من `lib/features/design/presentation/pages/live_design_pages.dart`، مع حارس يسمح بدور `participant` فقط. وتظهر الشاشة من تبويب الرقم 2 داخل `HomePage` في `lib/features/events/presentation/pages/home_page.dart:24-63`. أما `design_reference_pages.dart:263-301` فهي صفحة تصميم ثابتة وغير مستوردة في نقطة الدخول؛ لا ينبغي تعديلها على أنها التنفيذ الحقيقي.

## خلاصة الحكم

هناك أساس محلي حقيقي قابل للاستخدام: `contactsProvider` يقرأ جهات الاتصال لمالك الجلسة، وعمليتا الحفظ والحذف تكتبان إلى SQLite مع تقييد `owner_id`. لكن الشاشة الفعلية لا تطابق المرجع وظيفياً أو بصرياً: لا توجد بطاقة QR/مشاركة البطاقة، ولا زر «تواصل» أو رسائل، وتبويب التنقل مختلف. لذلك لا يصح إعلان اكتمال شاشة الشبكات أو إضافة SnackBar نجاح شكلي مكان هذه الأفعال.

## الفروق البصرية

1. **الرأس:** المرجع يعرض رأساً أخضر داكناً بعنوان «جهات الاتصال»، العنوان الفرعي الإنجليزي، وأيقونة بحث مع شارة `8`. التنفيذ يستخدم `PageScaffold` و`DesignHeader` (`lib/shared/widgets/design_system.dart:274-302` و`:5-70`)؛ يعرض الشعار والعنوان فقط ولا يعرض أيقونة/شـارة البحث. البحث في التنفيذ حقل مستقل داخل المحتوى (`live_design_pages.dart:441-456`).
2. **بنية المحتوى:** المرجع يبدأ ببطاقة خضراء كبيرة لمشاركة البطاقة الرقمية مع QR، بينما التنفيذ يبدأ بحقل بحث ثم زر «إضافة من بطاقة عمل» (`live_design_pages.dart:439-474`). لا توجد بطاقة QR أو معاينة بطاقة هوية للمستخدم في هذا المسار.
3. **بطاقات الأشخاص:** المرجع يعرض بطاقة أفقية فيها صورة/أحرف، الاسم والجهة ووسم «محاضر»، وزر برتقالي «تواصل» أو «تم تبادل البطاقات». التنفيذ يستخدم `Card`/`ListTile` عاماً (`live_design_pages.dart:546-569`) بصورة `Icons.person` ثابتة، ويعرض الاسم والشركة والبريد والهاتف وزر حذف فقط؛ لا يوجد الدور، ولا حالة التبادل، ولا زر التواصل.
4. **التنقل السفلي:** المرجع يضع «جهات الاتصال» بجوار عناصر الإعدادات/الفعاليات/الرسائل. التنفيذ في `DesignBottomNav` (`lib/shared/widgets/design_system.dart:195-232`) يضع «الرئيسية/التوصيات/جهات الاتصال/الملف»، وتبديل التبويب في `HomePage:59-62` يغيّر حالة الصفحة محلياً. كما أن فتح `AppRoutes.contacts` مباشرة يعرض `PageScaffold` دون `bottomNavigationBar`، فيكون السلوك البصري مختلفاً عن فتحها من `HomePage`.
5. **الحاوية والمسافات:** المرجع لديه سطح أبيض كبير مستدير أسفل الرأس وقائمة بطاقات متباعدة مع مساحة مريحة. التنفيذ يضع `OfflineBanner` أعلى محتوى `HomePage` (`home_page.dart:30-55`) ثم حقل/زر وقائمة `ListView`؛ الشريط البرتقالي الخاص بالحالة غير موجود في المرجع ويزاحم بنية الشاشة عند المقارنة.
6. **الألوان والخط:** الألوان الأساسية متسقة جزئياً (`AppColors.brand = #004C4C` و`accent = #E36414` في `lib/app/app_theme.dart:3-10`)، و`NotoSansArabic` مضبوط كخط عام (`app_theme.dart:22-27`). لكن الاعتماد على Material `ListTile` وحقول Material الافتراضية لا يحقق أحجام/حدود/ظلال بطاقات المرجع. تعيين `locale: ar` موجود في `lib/app/app.dart:40-70`، لذا RTL والخط مدعومان من المصدر، ولا يمكن تأكيد القياسات النهائية دون جهاز/عرض فعلي.

## الفجوات الوظيفية

1. **بطاقة QR والمشاركة مفقودتان:** لا يوجد في `ContactsPage` أي `share` أو `QrImage`/مولّد QR أو زر مشاركة. `FakeQrCode` في `design_system.dart:174-192` مجرد أيقونة زخرفية وليس رمزاً قابلاً للمسح، ووجود `qr_flutter` في الاعتمادات لا يربطه بهذه الشاشة. لا توجد حالياً هوية بطاقة رقمية أو مسار مسح QR للمشارك. لا ينبغي إظهار «تمت المشاركة» دون مشاركة نظامية أو حفظ تبادل حقيقي.
2. **التواصل/الرسائل مفقود:** أزرار «تواصل» الموجودة في المرجع لا تمثل أي عنصر في `_ContactCard`؛ لا يوجد مسار رسائل للمشارك مرتبط بجهة الاتصال، ولا تخزين محلي لمحادثة. `AppRoutes.notifications` ليس بديلاً عن رسائل التواصل. يجب ألا يحوّل زر مستقبلي إلى SnackBar نجاح كاذب.
3. **حالة التبادل غير موجودة:** جدول `business_contacts` يسمح بـ`source` من ضمنه `qr` (`lib/core/database/database_schema.dart:146-160`)، لكن لا يوجد تدفق مشارك يكتب `source: 'qr'`. التدفق الحالي يكتب `ocr` أو `manual` فقط (`business_card_ocr_page.dart:107-117`).
4. **دعم OCR العربي محدود ومعلن:** `BusinessCardOcrPage` يصرّح أن OCR الحالي للنص اللاتيني فقط (`business_card_ocr_page.dart:201-240`)، مع مسار إدخال يدوي حقيقي. هذا يفسر فشل استخراج بطاقات عربية، لكنه يظل فجوة مقابل شاشة عربية؛ لا ينبغي تقديم OCR العربي كأنه يعمل قبل إضافة محرك/اختبار يدعم العربية.
5. **حدّ معالجة خطأ الإضافة:** في `_save`، قراءة `currentUserProvider.future` تقع قبل كتلة `try` (`business_card_ocr_page.dart:74-105`). إذا فشلت قراءة الجلسة/قاعدة البيانات فلن تُحوّل الحالة إلى `errorMessage` المحلي المتوقع. أما فشل `contacts.save` نفسه فمعالج في `:123-136`.
6. **لا توجد مشكلة صلاحيات ظاهرة في مسار الحذف:** `AppRoutes.contacts` مقيد بالمشارك (`app.dart:120-125`)، و`contactsProvider` يقرأ بمالك المستخدم (`app_providers.dart:292-298`)، والحذف يستخدم `id AND owner_id` (`business_contact_repository_impl.dart:27-31`). هذا سلوك آمن يجب الحفاظ عليه؛ لا حاجة لتصعيد إداري أو صلاحية منظّم لحذف بيانات مشارك.
7. **الاستمرارية الحالية محلية فقط (وليست فجوة مزامنة يجب اختلاقها):** `BusinessContactRepositoryImpl` و`LocalAppData` يكتبان إلى SQLite (`local_app_data.dart:61-115`). و`SyncManager` يستخدم `DisabledRemoteSyncAdapter` افتراضياً ويصرّح بأن المزامنة البعيدة غير مفعّلة (`lib/core/sync/sync_manager.dart:14-35`). لذلك يجب إبقاء أي QR/تبادل جديد محلياً إلى أن يضاف عقد مزامنة حقيقي ومصرّح به؛ لا ينبغي وصفه بأنه متزامن مع Firebase.

## إجراءات تنفيذية قليلة التدخل

1. **تثبيت مسار الشاشة المرجعي:** قرر أن `live_design_pages.dart:411` هو المصدر الوحيد للتنفيذ، ثم أعد تشكيل `ContactsPage` ليحتوي رأس المرجع وبطاقة البطاقة الرقمية وبطاقات جهات الاتصال الفعلية. لا تُصلح `design_reference_pages.dart` وحدها لأنها غير مستخدمة.
2. **إضافة بطاقة هوية محلية قابلة للمسح فقط عند اعتماد المتطلب:** أنشئ payload محدوداً وموقّعاً/قابلاً للتحقق من هوية Firebase الحالية، واعرضه عبر مولّد QR حقيقي. أضف ماسحاً خاصاً بتبادل جهات الاتصال للمشارك (ولا تعِد استخدام `QrScannerPage` المقيّد بالمنظّم والمخصص للحضور في `app.dart:153-165`). بعد موافقة المستخدم والتحقق من payload، احفظ `BusinessContactModel` محلياً مع `source: 'qr'` و`ownerId` للجلسة الحالية. لا تضع البريد/الهاتف في QR إلا بقرار خصوصية صريح.
3. **ربط «تواصل» بسلوك حقيقي أو عدم عرضه:** لا تضف رسالة نجاح تجميلية. إما إنشاء مسار رسائل مشارك كامل بكيانات/مستودع SQLite وحالات خطأ واضحة، أو استبدال الزر مؤقتاً بتفاصيل جهة الاتصال/إجراء هاتف أو بريد فعلي مع معالجة فشل قدرة الجهاز؛ لا تُنشئ route وهمياً باسم الرسائل.
4. **مواءمة التنقل دون كسر التطبيق:** إذا كان المرجع هو العقد المعتمد، حدّث `HomePage` و`DesignBottomNav` مع الحفاظ على route guard، أو اجعل `AppRoutes.contacts` يعرض shell التنقل نفسه بدلاً من نسخة `PageScaffold` المعزولة. لا تترك مسارين يعطيان تصميمين مختلفين للشاشة ذاتها.
5. **الحفاظ على سلوك Offline-First:** أبقِ القراءة `contactsProvider -> requireCurrentUser -> LocalAppData.contacts.listForOwner`، والحفظ/الحذف owner-scoped في SQLite. عند إضافة QR، أضف اختبارات repository وقيود owner/consent، ولا تستبدلها بقراءة Firebase أو نجاح مزامنة غير موجود.
6. **تحسين معالجة الفشل في OCR:** انقل جلب المستخدم في `_save` إلى كتلة `try` موحدة أو استخدم `requireCurrentUser` مع تحويل الخطأ إلى رسالة عربية قابلة لإعادة المحاولة؛ أبقِ تعطيل زر الحفظ أثناء `saving` كما هو (`business_card_ocr_page.dart:308-317`).
7. **تحسين التطابق البصري بعد تثبيت السلوك:** أضف حالات loading/empty/error داخل بنية البطاقات المرجعية، واضبط مسافات RTL وحجوم العنوان والبطاقة بعد معاينة على جهاز. لا تستبدل الواجهة بصورة مرجعية ثابتة.

## حدود التحقق

تمت مراجعة PNG والمصدر فقط. لم يتم تشغيل تثبيتات أو build أو browser أو جهاز فعلي، لذا لم يمكن التحقق من صلاحيات الكاميرا، OCR الفعلي، اتجاه النص على Android/iOS، قياسات الشاشة، مشاركة نظام التشغيل، أو أداء SQLite بعد إعادة فتح التطبيق. الفجوات المذكورة أعلاه مستندة إلى مسارات المصدر الفعلية وليست حكماً على سلوك جهاز لم يُشغّل.

## الملفات ذات الصلة

- `lib/app/app.dart`
- `lib/app/app_providers.dart`
- `lib/app/local_app_data.dart`
- `lib/app/app_theme.dart`
- `lib/app/router/app_routes.dart`
- `lib/features/events/presentation/pages/home_page.dart`
- `lib/features/design/presentation/pages/live_design_pages.dart`
- `lib/features/design/presentation/pages/design_reference_pages.dart` (مرجع ثابت غير مستخدم)
- `lib/features/contacts/presentation/pages/business_card_ocr_page.dart`
- `lib/features/contacts/data/models/business_contact_model.dart`
- `lib/features/contacts/data/repositories/business_contact_repository_impl.dart`
- `lib/core/database/database_schema.dart`
- `lib/core/sync/sync_manager.dart`
- `lib/shared/widgets/design_system.dart`
- `design/ui/assets/screens/12-contacts-networking-screen.png`
