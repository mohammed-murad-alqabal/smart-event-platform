# تقرير المقارنة المرئية — الشاشة 02

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`02-login-screen.png`](../../../../../design/ui/assets/screens/02-login-screen.png).
- لقطة Flutter: [`visual_screen_02.png`](../../../../../test/goldens/visual_screen_02.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_02_reference_vs_flutter.png).
- الاختبار: [`screen_02_golden_test.dart`](../../../../../test/visual_comparisons/screen_02_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../02-login-screen.md](../../02-login-screen.md).
- ملاحظة الحالة: اسم الملف يتضمن Login، لكن محتوى الصورة هو شاشة Splash؛ الاختبار يقارن SplashPage.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **99.9781%**.
- اختلاف pixels مع سماحية 10/255: **98.3397%**.
- MAE لقنوات RGB (0–255): **18.7511** (R/G/B: 17.0881/22.6085/16.5567).
- المئين 95 لأكبر فرق قناة: **168.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
