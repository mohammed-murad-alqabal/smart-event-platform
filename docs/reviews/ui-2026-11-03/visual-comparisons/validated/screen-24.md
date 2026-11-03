# تقرير المقارنة المرئية — الشاشة 24

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`24-notifications.png`](../../../../../design/ui/assets/screens/24-notifications.png).
- لقطة Flutter: [`visual_screen_24.png`](../../../../../test/goldens/visual_screen_24.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_24_reference_vs_flutter.png).
- الاختبار: [`screen_24_golden_test.dart`](../../../../../test/visual_comparisons/screen_24_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../24-notifications.md](../../24-notifications.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **95.4955%**.
- اختلاف pixels مع سماحية 10/255: **38.9069%**.
- MAE لقنوات RGB (0–255): **44.6308** (R/G/B: 47.4988/42.8679/43.5257).
- المئين 95 لأكبر فرق قناة: **249.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
