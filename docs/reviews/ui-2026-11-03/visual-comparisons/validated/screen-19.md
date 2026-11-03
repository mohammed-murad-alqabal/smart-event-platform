# تقرير المقارنة المرئية — الشاشة 19

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`19-ratings-feedback.png`](../../../../../design/ui/assets/screens/19-ratings-feedback.png).
- لقطة Flutter: [`visual_screen_19.png`](../../../../../test/goldens/visual_screen_19.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_19_reference_vs_flutter.png).
- الاختبار: [`screen_19_golden_test.dart`](../../../../../test/visual_comparisons/screen_19_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../19-ratings-feedback.md](../../19-ratings-feedback.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.4166%**.
- اختلاف pixels مع سماحية 10/255: **37.5070%**.
- MAE لقنوات RGB (0–255): **47.3067** (R/G/B: 54.3639/43.9277/43.6284).
- المئين 95 لأكبر فرق قناة: **252.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
