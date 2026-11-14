# الكتالوج والحجز العام — تشغيل محلي

## المسار المعتمد حالياً على Spark

تطبيق Flutter لا يستدعي Cloud Functions للكتالوج. يستخدم Firebase Auth وFirestore client SDK، ويجري الحجز والإلغاء في Firestore transactions ذرية مباشرة. تربط قواعد `firestore.rules` زيادة/خفض `registeredCount` بمستند المشارك الحتمي `public_events/{eventId}/registrations/{uid}` عبر `getAfter()`. لا يسمح بكتابة العداد وحده، أو تعداد سجلات المشاركين، أو قراءة سجل مستخدم آخر.

تُلزم القواعد `createdAt`/`updatedAt` ذات الصلة بـ`request.time`؛ يجب على العميل استخدام `FieldValue.serverTimestamp()` لا ساعة الجهاز. بعد معاملة التسجيل يعيد التطبيق قراءة مستند UID للحصول على الوقت الموثوق قبل إنشاء نسخة التذكرة المحلية.

النشر العام ينشئ مستند `public_events/{eventId}` وسجل ملكية خاصاً `public_event_control/{eventId}` معاً داخل transaction؛ يستطيع المنظم الموثق ذو `users/{uid}.role == organizer` إدارة فعاليته فقط. لا يمكن للمستخدم تغيير دوره بنفسه. يحصل المنظم على العدد والسعة والمقاعد المتبقية فقط، ولا يحصل على roster أو PII.

**حالة النشر (2026-11-10):** نُشرت قواعد `firestore.rules` إلى `smart-event-platform-63433` بعد موافقة مستقلة باستخدام `firebase deploy --only firestore:rules`. شمل ذلك قواعد مزامنة UID والكتالوج والحجز؛ لم تُنشر الفهارس أو Cloud Functions ولم تُرفع بيانات. يبقى `PUBLIC_EVENT_FIRESTORE_ENABLED=false` افتراضياً، فلا تفعّل العلم في build قبل اعتماد منظم عبر مسار موثوق وإجراء اختبار حي من طرف إلى طرف. قواعد Firestore لا تتطلب Blaze، وعمليات الاختبار لا تنفذ `firebase deploy`.

## وظائف Cloud Functions القديمة/الاختيارية

يحتفظ مجلد `functions/` بنسخة callable server-side كمسار بديل إذا توفرت خطة Blaze. هذا الكود غير مستخدم من تطبيق Flutter الحالي، ولم يُنشر إلى production، وليس شرطاً لمسار Spark. لا تنشره أو تفعّله من التطبيق بالخطأ.

## المتطلبات وتشغيل الاختبارات

- Node.js 22 أو أحدث.
- Java متوافق مع Firebase Emulator Suite.
- اتصال بالإنترنت في أول مرة لتنزيل Firebase Emulator.

من جذر المستودع:

```bash
cd functions && npm ci
cd ../test/firestore && npm ci
npm run test:rules
npm run test:functions
```

تعمل الاختبارات على `demo-smart-event-platform` محلياً عبر Auth/Firestore/Functions Emulator، ولا تستخدم مشروع الإنتاج. المنافذ في `firebase.json`: Auth `9099`، Firestore `8080`، Functions `5001`.

## حدود الثقة والتشغيل

- Firestore transactions من العميل تتطلب اتصالاً؛ إذا تعذر إتمام transaction، لا يعتبر المقعد محجوزاً. يحتفظ SQLite بآخر نسخة للعرض فقط، ولا يعرض ذلك كحجز مؤكد.
- QR nonce في مسار Spark يُنشأ على جهاز المشارك، وليس سراً مصدراً من خادم موثوق. لا يدعم هذا المسار check-in عبر UID مختلفة أو تحقق QR موثوقاً متعدد الأجهزة. يلزم لذلك خدمة خادمية/بديل موثوق مع مراجعة خصوصية منفصلة.
- لا توجد صلاحية عميل لتعداد التسجيلات. معرّف المستند هو UID المشارك نفسه في مسار فرعي خاص، والقراءة `get` له فقط.
- لا يستطيع العميل ترقية دوره إلى منظم. يلزم provisioning موثوق عبر Console/Admin قبل تمكين النشر.
- اختبار Emulator يثبت منطق القواعد ضمن المحاكي فقط؛ لا يثبت نشر قواعد الإنتاج أو تهيئة Firebase الحية أو إعدادات جهاز إصدار.
