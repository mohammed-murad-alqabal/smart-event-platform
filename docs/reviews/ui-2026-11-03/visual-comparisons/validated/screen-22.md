# تقرير المقارنة المرئية — الشاشة 22

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`22-offline-status-indicator.png`](../../../../../design/ui/assets/screens/22-offline-status-indicator.png).
- لقطة Flutter: [`visual_screen_22.png`](../../../../../test/goldens/visual_screen_22.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_22_reference_vs_flutter.png).
- الاختبار: [`screen_22_golden_test.dart`](../../../../../test/visual_comparisons/screen_22_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../22-offline-status-indicator.md](../../22-offline-status-indicator.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **99.2250%**.
- اختلاف pixels مع سماحية 10/255: **47.0984%**.
- MAE لقنوات RGB (0–255): **51.4503** (R/G/B: 58.4548/47.1216/48.7744).
- المئين 95 لأكبر فرق قناة: **254.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
