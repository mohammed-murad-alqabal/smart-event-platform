# مراجعة واجهة الشاشة 07 — قائمة الجلسات

## النطاق ومسار التنفيذ الفعلي

المرجع هو شاشة «جلسات المؤتمر». مسارها الفعلي يبدأ من `SmartEventApp` في `lib/app/app.dart`: المسار `AppRoutes.sessions` ينشئ `SessionsPage(eventId: settings.arguments! as String)` داخل `_guarded` للمشاركين فقط (`app.dart:88-92`). نقطة الدخول الحالية هي زر «عرض البرنامج والجلسات» في `EventDetailsPage` (`lib/features/events/presentation/pages/event_details_page.dart:148-155`) ويمرر `event.id` بصورة صحيحة. التنفيذ الأساسي للشاشة هو `lib/features/program/presentation/pages/sessions_page.dart:9-157`، وليس صفحة التصميم/المرجع.

`SessionsPage` يقرأ `sessionsProvider(eventId)`؛ المزود يستدعي `LocalAppData.listSessions` ثم `SessionRepositoryImpl.listByEvent`، أي قراءة SQLite محلية مرتبة حسب `starts_at` (`lib/app/app_providers.dart:486-492`; `lib/app/local_app_data.dart:134-135`; `lib/features/program/data/repositories/session_repository_impl.dart:18-27`). لذلك لا توجد هنا بيانات جلسات وهمية أو نجاح سحابي مزعوم. هوية المستخدم نفسها تأتي من Firebase أو جلسة ضيف محلية عبر `currentUserProvider`، مع بقاء التخزين Offline-First (`lib/app/app_providers.dart:147-168`).

## ما يطابق المرجع وما لا يطابقه بصريًا

- **الهوية والخط:** الأخضر الداكن `AppColors.brand` (`#004C4C`) والبرتقالي `AppColors.accent` (`#E36414`) والخط `NotoSansArabic` موجودة ومطبقة على الثيم (`lib/app/app_theme.dart:3-10,22-31`; `pubspec.yaml:47-52`). هذا يحقق جزءًا من هوية المرجع، لكن لا يمكن تأكيد مطابقة البكسلات دون تشغيل فعلي.
- **الرأس والتنقل:** المرجع يعرض شريطًا أخضر بعنوان مركزي «جلسات المؤتمر» وسهم رجوع على اليمين. التنفيذ يستخدم `AppBar(title: const Text('برنامج الفعالية'))` (`sessions_page.dart:14-15`)؛ العنوان مختلف وغير متمركز صراحة، ولا يوجد شريط التنقل السفلي الذي يبرز «الجدول» ويضم «الرئيسية/المحفوظات/حسابي» في المرجع. زر الرجوع الافتراضي الناتج عن `pushNamed` موجود غالبًا، لكنه ليس معالجة تصميمية مضمونة للمرجع.
- **المرشحات:** المرجع يحتوي أزرار «الكل»، «محاضرات»، «ورش عمل»، «مناقشات»، مع «الكل» مفعّل. لا يوجد أي صف مرشحات أو حالة تصنيف في `SessionsPage`. كما أن `Session` لا يملك حقل نوع/تصنيف (`lib/features/program/domain/entities/session.dart:1-23`)، لذلك إضافة أزرار شكلية فقط ستنتج controls غير فعالة.
- **بطاقة الجلسة:** المرجع يعرض رقم الجلسة في شارة، عنوانًا بارزًا، اسم المتحدث وصورته، الوقت مع أيقونة، القاعة مع أيقونة، وزر «حفظ» برتقالي بإطار. التنفيذ يبني `Card` عامة مع `CircleAvatar` يعرض وقت البداية فقط، ثم العنوان والوصف وزر حفظ أيقونة في صف واحد (`sessions_page.dart:39-106`). لا يعرض `speakerId` أو `roomId` رغم أن الكيان يدعمهما (`session.dart:5-6`) وتوجد كيانات `Room` و`Speaker`؛ كما لا يعرض وقت النهاية ولا القاعة. لا يوجد مصدر صور متحدثين في النماذج الحالية، لذا ينبغي عدم اختلاق صور: يعرض الاسم مع أحرف أولية/أيقونة دلالية ما لم يضاف أصل صورة حقيقي.
- **التنسيق والمسافات:** المرجع يضع بطاقات بيضاء كبيرة متباعدة، محاذاة RTL، وشارات رقمية وحدودًا برتقالية للبطاقة المحددة. التنفيذ يستخدم `ListView.separated` بحشو 16 وفاصل 10 (`sessions_page.dart:30-34`) و`CardTheme` بحواف 18 دون حد/ظل مرجعي واضح (`lib/app/app_theme.dart:49-54`). وصف الجلسة إضافي وموقعه مختلف عن التسلسل البصري المرجعي.
- **عناصر إضافية غير موجودة في المرجع:** التنفيذ يضع حالة التقييم/زر التقييم داخل كل بطاقة (`sessions_page.dart:108-148`). منطقها حقيقي ومفيد وظيفيًا، لكنه يزحم شاشة القائمة ولا يظهر في المرجع؛ الأفضل نقله إلى تفاصيل الجلسة أو جعله صفًا ثانويًا بعد تحقيق تطابق القائمة.

## تتبع التفاعلات والحالة المستمرة

- **فتح الشاشة والامتيازات:** `_RoleGuard` يسمح للمشارك فقط، ويعيد رسالة وصول عند غياب الجلسة أو الدور (`lib/app/app.dart:242-273`). لا يوجد في الشاشة إجراء إداري غير محمي؛ إدارة الجلسات منفصلة في `OrganizerSessionsPage` والمسار محمي بدور المنظم (`app.dart:135-142`; `lib/features/organizer/presentation/pages/organizer_sessions_page.dart:8-23`).
- **زر الحفظ:** `SavedSessionController.toggle` يتحقق من المستخدم، يفحص SQLite، ثم ينشئ/يحذف السجل عبر `LocalAppData.saveSessionForUser` أو `removeSavedSessionForUser` (`lib/app/app_providers.dart:602-633`; `lib/app/local_app_data.dart:406-449`). المستودع يفرض مفتاحًا فريدًا للمستخدم/الجلسة (`lib/core/database/database_schema.dart:121-130`). الإنشاء والحذف يضيفان عمليات `saved_session` إلى طابور المزامنة، بينما `SyncManager` افتراضيًا محلي فقط والمحول البعيد معطل (`lib/core/sync/sync_manager.dart:14-22,30-58`). هذا سلوك صادق ولا ينبغي تسميته مزامنة مكتملة.
- **فجوة تغذية راجعة الحفظ:** `IconButton.onPressed` يستدعي `toggle()` دون `await` أو `try/catch` (`sessions_page.dart:67-101`). عند الفشل تتحول الحالة إلى أيقونة إعادة المحاولة، لكن لا تظهر رسالة سبب واضحة أو تأكيد «تم الحفظ محليًا». الإجراء المطلوب هو الاستماع لحالة `savedSessionControllerProvider` أو معالجة النتيجة وعرض `SnackBar` صادق، مع إبقاء زر إعادة المحاولة عند الخطأ؛ لا تعرض نجاحًا إذا فشل SQLite.
- **التقييم:** الزر معطل إلى أن يثبت `sessionRatingStatusProvider` حضورًا مرتبطًا بتذكرة المستخدم، ثم `RateSessionController.rate` يحفظ داخل معاملة SQLite ويتحقق من 1–5 ومن عدم التقييم السابق (`lib/app/local_app_data.dart:137-175,485-551`; `lib/app/app_providers.dart:667-688`). نافذة التقييم تعرض خطأ `SessionRatingFailure` فعليًا (`lib/features/ratings/presentation/pages/rate_session_dialog.dart:47-65`). لكن `rateSession` لا يضيف عملية إلى طابور المزامنة، بخلاف حفظ الجلسة (`local_app_data.dart:406-449,485-550`): يجب إما توضيح أن التقييم Device-only حاليًا أو إضافة مزامنة حقيقية ضمن عقد/محول قائم، دون ادعاء اكتمالها.
- **التنقل:** الانتقال من تفاصيل الفعالية حقيقي. لكن `settings.arguments! as String` في `app.dart:88-92` ينهار عند فتح route بلا وسيط أو بنوع خاطئ. الإجراء الأدنى هو تحقق آمن من الوسيط وإظهار حالة خطأ/عودة، بدل cast قسري. لا توجد في `SessionsPage` روابط لبطاقة الجلسة أو لشاشة تفاصيل جلسة، ولا يوجد route تفاصيل جلسة يمكن ربطه دون تصميم عقد جديد.

## الفجوات الوظيفية والإجراءات المطلوبة

1. **مرشحات المرجع مفقودة وظيفيًا:** أضف إلى `Session`/`SessionModel`/SQLite حقل تصنيف صريحًا (مثل `lecture`, `workshop`, `discussion`) مع ترحيل schema وتحديث محرر المنظم، ثم اجعل أزرار المرشح تغيّر قائمة `sessionsProvider` أو حالة محلية قابلة للاختبار. إلى أن توجد بيانات تصنيف حقيقية، لا تضف أزرارًا زخرفية أو تعتمد على تخمين من العنوان.
2. **المحفوظات ليست شاشة/تبويبًا حقيقيًا:** المرجع يوحي بتنقل إلى «المحفوظات»، بينما لا يوجد route أو صفحة مشارك تستعلم `SavedSessionRepository.listForUser`. أضف صفحة وقارئًا حقيقيًا من SQLite إن كان هذا التنقل ضمن النطاق، واربطها فقط بمسار موجود بعد إنشائه؛ لا تربط الزر بتوصيات أو شاشة فارغة وتدعي أنها محفوظات.
3. **بيانات البطاقات ناقصة:** في `SessionsPage` اجلب القاعة والمتحدث المرتبطين بـ`roomId`/`speakerId` عبر مستودعات حقيقية، واعرض الاسم/القاعة/الوقت من البيانات المحلية. أضف fallback صادقًا عند غياب الارتباط. لا تستبدل الصورة المفقودة بصور ثابتة من لقطة التصميم.
4. **تنفيذ هيكل المرجع دون كسر السلوك المحلي:** أعد بناء رأس الشاشة وصف المرشحات والبطاقة باستخدام `AppColors` و`NotoSansArabic` و`AlignmentDirectional`، واجعل زر الحفظ البرتقالي يستمر في استدعاء `SavedSessionController.toggle`. أضف الشريط السفلي فقط بعد تحديد مسارات حقيقية لكل عنصر، مع عدم تحويل «المزامنة» المحلية إلى ادعاء Firebase.
5. **تحسين الخطأ والتحميل:** بدّل رسالة الخطأ العامة في `sessions_page.dart:20-24` إلى `ErrorView`/إعادة محاولة مرتبطة بـ`ref.invalidate(sessionsProvider(eventId))`، وأظهر سبب فشل الحفظ/التقييم للمستخدم. يجب أن تبقى الحالات الفارغة («لا توجد جلسات») واضحة بعد تطبيق المرشح.
6. **تضييق النطاق البصري:** انقل تقييم الجلسة إلى تفاصيل الجلسة أو اجعله ثانويًا غير مزاحم، لأن المرجع يخصص البطاقة للمعلومات الأساسية والحفظ. لا تحذف شرط الحضور أو التحقق المحلي عند النقل.
7. **تقوية route arguments:** استبدل `settings.arguments! as String` بتحقق `settings.arguments is String && ...` مع صفحة خطأ عربية/عودة عند الفشل، مع إبقاء `_guarded` لحماية دور المشارك.

## حدود التحقق

لم يُشغّل التطبيق أو يُبنَ أو تُستخدم محاكاة جهاز/متصفح، التزامًا بالنطاق. لذلك لا يمكن تأكيد القياسات الدقيقة، قص النص العربي، اتجاه سهم الرجوع، سلوك RTL على iOS/Android، ارتفاع شريط التنقل، أو أداء الاستعلامات على جهاز فعلي. وجود الحفظ المحلي، التقييم المشروط بالحضور، طابور العمليات، وحماية الدور مستنتج مباشرة من المصدر؛ أما نجاح Firebase/المزامنة البعيدة وقواعدها الفعلية فيحتاج تحققًا منفصلًا ولا ينبغي افتراضه من هذه الشاشة.

## الملفات ذات الصلة

- `lib/app/app.dart`
- `lib/app/app_providers.dart`
- `lib/app/app_theme.dart`
- `lib/app/router/app_routes.dart`
- `lib/app/local_app_data.dart`
- `lib/features/program/presentation/pages/sessions_page.dart`
- `lib/features/program/domain/entities/session.dart`
- `lib/features/program/domain/entities/room.dart`
- `lib/features/program/domain/entities/speaker.dart`
- `lib/features/program/data/repositories/session_repository_impl.dart`
- `lib/features/program/data/repositories/saved_session_repository_impl.dart`
- `lib/features/ratings/presentation/pages/rate_session_dialog.dart`
- `lib/features/events/presentation/pages/event_details_page.dart`
- `lib/features/organizer/presentation/pages/organizer_sessions_page.dart`
- `lib/shared/widgets/ui_components.dart`
- `lib/core/database/database_schema.dart`
- `lib/core/sync/sync_manager.dart`
- `pubspec.yaml`
