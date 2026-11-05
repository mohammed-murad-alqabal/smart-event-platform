# تقرير المقارنة المرئية — الشاشة 05

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`05-home-screen.png`](../../../../../design/ui/assets/screens/05-home-screen.png).
- لقطة Flutter: [`visual_screen_05.png`](../../../../../test/goldens/visual_screen_05.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_05_reference_vs_flutter.png).
- الاختبار: [`screen_05_golden_test.dart`](../../../../../test/visual_comparisons/screen_05_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../05-home-screen.md](../../05-home-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.6387%**.
- اختلاف pixels مع سماحية 10/255: **58.1626%**.
- MAE لقنوات RGB (0–255): **87.5923** (R/G/B: 98.0102/83.4652/81.3016).
- المئين 95 لأكبر فرق قناة: **254.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
