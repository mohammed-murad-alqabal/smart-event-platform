# تقرير المقارنة المرئية — الشاشة 06

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`06-event-details-screen.png`](../../../../../design/ui/assets/screens/06-event-details-screen.png).
- لقطة Flutter: [`visual_screen_06.png`](../../../../../test/goldens/visual_screen_06.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_06_reference_vs_flutter.png).
- الاختبار: [`screen_06_golden_test.dart`](../../../../../test/visual_comparisons/screen_06_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../06-event-details-screen.md](../../06-event-details-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.6526%**.
- اختلاف pixels مع سماحية 10/255: **49.6819%**.
- MAE لقنوات RGB (0–255): **45.1249** (R/G/B: 34.9379/49.2846/51.1523).
- المئين 95 لأكبر فرق قناة: **252.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
