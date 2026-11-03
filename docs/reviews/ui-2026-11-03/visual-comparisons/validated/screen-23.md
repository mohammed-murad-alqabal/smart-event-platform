# تقرير المقارنة المرئية — الشاشة 23

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`23-search.png`](../../../../../design/ui/assets/screens/23-search.png).
- لقطة Flutter: [`visual_screen_23.png`](../../../../../test/goldens/visual_screen_23.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_23_reference_vs_flutter.png).
- الاختبار: [`screen_23_golden_test.dart`](../../../../../test/visual_comparisons/screen_23_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../23-search.md](../../23-search.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **94.9128%**.
- اختلاف pixels مع سماحية 10/255: **45.3442%**.
- MAE لقنوات RGB (0–255): **59.0047** (R/G/B: 67.3666/55.0732/54.5744).
- المئين 95 لأكبر فرق قناة: **254.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
