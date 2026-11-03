# تقرير المقارنة المرئية — الشاشة 13

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`13-organizer-dashboard.png`](../../../../../design/ui/assets/screens/13-organizer-dashboard.png).
- لقطة Flutter: [`visual_screen_13.png`](../../../../../test/goldens/visual_screen_13.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_13_reference_vs_flutter.png).
- الاختبار: [`screen_13_golden_test.dart`](../../../../../test/visual_comparisons/screen_13_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../13-organizer-dashboard.md](../../13-organizer-dashboard.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **97.3107%**.
- اختلاف pixels مع سماحية 10/255: **57.1218%**.
- MAE لقنوات RGB (0–255): **56.3627** (R/G/B: 60.3743/53.2488/55.4650).
- المئين 95 لأكبر فرق قناة: **252.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
