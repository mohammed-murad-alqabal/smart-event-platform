# مقارنة مرئية — الشاشة 04: الملف الشخصي

- **screen_id:** `04-profile-screen`
- **الحالة:** `blocked`
- **اختبار:** `test/visual_comparisons/screen_04_golden_test.dart`
- **المرجع:** `design/ui/assets/screens/04-profile-screen.png` (1440×2560)
- **التحويل المخطط للمرجع:** قص ثابت `(184,154,1258,2476)` ثم إعادة الحجم إلى `390×844`، مع وضع المرجع يساراً وFlutter يميناً.

## ما تم إنجازه

أُضيف اختبار Widget golden مستقل يستخدم `ProfilePage` الإنتاجية من `live_design_pages.dart`، وfixture محلية صريحة للمستخدم (`محمد مراد`، البريد والهاتف والدور وتاريخ الإنشاء)، ويحمّل الخطوط عبر `test/helpers/load_app_fonts.dart`. يضبط الاختبار viewport إلى `390×844` و`devicePixelRatio=1.0`، ويعزل مزوّدي `currentUserProvider` و`authControllerProvider` ببيانات fixture دون تعديل أي مصدر إنتاج أو helper مشترك.

## سبب الحجب

تعذر تشغيل الاختبار مرتين (`--update-goldens` ثم بدونها) لأن بيئة التنفيذ لا تحتوي على Flutter أو Dart؛ أمر `flutter --version` أعاد `flutter: command not found`. لذلك لم يتم إنتاج golden أو comparison PNG، ولم تُحسب نسبة اختلاف pixels أو MAE. لا توجد نتيجة rendered يمكن الادعاء بها.

- **golden:** لم يُنتج بسبب الحجب.
- **comparison:** لم تُنتج بسبب الحجب.
- **different pixels %:** `-1`
- **MAE:** غير محسوب.
- **key differences:** لا يمكن قياس الفروقات آلياً. وبحسب التدقيق المرئي السابق فقط، صفحة الإنتاج الحالية تختلف بنيوياً عن المرجع في الرأس/السهم، الهوية والشارة، الإحصاءات والاهتمامات، بطاقة التفضيلات وزر الحفظ، والتنقل السفلي؛ هذه ملاحظات تدقيق وليست نتيجة مقارنة بكسلية.
