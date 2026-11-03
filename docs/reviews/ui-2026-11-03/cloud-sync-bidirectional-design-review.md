# مراجعة تصميم المزامنة الثنائية والاستعادة — قرار ونتيجة التنفيذ

**الحالة:** نُفذ pull/apply/push في الشفرة والاختبارات، ونُشرت قواعد Firestore فقط إلى `smart-event-platform-63433` بعد موافقة المستخدم في 2026-11-03 20:58:37. لم تحدث مزامنة بيانات فعلية؛ موافقة التطبيق opt-in وما زالت مطفأة افتراضياً.<br>
**قرار المستخدم:** «UID-only + تعارض LWW مع نسخة محفوظة والحضور append-only + قواعد SQLite منفصلة لكل UID».

## القرار وحدوده

1. **ملكية UID فقط:** ينزل/يرفع الحساب سجلاته هو، ولا تُقرأ مساحة UID آخر. لا يستعيد المنظم قائمة المشاركين أو تذاكرهم، ولا تُرسل تذكرة/QR nonce المشارك إلى مساحة المنظم. البيانات العامة الضرورية لاستعادة سجل المشارك تُرفق كـsnapshots محدودة داخل مستنداته، دون organizer UID الحقيقي.
2. **التعارضات:** الكيانات الوصفية تتبع LWW مع revision وtie-breaker، ويُحفظ snapshot التعارض قبل الاستبدال. حالات ticket لا تتراجع؛ التقدم monotonic حتى عند اختلاف ساعات الأجهزة، ولا يسمح tombstone بحذفها. الحضور append-only/idempotent.
3. **قاعدة محلية لكل UID:** ملف SQLite ثابت وآمن لكل حساب، يبقى بعد sign-out. guest منفصل وdemo seeding صريح. القاعدة القديمة `smart_event_platform.sqlite` لم تُستورد تلقائياً أو تُحذف لأنها قد تجمع بيانات أصحاب مختلفين.

## التنفيذ الحالي

- `FirestoreRemoteSyncAdapter`: جلب صفحات من `users/{uid}/sync_records` بترتيب ثابت، مع فحص owner/path/entity/payload وملكية السجل، ورفع outbox مع `syncId` وتفضيل النسخة الأحدث.
- `SyncManager`: الدورة `pull → validate/apply → push`؛ كل الصفحات تُجلب قبل التعديل، ثم يطبقها `SyncApplyService` في معاملة SQLite. restore لا يدخل outbox، ولا يحدث echo. إذا فشل جلب صفحة أو تجاوزت الدورة 20,000 سجل، لا يبدأ التطبيق الجزئي ولا الرفع.
- `SyncApplyService`: ترتيب الاعتماديات، معاملة atomic، LWW backup، ticket monotonic/append-only، attendance append-only، وحجر payload الفاسد أو parent المفقود في `sync_metadata`.
- `SyncQueueRepository`: يحفظ revision الحالة المحلية داخل معاملة outbox، ويمنع `payload.id` غير المطابق لـ`entityId`.
- `LocalAppData` و`SqfliteLocalDatabase`: resolve لقاعدة حسب UID، وعدم زرع بيانات عرض لحساب Firebase.
- واجهة الإعدادات والحالة: موافقة opt-in لكل UID، وبيان أن المزامنة صريحة مع أعداد المستعاد/التعارض/quarantine/المعلقين.
- نُشرت `firestore.rules` فقط إلى المشروع الموافق عليه؛ لم يُنشر التطبيق/الفهارس ولم يُرفع أو يُستعد أي سجل مستخدم.

## الاختبارات

- Flutter: `flutter analyze --no-pub` بلا issues، و`flutter test --no-pub --concurrency=1` **145/145** بعد دمج OCR العربي، بما فيها restore pagination/apply ordering/no echo، LWW/conflict backup، عزل UID، ticket monotonic، attendance append-only، اختبارات Tesseract/service و23 Widget visual tests.
- Firebase Rules Emulator: **6/6** على المشروع التجريبي `demo-smart-event-platform`، دون اتصال إلى الإنتاج.
- تبعيات القواعد: `npm audit --audit-level=high` بلا ثغرات.
- نشر الإنتاج مقتصر على rules-only، وثبته CLI برسالة `Deploy complete!`; لم يُشغل end-to-end من التطبيق إلى Firestore live.

## قيود مفتوحة

- نطاق owner-only لا يوفر مشاركة roster أو بيانات حساب آخر؛ إذا كان هذا جزءاً من المنتج، يلزم قرار أمني جديد وcollections/claims وقواعد منفصلة، وليس توسيع query الحالية.
- كل دورة تنفذ full scan paginated (الحد 20,000)، لا incremental changelog/cursor مستمر. يلزم ذلك عند نمو البيانات.
- conflict backups وquarantine محفوظة محلياً؛ تظهر أعدادها ولا توجد شاشة اختيار يدوي للنسخة.
- لا تُزامن تفضيلات الموافقة إلى جهاز جديد؛ المستخدم يفعّل opt-in لكل جهاز/UID.
- لا Android emulator متاح. كما لا يوجد استيراد آلي آمن للقاعدة المحلية السابقة متعددة الملكيات.

راجع `cloud-sync-status.md` و`lib/core/sync/README.md` للتفاصيل التشغيلية.
