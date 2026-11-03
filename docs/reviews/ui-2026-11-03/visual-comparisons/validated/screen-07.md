# تقرير المقارنة المرئية — الشاشة 07

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`07-sessions-list-screen.png`](../../../../../design/ui/assets/screens/07-sessions-list-screen.png).
- لقطة Flutter: [`visual_screen_07.png`](../../../../../test/goldens/visual_screen_07.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_07_reference_vs_flutter.png).
- الاختبار: [`screen_07_golden_test.dart`](../../../../../test/visual_comparisons/screen_07_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../07-sessions-list-screen.md](../../07-sessions-list-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **90.3937%**.
- اختلاف pixels مع سماحية 10/255: **28.5202%**.
- MAE لقنوات RGB (0–255): **33.2994** (R/G/B: 35.6952/32.2795/31.9234).
- المئين 95 لأكبر فرق قناة: **253.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
