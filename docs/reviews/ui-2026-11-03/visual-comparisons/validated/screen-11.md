# تقرير المقارنة المرئية — الشاشة 11

- الحالة: **partial** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`11-business-card-ocr-scanner.png`](../../../../../design/ui/assets/screens/11-business-card-ocr-scanner.png).
- لقطة Flutter: [`visual_screen_11.png`](../../../../../test/goldens/visual_screen_11.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_11_reference_vs_flutter.png).
- الاختبار: [`screen_11_golden_test.dart`](../../../../../test/visual_comparisons/screen_11_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../11-business-card-ocr-scanner.md](../../11-business-card-ocr-scanner.md).
- ملاحظة الحالة: تغطية جزئية: golden لحالة OCR قبل التقاط صورة؛ Widget renderer لا يختبر كاميرا أو أذونات جهاز أو OCR native. أفاد المستخدم باختبار الكاميرا والأذونات على محاكيه.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **99.8299%**.
- اختلاف pixels مع سماحية 10/255: **67.3022%**.
- MAE لقنوات RGB (0–255): **75.3865** (R/G/B: 65.1505/76.4069/84.6020).
- المئين 95 لأكبر فرق قناة: **246.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
