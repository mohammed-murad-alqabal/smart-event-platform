# تقرير المقارنة المرئية — الشاشة 15

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`15-manage-sessions-screen.png`](../../../../../design/ui/assets/screens/15-manage-sessions-screen.png).
- لقطة Flutter: [`visual_screen_15.png`](../../../../../test/goldens/visual_screen_15.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_15_reference_vs_flutter.png).
- الاختبار: [`screen_15_golden_test.dart`](../../../../../test/visual_comparisons/screen_15_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../15-manage-sessions-screen.md](../../15-manage-sessions-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **97.6385%**.
- اختلاف pixels مع سماحية 10/255: **44.1740%**.
- MAE لقنوات RGB (0–255): **47.0531** (R/G/B: 52.5820/44.2846/44.2928).
- المئين 95 لأكبر فرق قناة: **253.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
