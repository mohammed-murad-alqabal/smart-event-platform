# تقرير المقارنة المرئية — الشاشة 04

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`04-profile-screen.png`](../../../../../design/ui/assets/screens/04-profile-screen.png).
- لقطة Flutter: [`visual_screen_04.png`](../../../../../test/goldens/visual_screen_04.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_04_reference_vs_flutter.png).
- الاختبار: [`screen_04_golden_test.dart`](../../../../../test/visual_comparisons/screen_04_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../04-profile-screen.md](../../04-profile-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.4111%**.
- اختلاف pixels مع سماحية 10/255: **50.4320%**.
- MAE لقنوات RGB (0–255): **56.4197** (R/G/B: 47.7204/57.7275/63.8111).
- المئين 95 لأكبر فرق قناة: **244.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
