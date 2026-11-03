# تقرير المقارنة المرئية — الشاشة 12

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`12-contacts-networking-screen.png`](../../../../../design/ui/assets/screens/12-contacts-networking-screen.png).
- لقطة Flutter: [`visual_screen_12.png`](../../../../../test/goldens/visual_screen_12.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_12_reference_vs_flutter.png).
- الاختبار: [`screen_12_golden_test.dart`](../../../../../test/visual_comparisons/screen_12_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../12-contacts-networking-screen.md](../../12-contacts-networking-screen.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **99.9675%**.
- اختلاف pixels مع سماحية 10/255: **81.0293%**.
- MAE لقنوات RGB (0–255): **50.0449** (R/G/B: 55.1115/50.1205/44.9026).
- المئين 95 لأكبر فرق قناة: **248.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
