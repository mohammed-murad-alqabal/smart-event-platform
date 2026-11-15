# تقرير الاختبار الميداني الشامل على الجهاز الفعلي — 15 نوفمبر 2026

يوثق هذا التقرير نتائج سحب التحديثات الـ 37 الأخيرة من المستودع البعيد (`origin/main` وصولاً إلى الالتزام `9f64283`)، والتحقق الميداني المباشر على الهاتف الفعلي المتصل، والإصلاح البرمجي الحرج الذي تم تنفيذه لمعالجة تهيئة محرك SQLite على أجهزة أندرويد.

---

## 1. مواصفات الجهاز الفعلي المختبر (Target Physical Device)

تم فحص الجهاز المتصل عبر بروتوكول ADB وتسجيل مواصفاته التقنية الفعلية:

| الخاصية | القيمة المسجلة | الملاحظات التقنية |
| :--- | :--- | :--- |
| **الموديل (Model)** | **`U693CL`** | هاتف أندرويد اقتصادي مدمج |
| **الشركة المصنعة (Brand / Manufacturer)** | **`Umx`** | شريحة معالجة Qualcomm Snapdragon |
| **إصدار نظام التشغيل (OS Version)** | **Android 9 (Pie)** | الإصدار الفعلي المشغّل للجهاز |
| **مستوى واجهة البرمجة (API / SDK Level)** | **API 28** | يتطلب Core Library Desugaring و MultiDex |
| **معمارية المعالج (ABI)** | **`arm64-v8a`** | معمارية 64-بت مدعومة بحزم split APK |
| **أبعاد الشاشة وكثافتها** | **`480 x 854` (240 dpi)** | شاشة مدمجة لاختبار استجابة الخط العربي والتصميم |
| **المساحة التخزينية المتاحة (`/data`)** | **`3.3 GB` متاحة** (من إجمالي 9.0 GB) | مساحة كافية ومستقرة للأداء المحلي |
| **معرّف الاتصال التسلسلي** | `52001034` | متصل ومصرّح عبر USB بحالة `device` نشطة |

---

## 2. ملخص التحديثات المسحوبة من المستودع (37 Commits)

شملت التحديثات المسحوبة دمج طلبات السحب من **PR #11** حتى **PR #25**:
1. **المزامنة الخلفية المجدولة (NFR-06 / PR #24):** إضافة خدمة `background_sync_service` مع بوابات موافقة المستخدم (`consent-gated background sync`) وإدارة دورة الحياة عبر Background Fetch و WorkManager.
2. **إدارة ومزامنة مرفقات الجلسات (FR-11 / PR #16, #17):** قواعد تخزين سحابية مقيدة بالفعالية (`storage.rules`)، ومزامنة مشروطة بموافقة المستخدم لملفات ومرفقات الجلسات (`session_attachment_repository`).
3. **التقييمات وتصدير تقارير المنظم (FR-08, FR-10 / PR #13, #14):** تصدير تقارير المنظمين بتنسيقات CSV (مع UTF-8 BOM وحماية الصيغ) و PDF باللغة العربية مع خطوط Noto Sans Arabic، وتخزين التقييمات محلياً.
4. **توسيع استيعاب SQLite وتحسين استعلامات التقارير (NFR-05 / PR #18, #19):** تجميع استعلامات التقارير (Batch queries) وإضافة أدوات قياس استيعاب 500 مشارك و 5,000 حضور.
5. **محرك التوصيات وترميز بطاقات الأعمال (FR-04, FR-07, NFR-02 / PR #20, #22):** ترميز بطاقات العمل عبر QR (`contact_card_qr_codec`)، وفرز التوصيات المحلية بوزن Pearson × Jaccard بناءً على الحضور الفعلي.

---

## 3. المعالجة البرمجية لمحرك SQLite على أجهزة أندرويد (PRAGMA busy_timeout Fix)

### المشكلة المكتشفة على العتاد الحقيقي:
أظهر التطبيق عند أول إقلاع على هاتف `Umx U693CL` استثناء تهيئة في شاشة البداية:
```text
DatabaseException(unknown error (code 0 SQLITE_OK): Queries can be performed using SQLiteDatabase query or rawQuery methods only.) sql 'PRAGMA busy_timeout = 5000' args []
```

### التحليل الجذري:
- في مكتبة `sqflite`، تستدعي دالة `db.execute()` مباشرة دالة `execSQL()` في محرك أندرويد الأصلي (`android.database.sqlite.SQLiteDatabase`).
- في نظام أندرويد، يُرجع أمر `PRAGMA busy_timeout = 5000` صفاً يحتوي على قيمة المهلة المحددة، مما يجعل محرك SQLite الداخلي في C++ يُرجع `SQLITE_ROW` ويرمي استثناء `Queries can be performed using rawQuery only`.
- لم يظهر هذا الخطأ على لينكس/سطح المكتب أثناء الاختبارات لأن `sqflite_common_ffi` لا يمر عبر طبقة JNI الخاصة بنظام أندرويد.

### الحل المعتمد:
في الملف `lib/core/database/sqflite_local_database.dart`:
تم استبدال `db.execute` بـ `db.rawQuery` لأمر `PRAGMA busy_timeout = 5000`:
```dart
onConfigure: (db) async {
  // Separate foreground/background SQLite connections must wait for a
  // short writer transaction instead of failing BEGIN IMMEDIATE as locked.
  // PRAGMA busy_timeout returns a row containing the configured timeout,
  // which Android's native SQLiteDatabase requires executing via rawQuery.
  await db.rawQuery('PRAGMA busy_timeout = 5000');
  await db.execute('PRAGMA foreign_keys = ON');
},
```

---

## 4. نتائج الفحص البرمجي والبناء

- **التحليل الساكن (`flutter analyze`):**
  - نتيجة الفحص: `No issues found!` (خالٍ تماماً من أي أخطاء أو تحذيرات).
- **اختبارات قواعد البيانات (`flutter test test/core/database`):**
  - اجتازت جميع الاختبارات بنجاح (`All tests passed!`).
- **بناء حزمة أندرويد المقسمة (Split Release APK):**
  - الأمر: `flutter build apk --release --split-per-abi --dart-define=use_arabic=true`
  - حجم حزمة `app-arm64-v8a-release.apk`: **48.2 MB** (خفيفة ومناسبة للأجهزة الاقتصادية).

---

## 5. نتائج التحقق الميداني على الهاتف الفعلي

1. **الإقلاع والتهيئة:**
   - زال خطأ SQLite بالكامل بعد تطبيق الإصلاح.
   - تمت تهيئة قاعدة البيانات المحلية المعزولة لنطاق المستخدم بنجاح.
2. **الملف الشخصي والحساب:**
   - استعاد التطبيق هوية المستخدم المسجل محلياً `M`.
   - عرض بنجاح خيارات "الجلسات المحفوظة" و"تذكيرات الفعاليات والجلسات".
3. **الشاشة الرئيسية:**
   - ظهور التنبيه السحابي: *"الكتالوج والحجز السحابي معطّلان حتى تفعيل قواعد Firestore المراجعة."*
   - محاذاة الخط العربي وعناصر الواجهة بدقة على شاشة `480x854`.
4. **شاشة جهات الاتصال وبطاقات العمل:**
   - ظهور أزرار تبادل البطاقات: "بطاقتي الرقمية"، "مسح بطاقة"، و"إضافة من بطاقة عمل".
   - فتح شاشة كاميرا الهاتف ومحرك OCR وقراءة الإطارات الإرشادية بنجاح.
