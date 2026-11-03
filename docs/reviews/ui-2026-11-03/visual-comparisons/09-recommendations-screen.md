# مقارنة مرئية — الشاشة 09: التوصيات

- **الحالة:** rendered
- **الاختبار:** `test/visual_comparisons/screen_09_golden_test.dart`
- **Viewport:** 390×844 logical pixels
- **devicePixelRatio:** 1.0
- **المرجع:** `design/ui/assets/screens/09-recommendations-screen.png` (1440×2560)
- **تحويل المرجع:** قص ثابت `(left=184, top=154, width=1258, height=2476)` ثم إعادة حجم إلى 390×844 باستخدام Lanczos.
- **المقارنة:** المرجع يساراً، Flutter يميناً في `comparisons/screen_09_reference_vs_flutter.png`.
- **اختبارات التشغيل:** نجح `flutter test ... --update-goldens`، ثم نجح التشغيل الثاني بدون `--update-goldens` (`+1: All tests passed`).
- **اختلاف البكسلات:** 99.7402% (أي بكسل ذي اختلاف RGB أكبر من 0).
- **MAE:** 148.3995 على مقياس RGB 0–255.

## الفروقات الرئيسية

1. المرجع يقدّم التصميم المستهدف، بينما Flutter يلتقط صفحة الإنتاج الحالية المعزولة ببيانات جلسات محلية صريحة؛ لذلك قد تختلف البطاقات والتفاصيل عن المرجع حسب فجوات التنفيذ المسجلة في التدقيق.
2. اختبار الصفحة يستخدم `RecommendationsPage` الإنتاجية نفسها مع override محلي لمزوّد التوصيات ومتحكم الحفظ، ولا يستخدم Firebase أو SQLite أو شبكة أو كاميرا/أذونات جهاز.
3. تم تحميل خطوط التطبيق عبر `test/helpers/load_app_fonts.dart`.
