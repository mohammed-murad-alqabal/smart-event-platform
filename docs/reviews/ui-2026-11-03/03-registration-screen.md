# مراجعة واجهة الشاشة 03 — التسجيل

## النطاق ومسار التنفيذ الفعلي

المرجع هو `design/ui/assets/screens/03-registration-screen.png`، والتنفيذ الفعلي هو `RegistrationPage` في `lib/features/design/presentation/pages/live_design_pages.dart:71-286`. المسار يبدأ من `AppRoutes.register` في `lib/app/app.dart:108-113`، ويُفتح من زر «إنشاء حساب جديد» في `LoginPage` (`lib/features/auth/presentation/pages/login_page.dart:244-250`). ليست هذه نسخة التصميم الساكنة في `design_reference_pages.dart`؛ النسخة الحية هي التي تستخدم Riverpod وFirebase.

## الفجوات البصرية

- **الهوية العلوية مختلفة جذريًا:** المرجع يعرض مساحة `#004C4C` كبيرة بحافة سفلية مقوّسة، شعار التقويم/QR، عنوان «إنشاء حساب جديد»، و`Smart Event Platform` مع خطين برتقاليين. التنفيذ يمرر `header: false` إلى `PageScaffold` (`live_design_pages.dart:143-146`)، فيظهر `AppBar` عاديًا بعنوان الصفحة، ثم أيقونة `person_add_alt_1` (`151-160`). لا يُستخدم أصل الشعار الموجود في `assets/branding/smart_event_logo.png`.
- **لا توجد بطاقة النموذج:** المرجع يضع النموذج داخل بطاقة بيضاء مستديرة مرتفعة فوق سطح فاتح، مع هوامش ومسافات رأسية مضبوطة. التنفيذ يضع `ListView` مباشرة على الصفحة (`148-150`)؛ لا `DesignCard` ولا حاوية بطاقة/ظل أو تداخل مع الرأس.
- **التسميات واتجاه الحقول:** المرجع يضع تسمية عربية مستقلة ومحاذاة إلى اليمين فوق كل حقل، بينما التنفيذ يستخدم `labelText` داخل `InputDecoration` (`163-212`). هذا يغير التسلسل البصري، ويجعل عبارة الهاتف «رقم الهاتف (اختياري)» مختلفة عن المرجع «رقم الهاتف». الأيقونات موجودة إجمالًا، لكن أيقونة تأكيد كلمة المرور `lock_reset_outlined` تختلف عن نمط القفل في المرجع.
- **اختيار نوع الحساب:** المرجع يعرض بطاقتين منفصلتين بأيقونة واختيار دائري وحدّ أخضر للحالة المحددة. التنفيذ يستخدم `SegmentedButton` نصيًا فقط (`235-244`) ولا يطابق شكل البطاقات أو الأيقونات أو توزيعها.
- **النصوص والأزرار:** المرجع يضع العنوان والهوية في الرأس والزر البرتقالي «إنشاء الحساب» في أسفل البطاقة. التنفيذ يضع «أنشئ حسابك عبر Firebase» داخل المحتوى (`153-160`) ويضيف زرًا برتقاليًا مع أيقونة، ثم زرًا خارجيًا «لدي حساب بالفعل» (`264-280`) غير ظاهر في المرجع. إفصاح Firebase مهم وصادق، لكن ينبغي إبقاؤه كنص ثانوي لا كعنوان بديل للهوية البصرية.
- **ما يطابق المرجع:** `AppColors.brand` (`#004C4C`) و`AppColors.accent` (`#E36414`) والخط `NotoSansArabic` متسقة مع الهوية (`lib/app/app_theme.dart:3-10,22-63`)، كما أن حقول كلمة المرور لها إظهار/إخفاء فعلي وزر الإنشاء له حالة تحميل.

## تتبع التفاعلات والسلوك المستمر

- `_save` (`live_design_pages.dart:101-139`) يمنع الإرسال عند فشل `FormState.validate`، يعطل النموذج أثناء الطلب، ويعرض الخطأ في `Semantics(liveRegion: true)` (`253-261`). لا توجد callback خاملة أو رسالة نجاح وهمية.
- التسجيل حقيقي: `RegistrationPage._save` يستدعي `AuthController.register`، الذي يستدعي `CloudAuthRepository.register` ثم يخزن ملف المستخدم في SQLite عبر `_cacheCloudUser` (`app_providers.dart:192-223,262-274`). `FirebaseAuthRepository.register` يستخدم `createUserWithEmailAndPassword`، ثم ينشئ/يقرأ `users/{uid}` في Firestore (`firebase_auth_repository.dart:47-80,96-123`). كلمة المرور لا تُحفظ في SQLite أو Firestore.
- اختيار «منظم» آمن حاليًا: الواجهة ترسل `AppRole.organizer`، لكن المستودع يحولها إلى `requestedRole: organizer` مع `role: participant` (`firebase_auth_repository.dart:55-59,105-120`). قواعد `firestore.rules:17-33` تمنع رفع الدور ذاتيًا، و`_save` يوجه بعد النجاح حسب `user.role` لا حسب الاختيار (`live_design_pages.dart:118-124`). لذلك لا ينبغي استبدال هذا المسار بمنح صلاحية من الواجهة. رسالة النجاح الخاصة بطلب المنظم متسقة مع التخزين الفعلي.
- التحقق من الاسم والبريد وكلمة المرور وتطابق التأكيد موجود (`live_design_pages.dart:163-230`; `lib/core/utils/input_validators.dart:5-17`). الهاتف بلا validator وموسوم اختياريًا؛ هذا صحيح فقط إذا كان عقد المنتج يسمح به. إذا كان المرجع هو مصدر الحقيقة والهاتف مطلوب، فهذه فجوة بيانات لا مجرد فرق تسمية.
- زر «لدي حساب بالفعل» ينفذ `Navigator.pop` فعليًا (`279-280`) ويعيد المستخدم إلى الدخول. مسار التسجيل نفسه غير محمي بالدور، كما ينبغي، ولا توجد فيه إجراءات مدير غير آمنة.

## الفجوات الوظيفية والإجراءات المطلوبة

1. **احتمال جلسة Firebase عالقة عند تعارض البريد المحلي:** `AuthController.register` ينشئ حساب Firebase وملفه أولًا، ثم قد يفشل `_cacheCloudUser` إذا وجد SQLite مستخدمًا قديمًا ببريد مختلف (`app_providers.dart:262-271`). عندها يرى المستخدم خطأ رغم إنشاء الهوية السحابية، وقد تفشل المحاولة التالية برسالة «البريد مستخدم» مع بقاء حالة جلسة غير مكتملة. الإجراء الأدنى: فحص تعارض البريد المحلي قبل إنشاء Firebase، أو تنفيذ مسار استرداد واضح يغلق الجلسة السحابية عند فشل التخزين المحلي دون حذف الهوية أو دمج الحسابين تلقائيًا، مع توجيه المستخدم لاستخدام بريد آخر/إزالة التعارض.
2. **إنشاء Firebase يسبق إنشاء ملف Firestore دون استرداد كامل:** إذا نجح `createUserWithEmailAndPassword` وفشل `_loadProfileOnce` بسبب الشبكة أو قواعد Firestore (`firebase_auth_repository.dart:63-75,96-123`)، تبقى الهوية السحابية موجودة ويُزال `_pendingRegistrations` في `finally` (`76-80`). إعادة المحاولة قد تفقد الاسم وطلب المنظم، أو تعرض خطأً بلا إجراء إصلاح. الإجراء: جعل إنشاء `users/{uid}` idempotent وقابلًا لإعادة المحاولة مع حالة «إعادة المحاولة»، والاحتفاظ ببيانات التسجيل غير الحساسة اللازمة للاسم/الهاتف/الطلب حتى يكتمل الملف؛ لا تعرض نجاحًا ولا ترفع الدور إذا فشل الملف.
3. **اتساق الهاتف مع المرجع يحتاج قرارًا صريحًا:** `phone` اختياري في الواجهة ويمر بلا تحقق (`live_design_pages.dart:185-192`)، بينما المرجع يسميه «رقم الهاتف» بلا إشارة اختيارية. إذا كان إلزاميًا، أضف validator وتحققًا من صيغة/طول متوافق مع المنتج، مع إبقاء التخزين في ملف Firebase وSQLite؛ وإذا كان اختياريًا، غيّر مرجع النص/التصميم أو أضف «(اختياري)» إليه بدل رفض قيم صحيحة.
4. **إعادة بناء الواجهة دون كسر المسار الآمن:** عند تطبيق المرجع، انقل إفصاح Firebase إلى موضع ثانوي واضح، وحافظ على `user.role` كمرجع التوجيه، وعلى `requestedRole` كطلب غير نافذ، وعلى تعطيل الإرسال أثناء `saving`. لا تستخدم نجاحًا محليًا وهميًا أو SQLite كبديل لمصادقة Firebase.

## إجراءات تنفيذ بصرية دنيا

- استبدال `header: false` في `RegistrationPage` بهيدر تسجيل خاص أو توسيع `DesignHeader` (`lib/shared/widgets/design_system.dart:5-70`) ليستخدم `Image.asset('assets/branding/smart_event_logo.png')`، العنوان، العنوان الفرعي، والانحناء السفلي الموجود في المرجع.
- تغليف `Form` ببطاقة بيضاء مستديرة (`DesignCard` أو `Card`) مع هوامش/مسافات متجاوبة، ثم فصل كل label عن `TextFormField` ومحاذاته `AlignmentDirectional.centerEnd`؛ أبقِ `InputDecoration` للـhint/الأيقونات فقط.
- استبدال `SegmentedButton` ببطاقتي اختيار قابلتين للمس مع `Semantics`/`Radio` وأيقونتي المنظم والمشارك، مع إبقاء الحالة `role` وحصر الخيارات في participant/organizer.
- مطابقة ترتيب ومسافات الحقول والزر البرتقالي مع المرجع، وقرار موثق بشأن إبقاء زر «لدي حساب بالفعل» أسفل البطاقة. لا تُضمّن إطار الهاتف أو شريط الحالة من صورة المرجع داخل التطبيق.

## حدود التحقق

لم يُشغّل التطبيق أو يُبنَ أو يُفتح في متصفح/محاكي، التزامًا بنطاق التدقيق. لذلك لا يمكن تأكيد تسجيل Firebase حيًا، اتصال الشبكة، تطبيق قواعد Firestore في بيئة الإنتاج، أو القياسات الدقيقة على أجهزة iOS/Android. سلامة المسار والأخطاء أعلاه مستنتجة من المصدر والقواعد. يلزم تحقق جهاز فعلي لاحقًا من RTL، ارتفاع لوحة المفاتيح والتمرير، قص العناوين العربية، حجم مناطق اللمس، واستمرار SnackBar بعد الانتقال؛ كما يلزم اختبار حي لفشل الشبكة/Firestore وتعارض SQLite قبل اعتماد معالجة الاسترداد.

## الملفات ذات الصلة

- `lib/app/app.dart`
- `lib/app/router/app_routes.dart`
- `lib/features/design/presentation/pages/live_design_pages.dart`
- `lib/features/auth/presentation/pages/login_page.dart`
- `lib/shared/widgets/design_system.dart`
- `lib/app/app_theme.dart`
- `lib/app/app_providers.dart`
- `lib/features/auth/domain/repositories/cloud_auth_repository.dart`
- `lib/features/auth/data/repositories/firebase_auth_repository.dart`
- `lib/features/auth/data/repositories/auth_repository_impl.dart`
- `lib/core/utils/input_validators.dart`
- `firestore.rules`
- `pubspec.yaml`
- `assets/branding/smart_event_logo.png`
- `design/ui/assets/screens/03-registration-screen.png`
