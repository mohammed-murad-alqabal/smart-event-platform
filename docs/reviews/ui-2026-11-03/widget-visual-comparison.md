# تقرير المقارنة البصرية — Flutter Widget Renderer

**التاريخ:** 2026-11-03<br>
**الحكم:** تتوفر الآن صور مقارنة وgoldens لكل النماذج الـ25 (23 شاشة في التقرير التفصيلي، إضافة إلى 14 و17 هنا). النسب الصارمة تظهر اختلافاً كبيراً؛ لا توجد مطابقة بكسلية معتمدة.<br>
**المنهج:** Flutter Widget renderer فقط؛ لا AVD أو Android screenshots في هذه البيئة.

## الاختبارات

- `test/features/organizer/organizer_event_editor_page_test.dart`: تحقق نموذج الفعالية، حفظ المسودة/التفعيل، خطأ/retry، حماية التغييرات غير المحفوظة، تفاعل النوع/القاعات/QR/التسجيل العام، وgolden الشاشة 14.
- `test/features/attendance/qr_scanner_page_test.dart`: رفض QR غير صالح دون كتابة، نجاح بمعالج اختبار محقون، وgoldens للشاشة 17 في حالة الماسح والنجاح والرفض.
- `test/visual_comparisons/screen_*_golden_test.dart`: 23 شاشة مستقلة (باستثناء 14 و17)، ولقطة واحدة لكل شاشة من الصفحة الإنتاجية مع fixture محلية. `loadAppFonts` يحمّل Noto Sans Arabic وRoboto وMaterial Icons ويجعل شعار التطبيق متاحاً للصور.

جميع الصور على viewport ثابت `390×844` وDPR `1.0`. صور المرجع `1440×2560`؛ طُبّق crop ثابت `(184,120,1256,2440)`، ثم Lanczos resize إلى أبعاد golden. حُسب اختلاف أي قناة RGB exact، والفرق مع سماحية 10/255، وMAE RGB. هذه مقاييس اختلاف وليست similarity scores؛ لا تعني أن النسبة المتبقية تطابق.

## نتائج 14 و17

| الشاشة/الحالة | Golden المقارن | pixel diff exact | diff مع سماحية 10 | MAE RGB | الحكم |
|---|---|---:|---:|---:|---|
| 14 إنشاء الفعالية — واجهة Spark | `screen_14_create_event.png` | 95.0529% | 44.2150% | 30.5653 (30.3065/30.0969/31.2926) | مفتاح النشر معطّل في build الافتراضي؛ اختلافات layout/typography/spacing مستمرة |
| 17 الماسح الأولي | `screen_17_qr_scanner.png` | 99.9781% | 98.4433% | 70.5985 (84.619/64.439/62.738) | لا كاميرا حقيقية في Widget renderer؛ اختلاف كبير |
| 17 نجاح QR | `screen_17_success.png` | 99.9760% | 98.5439% | 69.8986 (81.344/65.410/62.941) | handler/camera fixtures لا تمثل الصورة المرجعية الفعلية |
| 17 رفض QR | `screen_17_rejected.png` | 99.9778% | 94.9839% | 58.3565 (68.170/54.685/52.215) | لقطة حالة واحدة مختلفة عن تكوين المرجع |

صور المقارنة (المرجع المقصوص يساراً وFlutter يميناً):

- [الشاشة 14 — إنشاء الفعالية في build Spark](comparisons/screen_14_spark_reference_vs_flutter.png)
- [الشاشة 17 — الماسح الأولي](comparisons/screen_17_reference_vs_flutter.png)
- [الشاشة 17 — نتيجة نجاح](comparisons/screen_17_success_vs_flutter.png)
- [الشاشة 17 — نتيجة رفض](comparisons/screen_17_rejected_vs_flutter.png)

## نتائج بقية النماذج

التقارير الفردية والصور الجانبية ومقاييس الـ23 شاشة في [visual-comparisons/final-report.md](visual-comparisons/final-report.md). نجحت اختبارات Widget المخصصة لها **23/23**، ومتوسط اختلاف pixels الدقيق عبر هذه المجموعة **97.6167%**؛ متوسط MAE **48.7849/255**. الشاشة 11 موسومة `partial`: أُدمج Tesseract العربي/الإنجليزي وأعيد توليد golden، لكن OCR native لم يُختبر على جهاز. أفاد المستخدم بأنه اختبر الكاميرا والأذونات على محاكي Android لديه؛ لم تُعد هذه البيئة اختبارهما.

من هذه النتائج يتضح أن المقارنة اكتملت، لكن المطابقة لم تكتمل. النسب العالية تكشف فجوات واسعة في الرسم/التركيب/المحتوى، ويجب معالجة الفروقات لكل شاشة قبل إعلان تطابق بصري. كما أن اختبار 14/17 لا يعوض اختبار الأذونات أو الكاميرا على جهاز Android.

## قيود البيئة والنتائج العامة

- `flutter devices --machine` في بيئة العمل يعرض Linux ARM64 فقط؛ لا Android SDK/AVD، ولا `adb`/`emulator`/`sdkmanager`، ولا `/dev/kvm`. فشلت محاولة APK بسبب غياب SDK ولم نلتقط screenshot على Android emulator؛ الكاميرا والأذونات اختبرهما المستخدم كما أفاد.
- آخر مجموعة Flutter كاملة **167/167** ناجحة، و`flutter analyze --no-pub` بلا أخطاء.
- Firestore Rules Emulator **18/18** وCloud Functions Emulator **7/7** على المشروع التجريبي. `npm audit --audit-level=high` لا يعرض high/critical؛ تبقى moderate advisories في أدوات Node التطويرية.
- service tests تستخدم SQLite/fake remote؛ Widget QR يحقن كاميرا/handler اختبارياً؛ لا اختبار كاميرا أو Firebase production live.
