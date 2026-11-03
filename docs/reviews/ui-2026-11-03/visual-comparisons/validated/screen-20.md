# تقرير المقارنة المرئية — الشاشة 20

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`20-export-reports.png`](../../../../../design/ui/assets/screens/20-export-reports.png).
- لقطة Flutter: [`visual_screen_20.png`](../../../../../test/goldens/visual_screen_20.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_20_reference_vs_flutter.png).
- الاختبار: [`screen_20_golden_test.dart`](../../../../../test/visual_comparisons/screen_20_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../20-export-reports.md](../../20-export-reports.md).
- ملاحظة الحالة: التقاط ثابت من صفحة الإنتاج باستخدام fixture محلي؛ ليس اختبار جهاز Android.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **98.7423%**.
- اختلاف pixels مع سماحية 10/255: **46.4437%**.
- MAE لقنوات RGB (0–255): **37.6892** (R/G/B: 34.4580/37.6831/40.9264).
- المئين 95 لأكبر فرق قناة: **247.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
