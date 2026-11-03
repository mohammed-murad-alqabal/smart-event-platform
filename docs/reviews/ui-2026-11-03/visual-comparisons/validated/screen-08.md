# تقرير المقارنة المرئية — الشاشة 08

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`08-digital-badge-qr-screen.png`](../../../../../design/ui/assets/screens/08-digital-badge-qr-screen.png).
- لقطة Flutter: [`visual_screen_08.png`](../../../../../test/goldens/visual_screen_08.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_08_reference_vs_flutter.png).
- الاختبار: [`screen_08_golden_test.dart`](../../../../../test/visual_comparisons/screen_08_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../08-digital-badge-qr-screen.md](../../08-digital-badge-qr-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **99.0467%**.
- اختلاف pixels مع سماحية 10/255: **43.0550%**.
- MAE لقنوات RGB (0–255): **55.1509** (R/G/B: 61.2463/52.2400/51.9666).
- المئين 95 لأكبر فرق قناة: **253.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
