# إعداد Firebase Authentication وCloud Firestore

> يصف هذا الدليل الإعداد الفعلي في المستودع ومشروع Firebase، وليس خطوات مقترحة فقط. آخر تحديث: 2 نوفمبر 2026.

## حالة إعداد Firebase

| العنصر | الحالة |
|---|---|
| اسم المشروع | Smart Event Platform |
| Project ID | `smart-event-platform-63433` |
| الخطة | Spark المجانية؛ لم تتم ترقية الفوترة |
| Android Application ID | `com.smarteventplatform.app` |
| iOS Bundle ID | `com.smarteventplatform.app` |
| طريقة الدخول | Email/Password مفعّلة؛ Email link غير مفعّل |
| Cloud Firestore | قاعدة `(default)` في `me-central2` — الدمام |
| وضع القواعد | Production؛ القواعد الخاصة بملف المستخدم منشورة، وباقي المسارات مرفوضة |
| Analytics وGemini والنسخ الاحتياطي المجدول | غير مفعّلة |

الموقع الإقليمي دائم ولا يمكن تغييره بعد إنشاء القاعدة. بقيت الإعدادات على Spark؛ لم تُفعّل النسخ الاحتياطية المجدولة لأنها تتطلب Blaze pay-as-you-go.

## تدفق الدخول والتسجيل في التطبيق

تستخدم شاشة `LoginPage` الآن Firebase Authentication لإنشاء الحساب وتسجيل الدخول وإرسال رابط إعادة تعيين كلمة المرور. لا تحفظ كلمة المرور أو تجزئتها في SQLite أو Firestore. يستمع التطبيق إلى حالة Firebase لاستعادة جلسة الحساب، بينما يبقى خيار «الدخول كزائر» محلياً في `flutter_secure_storage`.

عند التسجيل أو أول دخول، يُقرأ ملف `users/{Firebase UID}` أو يُنشأ إن لم يوجد. يحتوي الملف على الاسم والبريد والهاتف والدور وتواريخ الإنشاء والتحديث. كل تسجيل عام يبدأ بدور `participant`. إذا اختار المستخدم «منظم» في واجهة التسجيل، يحفظ التطبيق `requestedRole: organizer` كطلب فقط؛ لا يحصل المستخدم على صلاحية منظم أو مدير ذاتياً. يلزم اعتماد الدور لاحقاً عبر بيئة خادمية موثوقة قبل تفعيله.

مصدر بيانات الفعاليات والتسجيلات والتذاكر والحضور وجهات الاتصال ما يزال SQLite على الجهاز. التكامل الحالي يربط الهوية وملف الحساب فقط؛ لا توجد مزامنة سحابية لمحتوى الفعاليات بعد. حسابات SQLite القديمة لا تتحول تلقائياً إلى Firebase، وقد يلزم استخدام بريد جديد إذا تعارض بريد حساب قديم محفوظ محلياً على الجهاز.

## الملفات التي أضيفت أو تغيرت

- `lib/firebase_options.dart`: خيارات المنصتين التي ولّدها FlutterFire CLI للمشروع.
- `android/app/google-services.json` وملفات Gradle: ربط Android بخدمات Google/Firebase.
- `lib/main.dart`: تهيئة Firebase قبل تشغيل التطبيق.
- `lib/features/auth/domain/repositories/cloud_auth_repository.dart`: عقد المصادقة السحابية.
- `lib/features/auth/data/repositories/firebase_auth_repository.dart`: تنفيذ Firebase Auth وقراءة/إنشاء ملف Firestore.
- `lib/app/app_providers.dart`: مستودع Firebase وحالة الجلسة ومتحكم الدخول/التسجيل والخروج.
- `lib/features/auth/presentation/pages/login_page.dart`: دخول Firebase، إعادة تعيين كلمة المرور، ودخول زائر محلي.
- `lib/features/design/presentation/pages/live_design_pages.dart`: التسجيل وطلب دور المنظم.
- `firestore.rules`, `firestore.indexes.json`, `firebase.json`: قواعد Firestore وفهارسه وإعداد النشر مع الحفاظ على إعداد FlutterFire.
- `test/app/auth_controller_test.dart`: اختبارات المتحكم باستخدام مستودع تجريبي دون الاتصال بحساب حقيقي.

لا يضع التطبيق مفتاح Firebase Admin أو بيانات خدمة خادمية في Flutter. إعدادات Firebase الخاصة بالعميل داخل `firebase_options.dart` و`google-services.json` مخصصة للتطبيق، ويجب أن تظل الحماية معتمدة على Authentication وSecurity Rules.

## قواعد الأمان المنشورة

تسمح `firestore.rules` للمستخدم المسجل بقراءة ملفه `users/{uid}` فقط وإنشاء ملفه بدور `participant`. تمنع استعراض مجموعة المستخدمين، وحذف الملفات، وتغيير البريد أو الدور أو UID، كما تمنع القراءة والكتابة في جميع المجموعات الأخرى. يسمح التحديث — إن أضيفت واجهة تحرير لاحقاً — بالاسم والهاتف ووقت التحديث فقط. يظل إسناد دور المنظم أو المدير مهمة خادمية موثوقة؛ لا تعتمد الحماية على إخفاء الشاشات في Flutter.

نُشرت القواعد إلى المشروع باستخدام Firebase CLI، ويمكن إعادة نشرها من جذر المستودع بالأمر:

```bash
firebase deploy --only firestore:rules --project smart-event-platform-63433
```

لتعديل التطبيقات المسجلة أو إعادة توليد الخيارات، استخدم Firebase CLI وFlutterFire CLI مع المشروع الصحيح، ثم راجع الفرق قبل الحفظ كي لا تُحذف إعدادات Firestore من `firebase.json`:

```bash
firebase login
dart pub global activate flutterfire_cli
flutterfire configure --project=smart-event-platform-63433 --platforms=android,ios
```

## التحقق والبناء

اجتاز `flutter analyze`، واجتازت مجموعة `flutter test` كاملة — 60 اختباراً. شملت الاختبارات تدفق المتحكم والضيف وعدم تخزين كلمة المرور، باستخدام مستودع سحابي وهمي؛ لم يُنشأ حساب مستخدم اختباري في المشروع الحقيقي.

أدوات Android SDK غير موجودة في بيئة التطوير الحالية، لذلك لم يُبنَ APK أو AAB. يتطلب بناء Android تثبيت Android SDK وتهيئة `flutter doctor`، ثم يمكن تشغيل:

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
# للنشر: إعداد مفتاح توقيع آمن ثم flutter build appbundle --release
```

يتطلب بناء iOS جهاز macOS مع Xcode وشهادات/ملفات توقيع Apple؛ لا يمكن إنتاج IPA من بيئة Linux الحالية. اختُبرت قواعد الأمان عبر Firestore Emulator محلياً (المالك مسموح، ومحاولات الوصول المتقاطع ورفع الدور والكتابة في مجموعات أخرى مرفوضة). لم يُختبر تسجيل حساب حي أو التطبيق على جهاز؛ ومزامنة بيانات الفعاليات لم تنفذ.

## مراجع Firebase الرسمية

[إعداد Firebase لتطبيق Flutter](https://firebase.google.com/docs/flutter/setup) · [مصادقة البريد وكلمة المرور](https://firebase.google.com/docs/auth/flutter/password-auth) · [حالة جلسة المصادقة](https://firebase.google.com/docs/auth/flutter/start) · [قواعد أمان Firestore](https://firebase.google.com/docs/firestore/security/get-started) · [مواقع Firestore](https://firebase.google.com/docs/firestore/locations)
