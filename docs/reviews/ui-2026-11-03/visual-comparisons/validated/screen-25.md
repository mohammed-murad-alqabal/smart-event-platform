# تقرير المقارنة المرئية — الشاشة 25

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`25-my-tickets.png`](../../../../../design/ui/assets/screens/25-my-tickets.png).
- لقطة Flutter: [`visual_screen_25.png`](../../../../../test/goldens/visual_screen_25.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_25_reference_vs_flutter.png).
- الاختبار: [`screen_25_golden_test.dart`](../../../../../test/visual_comparisons/screen_25_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../25-my-tickets.md](../../25-my-tickets.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **96.5746%**.
- اختلاف pixels مع سماحية 10/255: **48.2616%**.
- MAE لقنوات RGB (0–255): **53.0476** (R/G/B: 58.7519/50.7454/49.6454).
- المئين 95 لأكبر فرق قناة: **250.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
