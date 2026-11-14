# حالة تكامل المزامنة الثنائية مع Firebase

**التاريخ:** 2026-11-03<br>
**Firebase project:** `smart-event-platform-63433`<br>
**حالة القواعد:** منشورة بنجاح 2026-11-03 20:58:37 بتوقيت الجلسة، باستخدام `--only firestore:rules`.<br>
**حالة البيانات:** لم يُشغّل التطبيق ولم تُرفع/تُنزّل أي بيانات مستخدم. تظل الموافقة opt-in مطفأة افتراضياً.<br>
**قرار المستخدم:** UID-only؛ LWW مع نسخة محفوظة، الحضور append-only، وملف SQLite مستقل لكل UID يُحتفظ به بعد الخروج.

## ما نُفّذ

- `SyncManager` ينفذ دورة pull/apply/push يدوية بعد موافقة المستخدم لكل UID. يبدأ التنزيل المقيد بمالك UID، يقرأ صفحات حتى الحد الآمن، يتحقق من السجلات، يطبق restore على SQLite، ثم يرفع outbox المملوك لنفس UID.
- `FirestoreRemoteSyncAdapter` يدعم pull pagination بترتيب ثابت حسب document ID. يتحقق من UID، مسار المستند الحتمي، نوع الكيان، `payload.id`، الملكية ومخطط payload. عند فشل الجلب أو تجاوز حد 20,000 سجل لا يطبق جزءاً من الدفعة ولا يبدأ الرفع.
- `SyncApplyService` يطبق البيانات داخل معاملة SQLite واحدة وبترتيب الاعتماديات. سجلات الاستعادة لا تدخل outbox، ما يمنع echo. الكيانات ذات parent مفقود أو payload مرفوض تُسجل في quarantine.
- يسجل `SyncQueueRepository` revision محلية لكل كيان داخل معاملة outbox، ويحفظ LWW state ونسخ التعارض في `sync_metadata`، مع tie-breaker بـ`syncId` للبيانات الوصفية.
- حالات ticket monotonic (`issued < expired < cancelled < used`) ولا يُقبل تراجع/حذف التذكرة. الحضور append-only/idempotent، ولا يرفع projection الحضور UID المشارك أو هاتفه/بريده أو QR nonce الحقيقي.
- تُفتح قاعدة SQLite باسم آمن وثابت لكل UID. guest منفصل؛ بيانات العرض لا تُزرع في حساب Firebase. يحتفظ تسجيل الخروج بقاعدة الحساب، ولا يستورد التطبيق قاعدة `smart_event_platform.sqlite` القديمة تلقائياً لأنها قد تجمع بيانات عدة هويات.
- صفحة حالة المزامنة تعرض الاستعادة والرفع وأعداد المستعاد/التعارض/quarantine/المعلقين. الموافقة لا تتصل بـFirestore حتى يطلب المستخدم المزامنة صراحةً.
- نُشرت `firestore.rules` إلى المشروع المذكور فقط؛ لم ينشر التطبيق أو Firestore indexes أو يرفع بيانات.

## حدود النطاق (UID-only)

«ثنائية الاتجاه» هنا تعني استعادة ورفع سجلات UID نفسه عبر أجهزته، لا مشاركة البيانات بين حساب المشارك والمنظم. لا يستعيد المنظم roster/tickets الخاصة بالمشاركين، ولا تُعرض التذكرة/QR nonce للمشارك في مساحة المنظم. هذه الحدود تحفظ الملكية والخصوصية حسب قرار المستخدم.

كل تشغيل يعيد مسحاً paginated كاملاً من البداية، مع حد 20,000 سجل؛ لا يوجد change-token/cursor خادمي متزايد حتى الآن. عند نمو البيانات، يلزم إصدار changelog/version cursor خادمي. نسخ التعارض/quarantine مخزنة محلياً في `sync_metadata`؛ الواجهة تعرض أعدادها ولا توفر شاشة اختيار/حل تعارض يدوي.

## نتائج التحقق

- `flutter analyze --no-pub`: **No issues found**.
- `flutter test --no-pub --concurrency=1`: **145/145 ناجحة** بعد دمج OCR العربي، وتشمل 23 شاشة goldens، اختبارات خدمة Tesseract/extraction، عزل SQLite لكل UID، pull pagination/restore، ترتيب الاعتماديات، عدم echo، التراجع/الترقية في ticket، append-only attendance، وWidget tests للمحرر وQR.
- Firestore Rules Emulator: **6/6 ناجحة** على `demo-smart-event-platform`.
- `npm audit --audit-level=high` في `test/firestore`: **0 vulnerabilities**.
- Firebase CLI أكد `rules file firestore.rules compiled successfully` ثم `released rules firestore.rules to cloud.firestore` للمشروع `smart-event-platform-63433`؛ لم يحدث deploy للتطبيق/الفهارس ولم يُجر اتصال مزامنة بيانات حي.
- لا Android emulator متاح. اختبارات Flutter تستخدم fake remote store وSQLite FFI، واختبارات القواعد تستخدم Firebase Emulator محلياً؛ لم يُجر end-to-end من Flutter إلى Firebase live.

## سجل النشر

نُفذ بعد موافقة المستخدم الأمر التالي فقط، وانتهى بـ`Deploy complete!`:

```bash
firebase deploy --only firestore:rules --project smart-event-platform-63433 --non-interactive
```

بقيت الموافقة داخل التطبيق opt-in وغير مفعلة افتراضياً؛ لذلك نشر القواعد لا يعني أن بيانات مستخدم قد بدأت المزامنة.

بعد نجاح النشر، أُزيلت جلسة Firebase CLI المحلية المؤقتة (`firebase logout`)؛ لم تُغيّر جلسة Google في متصفح المستخدم.

## تحديث لاحق — 2026-11-10: قواعد الكتالوج والحجز

بعد موافقة مستقلة، نُشرت نسخة `firestore.rules` التي تضم قواعد UID-sync وقواعد الكتالوج والحجوزات الذرية إلى `smart-event-platform-63433` بالأمر `firebase deploy --only firestore:rules --project smart-event-platform-63433 --non-interactive`، وانتهى Firebase بـ`Deploy complete!`. SHA-256 للملف المنشور: `4e05beacf11530866132b310621e66a33244a1713e0d9590ec3034a82cae4313`.

اقتصر النشر على Security Rules؛ لم تُنشر الفهارس أو Cloud Functions، ولم تُرفع أو تُستعد بيانات مستخدم، ولم تتغير خطة Spark. بقي `PUBLIC_EVENT_FIRESTORE_ENABLED=false` افتراضياً ولم يحدث اختبار حي للحجز. سبقت النشر 18/18 اختبارات Rules Emulator و167/167 اختبار Flutter مع تحليل ناجح. أظهر Firebase تحذيراً غير مانع عن متغير `eventId` غير المستخدم في القواعد.
