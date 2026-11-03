# تقرير المقارنة المرئية — الشاشة 01

- الحالة: **rendered** (Widget renderer؛ لا يعني التطابق).
- النموذج: [`01-splash-screen.png`](../../../../../design/ui/assets/screens/01-splash-screen.png).
- لقطة Flutter: [`visual_screen_01.png`](../../../../../test/goldens/visual_screen_01.png).
- المقارنة الجانبية: [فتح الصورة](../../comparisons/screen_01_reference_vs_flutter.png).
- الاختبار: [`screen_01_golden_test.dart`](../../../../../test/visual_comparisons/screen_01_golden_test.dart).
- تدقيق الفجوات الوظيفية/البصرية السابق: [../../01-splash-screen.md](../../01-splash-screen.md).
- ملاحظة الحالة: اسم الملف يتضمن Splash، لكن محتوى الصورة هو شاشة تسجيل الدخول؛ الاختبار يقارن LoginPage.

## القياس

- اختلاف pixels الدقيق بعد القص/التحجيم: **97.0321%**.
- اختلاف pixels مع سماحية 10/255: **47.8952%**.
- MAE لقنوات RGB (0–255): **37.7255** (R/G/B: 38.4849/37.2829/37.4089).
- المئين 95 لأكبر فرق قناة: **253.0/255**.
- viewport: `390×844`, devicePixelRatio `1.0`؛ crop المرجع: `(184, 120, 1256, 2440)` ثم Lanczos resize.

هذه مقاييس اختلاف صور وليست similarity score؛ لا تكفي وحدها لإثبات المطابقة. لم يُستخدم Android emulator أو كاميرا حقيقية.
