# تقرير المقارنة المرئية — الشاشة 03

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`03-registration-screen.png`](../../../../../design/ui/assets/screens/03-registration-screen.png).
- لقطة Flutter: [`visual_screen_03.png`](../../../../../test/goldens/visual_screen_03.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_03_reference_vs_flutter.png).
- الاختبار: [`screen_03_golden_test.dart`](../../../../../test/visual_comparisons/screen_03_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../03-registration-screen.md](../../03-registration-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.5989%**.
- اختلاف pixels مع سماحية 10/255: **47.9821%**.
- MAE لقنوات RGB (0–255): **44.9953** (R/G/B: 40.7462/45.4584/48.7813).
- المئين 95 لأكبر فرق قناة: **246.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
