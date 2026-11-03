# تقرير المقارنة المرئية — الشاشة 16

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`16-attendees-management-screen.png`](../../../../../design/ui/assets/screens/16-attendees-management-screen.png).
- لقطة Flutter: [`visual_screen_16.png`](../../../../../test/goldens/visual_screen_16.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_16_reference_vs_flutter.png).
- الاختبار: [`screen_16_golden_test.dart`](../../../../../test/visual_comparisons/screen_16_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../16-attendees-management-screen.md](../../16-attendees-management-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **97.6865%**.
- اختلاف pixels مع سماحية 10/255: **51.1332%**.
- MAE لقنوات RGB (0–255): **44.5075** (R/G/B: 47.2258/43.3337/42.9631).
- المئين 95 لأكبر فرق قناة: **249.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
