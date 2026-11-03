# تقرير المقارنة المرئية — الشاشة 21

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`21-settings.png`](../../../../../design/ui/assets/screens/21-settings.png).
- لقطة Flutter: [`visual_screen_21.png`](../../../../../test/goldens/visual_screen_21.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_21_reference_vs_flutter.png).
- الاختبار: [`screen_21_golden_test.dart`](../../../../../test/visual_comparisons/screen_21_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../21-settings.md](../../21-settings.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.9355%**.
- اختلاف pixels مع سماحية 10/255: **39.0078%**.
- MAE لقنوات RGB (0–255): **46.5260** (R/G/B: 53.1068/43.4124/43.0588).
- المئين 95 لأكبر فرق قناة: **253.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
