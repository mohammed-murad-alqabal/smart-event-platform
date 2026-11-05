# تقرير المقارنة المرئية — الشاشة 09

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`09-recommendations-screen.png`](../../../../../design/ui/assets/screens/09-recommendations-screen.png).
- لقطة Flutter: [`visual_screen_09.png`](../../../../../test/goldens/visual_screen_09.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_09_reference_vs_flutter.png).
- الاختبار: [`screen_09_golden_test.dart`](../../../../../test/visual_comparisons/screen_09_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../09-recommendations-screen.md](../../09-recommendations-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **97.9578%**.
- اختلاف pixels مع سماحية 10/255: **38.7152%**.
- MAE لقنوات RGB (0–255): **39.1083** (R/G/B: 34.5322/39.7464/43.0462).
- المئين 95 لأكبر فرق قناة: **247.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
