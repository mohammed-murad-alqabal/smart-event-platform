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
| FCM | استقبال العميل مهيأ باختيار المستخدم؛ لم يُنشر مرسل خادمي، وإعداد APNs يحتاج إكمالاً في Apple/Xcode |

الموقع الإقليمي دائم ولا يمكن تغييره بعد إنشاء القاعدة. بقيت الإعدادات على Spark؛ لم تُفعّل النسخ الاحتياطية المجدولة لأنها تتطلب Blaze pay-as-you-go.

## تدفق الدخول والتسجيل في التطبيق

تعرض `RoleSelectionPage` مسارات المشارك والمنظم والمدير والزائر بعد شاشة البدء. يفتح كل دور `LoginPage` مخصصة؛ تستخدم صفحة الحساب Firebase Authentication لتسجيل الدخول وإرسال رابط إعادة تعيين كلمة المرور، ولا تحفظ كلمة المرور أو تجزئتها في SQLite أو Firestore. يُتحقق من تطابق الدور المختار مع دور الحساب قبل فتح الواجهة، بينما ينشئ دخول الزائر جلسة محلية دون كلمة مرور.

عند التسجيل أو أول دخول، يُقرأ ملف `users/{Firebase UID}` أو يُنشأ إن لم يوجد. يحتوي الملف على الاسم والبريد والهاتف والدور وتواريخ الإنشاء والتحديث. كل تسجيل عام يبدأ بدور `participant`، ولا يوجد خيار عام يمنح صلاحية المنظم أو المدير ذاتياً. يمنح المدير هذه الأدوار عبر واجهة إدارة المستخدمين ومسار خادمي موثوق.

تتضمن الشيفرة الحالية callable functions لإدارة الحسابات: `createManagedUser` لإنشاء مشارك أو منظم أو مدير بواسطة المدير، و`setUserRole` لتعديل الدور، و`deleteManagedUser` لتعطيل الحساب. تؤخذ صلاحية التطبيق من Firebase custom claim بعد تحديث ID token، ويُرفض الدور إذا خالف claim موثوقاً. إنشاء أول مدير يتطلب `ADMIN_BOOTSTRAP_SECRET` من Secret Manager؛ لا يتيح التسجيل الذاتي منح دور المدير. هذه المسارات غير جاهزة للإنتاج حتى تُضبط الأسرار وتُنشر Cloud Functions، وهي معلقة حالياً على خطة Blaze.

لتهيئة أول مدير بعد اعتماد الفوترة: سجّل حساب Firebase عاديّاً أولاً، واضبط سراً عشوائياً لا يقل عن 32 بايت عبر `firebase functions:secrets:set ADMIN_BOOTSTRAP_SECRET --project smart-event-platform-63433` (يدخل المسؤول القيمة في المطالبة التفاعلية، ولا تُحفظ في المستودع). اضبط `QR_SIGNING_SECRET` بالطريقة نفسها قبل نشر جميع الوظائف. بعد النشر يختار المستخدم «دخول المدير»، ويسجّل الحساب ثم يختار «إعداد المدير الأول» ويدخل الرمز؛ يسمح الخادم بذلك مرة واحدة فقط. بعدها ينشئ المدير حسابات المنظمين والمديرين من لوحة المستخدمين.

### اختبار تهيئة المدير محلياً دون Blaze

يستخدم اختبار التطوير Firebase Emulators مع ملف `functions/.secret.local` المحلي، وهو مستثنى من Git. القيم داخله تجريبية ولا تصلح للإنتاج. شغّل الخدمات محلياً:

```bash
JAVA_HOME="$HOME/.local/jdk21/usr/lib/jvm/java-21-openjdk-amd64" \
  firebase emulators:start --only auth,firestore,functions,storage \
  --project smart-event-platform-63433
```

ويمكن فحص إعداد المدير وإنشاء حساب منظم end-to-end في تشغيل معزول ينتهي تلقائياً:

```bash
JAVA_HOME="$HOME/.local/jdk21/usr/lib/jvm/java-21-openjdk-amd64" \
  firebase emulators:exec --only auth,firestore,functions,storage \
  --project smart-event-platform-63433 \
  "node functions/test/admin-bootstrap-emulator-smoke.js"
```

لبناء APK تطوير موجّه للمحاكيات، استخدم في نافذة طرفية ثانية:

```bash
flutter build apk --debug --no-pub \
  --dart-define=use_firebase_emulators=true \
  --dart-define=firebase_emulator_host=127.0.0.1
```

على جهاز Android فعلي، مرّر منافذ المحاكيات إلى الجهاز قبل تشغيل APK:

```bash
adb reverse tcp:9099 tcp:9099
adb reverse tcp:8080 tcp:8080
adb reverse tcp:5001 tcp:5001
adb reverse tcp:9199 tcp:9199
```

أنشئ حساباً من شاشة التسجيل العادية، ثم اختر «دخول المدير» وسجّل الدخول قبل اختيار «إعداد المدير الأول». في APK المحاكيات لا يظهر طلب رمز التهيئة؛ يسمح Functions Emulator بقيمة فارغة فقط عندما تكون بيئة التشغيل محلية (`FUNCTIONS_EMULATOR=true`)، مع بقاء تسجيل الدخول والتحقق من أن هذه أول تهيئة. لا ينطبق هذا الاستثناء على الإنتاج، حيث يبقى `ADMIN_BOOTSTRAP_SECRET` إلزامياً من Secret Manager. تظل البيانات محلية للمحاكيات؛ لا تنفّذ `firebase deploy` لهذا الاختبار. خيار المحاكيات يُرفض في بناء Release.

مصدر بيانات الفعاليات والتسجيلات والتذاكر والحضور وجهات الاتصال ما يزال SQLite على الجهاز. التكامل الحالي يربط الهوية وملف الحساب فقط؛ لا توجد مزامنة سحابية لمحتوى الفعاليات بعد. حسابات SQLite القديمة لا تتحول تلقائياً إلى Firebase، وقد يلزم استخدام بريد جديد إذا تعارض بريد حساب قديم محفوظ محلياً على الجهاز.

## إشعارات Firebase Cloud Messaging

أضيفت حزمة `firebase_messaging` واستقبال الرسائل في العميل. يوجد خيار منفصل في الإعدادات لموافقة المستخدم، وهو متوقف افتراضياً. عند التفعيل يطلب التطبيق إذن النظام ويسجل هذا التثبيت مع FCM؛ وعند التعطيل يلغي تسجيل التثبيت. يُحفظ FID مؤقتاً في الذاكرة فقط ولا يُرسل إلى Firestore حالياً.

تعرض الرسالة الواردة أثناء فتح التطبيق عبر `flutter_local_notifications`، والضغط على رسالة تتضمن `eventId` يفتح تفاصيل الفعالية. التذكيرات المجدولة المحلية الحالية مستقلة عن Push. يضيف Android إذن `POST_NOTIFICATIONS` وقناة `event_updates` ويعطل التسجيل التلقائي قبل موافقة المستخدم. يضيف `Info.plist` أوضاع الخلفية ويعطل التسجيل التلقائي على iOS.

لم تُضف بيانات APNs أو ملف `Runner.entitlements`: افتح `ios/Runner.xcworkspace` في Xcode، فعّل قدرات **Push Notifications** و**Background Modes** لـRunner، ثم ارفع مفتاح Apple `.p8` ومعه Key ID وTeam ID إلى إعدادات Cloud Messaging في Firebase Console. لا تضع مفتاح APNs أو بيانات خدمة خادمية في المستودع.

هذا التنفيذ يجهز الاستقبال فقط. لا يوجد Cloud Function أو خادم يرسل إشعارات تلقائية للحجوزات والفعاليات، ولم تُرفع الخطة من Spark. نشر Cloud Functions يتطلب Blaze؛ لذلك تُستخدم رسائل Console للاختبار اليدوي إلى أن يُعتمد إعداد خادمي وفوترة مناسبة.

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
- `lib/core/notifications/push_notification_service.dart` و`lib/app/app_navigator.dart`: استقبال FCM، معالج الخلفية، وتوجيه فتح الإشعار.
- `lib/core/notifications/local_notification_service.dart` و`lib/core/notifications/notification_preferences.dart`: عرض رسالة المقدمة وقنوات Android وفصل تفضيل Push عن التذكيرات.
- `android/app/src/main/AndroidManifest.xml` و`android/app/src/main/res/values/strings.xml`: إذن الإشعارات والقناة الافتراضية وخيار التسجيل بعد الموافقة.
- `ios/Runner/Info.plist`: أوضاع الخلفية وإيقاف FCM auto-init حتى يوافق المستخدم.
- `test/core/notifications/notification_preferences_test.dart`: اختبار فصل إعداد Push عن التذكيرات المحلية.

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

اجتاز `flutter analyze`، واجتازت مجموعة `flutter test` كاملة — 62 اختباراً. شملت الاختبارات تدفق المتحكم والضيف وعدم تخزين كلمة المرور وفصل تفضيل Push عن التذكيرات؛ لم يُنشأ حساب مستخدم اختباري في المشروع الحقيقي.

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

[بدء استخدام FCM في Flutter](https://firebase.google.com/docs/cloud-messaging/flutter/get-started) · [استقبال رسائل FCM](https://firebase.google.com/docs/cloud-messaging/flutter/receive-messages) · [الإرسال من بيئة خادمية موثوقة](https://firebase.google.com/docs/cloud-messaging/server-environment) · [بدء Cloud Functions](https://firebase.google.com/docs/functions/get-started)
