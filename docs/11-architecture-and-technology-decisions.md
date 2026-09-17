# المعمارية وقرارات التقنية

## الطبقات
1. **Presentation:** شاشات Flutter وRTL وحالة التحميل والأخطاء.
2. **Models:** نماذج Dart للتحقق والتحويل من وإلى SQLite.
3. **Repositories:** واجهة موحدة للفعاليات والتسجيل والتذاكر والحضور والتقييمات.
4. **Services:** QR، PDF، OCR، التوصيات، الجلسة الآمنة.
5. **Database:** SQLite عبر `sqflite` مع migrations وفهارس ومعاملات.

يُطبّق هذا التقسيم في الهيكل المبدئي داخل [`lib/`](../lib/README.md). يحتوي `lib/features/` على سياقات الأعمال التالية: `auth`, `events`, `program`, `tickets`, `attendance`, `recommendations`, `ratings`, `contacts`, `admin`, و`reports`. ولكل سياق مجلدات `data`, `domain`, و`presentation`، مع إبقاء الاعتماد متجهاً من العرض إلى المجال ثم إلى تنفيذ البيانات.

الملفات الحالية تمهيدية وليست تطبيقاً قابلاً للتشغيل؛ ستُضاف `pubspec.yaml` ونقطة التشغيل والاختبارات عند إنشاء مشروع Flutter الفعلي.

تتضمن طبقة البيانات الحالية نماذج `UserModel` و`EventModel` و`SessionModel` و`RegistrationModel` و`TicketModel` و`SessionRatingModel` و`BusinessContactModel`. تحول هذه النماذج صفوف SQLite إلى كيانات المجال والعكس. كما تتضمن مستودعات محلية للمستخدمين والفعاليات والتسجيلات والتذاكر والتقييمات وجهات الاتصال، وتفرض ملكية جهة الاتصال عبر `owner_id` في شروط التعديل والحذف.

## التقنية
Flutter 3.47.0 وDart 3.13.0، Android 14 للاختبار، `sqflite`، `flutter_secure_storage`، `mobile_scanner`، `google_mlkit_text_recognition`، ومكتبات PDF/QR مناسبة. لا يعتمد التشغيل الأساسي على Firebase.

## التوصيات المحلية
يستعلم المحرك عن الجلسات القادمة، ويستبعد ما قيّمه المستخدم، ثم يرتبها وفق متوسط التقييمات وعدد الحفظ، مع عوامل تشابه المحاور إن توفرت. يعرض أفضل خمس أو العدد المتاح. عند نقص البيانات يعرض جلسات قادمة مرتبة زمنياً مع رسالة أن التوصيات الأولية محدودة. ينفذ الحساب في SQLite/Dart محلياً.

## قرارات مرتبطة
التفاصيل الملزمة في [ADR-0001](adr/0001-offline-first-with-sqlite.md) إلى [ADR-0005](adr/0005-cloud-sync-deferred-to-final-phase.md).
