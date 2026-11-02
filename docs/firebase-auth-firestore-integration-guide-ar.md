# دليل ربط Firebase Authentication وCloud Firestore

## الحالة الحالية في المشروع

شاشة تسجيل الدخول موجودة بالفعل في `lib/features/auth/presentation/pages/login_page.dart`، لكنها تستدعي `AuthController` محلياً. التسجيل والتحقق من كلمة المرور والجلسة يعتمدون حالياً على SQLite واشتقاق PBKDF2، كما أن `lib/app/app.dart` ينتظر قاعدة البيانات المحلية قبل عرض بوابة الجلسة. لا توجد حتى الآن حزم Firebase أو ملف `firebase_options.dart` أو قواعد Firestore في هذا الفرع. لذلك المطلوب ليس إنشاء شاشة جديدة، بل تحويل المستودع ومتحكم المصادقة ومصدر الجلسة إلى Firebase مع الإبقاء على SQLite إن أردنا الحفاظ على Offline-First.

## خطوات إعداد Firebase للمشروع

1. أنشئ Firebase project من Firebase Console، ثم أضف تطبيق Android بمعرّف `com.smarteventplatform.app` وتطبيق iOS بمعرّف Bundle نفسه. هذان المعرفان مضبوطـان حالياً في ملفات المنصتين. أنشئ Firestore Database في الموقع المناسب لمستخدمي النظام، وفعّل Email/Password من Authentication → Sign-in method.

2. ثبّت Firebase CLI وسجّل الدخول، ثم ثبّت FlutterFire CLI وشغّل التهيئة من جذر المشروع. التهيئة تسجل التطبيقات المختارة وتولد `lib/firebase_options.dart`؛ أعد تشغيلها بعد إضافة منتجات Firebase أو تغيير المنصات حتى تبقى الإعدادات متزامنة. توصي وثائق Flutter الرسمية بهذا المسار. [1]

   ```bash
   firebase login
   dart pub global activate flutterfire_cli
   flutterfire configure
   ```

   إذا لم يتعرف الطرف `flutterfire` على الأمر، أضف مجلد Dart pub cache إلى `PATH` أو استخدم مسار التنفيذ الذي يعرضه Dart. اتبع الملفات الأصلية التي يطلبها FlutterFire أو إضافات Firebase التي تختارها؛ لا تنشئ ملفات إعداد native يدوياً اعتماداً على تخمين.

3. أضف الحزم اللازمة فقط:

   ```bash
   flutter pub add firebase_core firebase_auth cloud_firestore
   flutterfire configure
   ```

4. عدّل `lib/main.dart` لتهيئة Firebase قبل إنشاء `ProviderScope`:

   ```dart
   Future<void> main() async {
     WidgetsFlutterBinding.ensureInitialized();
     await Firebase.initializeApp(
       options: DefaultFirebaseOptions.currentPlatform,
     );
     runApp(const ProviderScope(child: SmartEventApp()));
   }
   ```

   أضف استيرادي `firebase_core` و`firebase_options.dart`. هذا يربط التطبيق بإعدادات المنصة الحالية بدلاً من وضع قيم المشروع يدوياً في الكود. [1]

## الملفات التي ستتغير أو تضاف

- `pubspec.yaml` و`pubspec.lock`: إضافة `firebase_core` و`firebase_auth` و`cloud_firestore`.
- `lib/firebase_options.dart`: ينشئه FlutterFire CLI؛ يفضّل إبقاؤه متوافقاً مع المشروع والمنصات المسجلة.
- `lib/main.dart`: تهيئة Firebase عند بدء التطبيق.
- `lib/features/auth/domain/repositories/auth_repository.dart`: توسيع العقد ليتضمن إنشاء الحساب وتسجيل الدخول والخروج وإرسال رسالة إعادة تعيين كلمة المرور ومجرى حالة الجلسة.
- `lib/features/auth/data/repositories/auth_repository_impl.dart`: هذا هو التنفيذ المحلي الحالي؛ الأفضل إضافة تنفيذ مستقل مثل `firebase_auth_repository.dart` بدلاً من تحويل المستودع المحلي إلى خليط غير واضح.
- `lib/app/app_providers.dart`: تحويل `AuthController` و`currentUserProvider` إلى واجهة المستودع ومجرى `FirebaseAuth.authStateChanges()`، ثم تحميل ملف المستخدم من `users/{uid}`.
- `lib/app/app.dart`: إبقاء `_SessionGate`، لكن اجعل قراره مبنياً على حالة Firebase وملف الدور المخزّن، لا على `secureSession.readUserId()` وحده.
- `lib/features/auth/presentation/pages/login_page.dart`: الشاشة موجودة؛ اربط زر الدخول بالمستودع الجديد، وأضف «نسيت كلمة المرور؟» مع `sendPasswordResetEmail`. حوّل أخطاء `FirebaseAuthException` إلى رسائل عربية مفهومة. Firebase يوفر إنشاء الحساب وتسجيل الدخول بالبريد وكلمة المرور وإرسال استعادة كلمة المرور. [2]
- شاشة التسجيل الحالية موجودة في `lib/features/design/presentation/pages/live_design_pages.dart` باسم `RegistrationPage`; اربطها بإنشاء مستخدم Firebase ثم إنشاء ملفه في Firestore.
- `firestore.rules` و`firestore.indexes.json` و`firebase.json`: أضفها في جذر المشروع عند إدارة قواعد Firestore والفهارس عبر Firebase CLI. هذه ملفات نشر وأمان، وليست بديلاً عن مستودعات Dart.
- أضف اختبارات للمستودع ومتحكم المصادقة، واستخدم Firebase Emulator Suite في التطوير والاختبار قبل إرسال عمليات إلى مشروع الإنتاج.

## نموذج الربط المقترح

استخدم `Firebase Auth UID` كمعرّف الهوية. خزّن ملف المستخدم في `users/{uid}` مع حقول مثل `name`, `email`, `phone`, `role`, `createdAt`، واجعل البيانات الوظيفية في مجموعات منفصلة مثل `events`, `sessions`, `registrations` و`tickets`. لا تخزّن كلمة المرور أو تجزئتها في Firestore؛ Firebase Authentication هو المسؤول عن بيانات الاعتماد. على Android وiOS يحفظ Firebase حالة المصادقة بين مرات تشغيل التطبيق، وتتيح `authStateChanges()` معرفة الدخول والخروج فوراً. [2] [3]

لا تجعل اختيار الدور في واجهة المستخدم هو مصدر الصلاحية. شاشة التسجيل الحالية تسمح باختيار «منظم»، لكن العميل لا ينبغي أن يمنح نفسه دور منظم أو مدير. اجعل التسجيل العام بدور مشارك، وخزّن طلب ترقية المنظم للموافقة، ثم امنح الصلاحية عبر بيئة موثوقة مثل Cloud Functions مع Firebase Admin SDK أو عبر سجل دور لا يستطيع المستخدم تعديله. يجب أن تفرض Firestore Security Rules هذا القرار أيضاً؛ لا تعتمد على حراسة التنقل في `app.dart` لأنها واجهة عميل وليست حاجزاً أمنياً. لا تستخدم قاعدة تسمح بالقراءة والكتابة لكل المستخدمين في الإنتاج. [4]

## قرار مهم بخصوص SQLite والبيانات القديمة

التطبيق حالياً Offline-First ويعتمد على SQLite. يدعم Firestore التخزين المؤقت والعمل دون اتصال على Android وApple، ويزامن التغييرات بعد عودة الاتصال، مع سياسة «آخر كتابة تفوز» عند تعديل المستند نفسه. هذا لا يحل تلقائياً التكرار أو التعارض بين SQLite وFirestore. [5]

لذلك أوصي بمرحلتين: أولاً انقل المصادقة والملفات الشخصية إلى Firebase، مع إبقاء بيانات الفعاليات المحلية كما هي. بعد ذلك صمّم طابور مزامنة واضحاً في `lib/core/sync/` وحدد لكل نوع بيانات مصدر الحقيقة وقاعدة حل التعارض قبل ربط الفعاليات والتذاكر. لا تكتب في SQLite وFirestore بالتوازي بلا معرّف مزامنة وسياسة تعارض.

الحسابات الحالية لها معرّفات محلية مثل `user-...` وكلمات مرور مشتقة محلياً. لا تتحول هذه الحسابات تلقائياً إلى حسابات Firebase. يلزم تحديد خطة ترحيل: مطالبة المستخدمين بإنشاء/استعادة كلمة مرور في Firebase، أو تنفيذ ترحيل مضبوط من خادم موثوق مع ربط المعرّف المحلي بـUID. لا تنقل كلمات المرور الخام إلى التطبيق أو قاعدة Firestore، ولا تضع مفتاح خدمة Firebase Admin داخل Flutter.

## المصادر الرسمية

[1]: https://firebase.google.com/docs/flutter/setup "Firebase setup for Flutter"
[2]: https://firebase.google.com/docs/auth/flutter/password-auth "Password authentication for Flutter"
[3]: https://firebase.google.com/docs/auth/flutter/start "Firebase Authentication state and persistence"
[4]: https://firebase.google.com/docs/firestore/security/get-started "Get started with Firestore Security Rules"
[5]: https://firebase.google.com/docs/firestore/manage-data/enable-offline "Enable offline data in Cloud Firestore"
