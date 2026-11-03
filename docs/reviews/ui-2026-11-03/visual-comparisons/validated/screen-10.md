# تقرير المقارنة المرئية — الشاشة 10

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`10-session-details-rating-screen.png`](../../../../../design/ui/assets/screens/10-session-details-rating-screen.png).
- لقطة Flutter: [`visual_screen_10.png`](../../../../../test/goldens/visual_screen_10.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_10_reference_vs_flutter.png).
- الاختبار: [`screen_10_golden_test.dart`](../../../../../test/visual_comparisons/screen_10_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../10-session-details-rating-screen.md](../../10-session-details-rating-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **95.1701%**.
- اختلاف pixels مع سماحية 10/255: **44.2870%**.
- MAE لقنوات RGB (0–255): **55.6353** (R/G/B: 66.7375/49.2648/50.9036).
- المئين 95 لأكبر فرق قناة: **254.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
