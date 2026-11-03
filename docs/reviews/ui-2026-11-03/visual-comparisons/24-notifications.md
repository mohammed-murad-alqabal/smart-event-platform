# مقارنة مرئية — الشاشة 24: الإشعارات

- **الحالة:** rendered
- **صفحة الإنتاج:** `NotificationsPage` من `lib/features/design/presentation/pages/live_design_pages.dart`
- **الاختبار:** `test/visual_comparisons/screen_24_golden_test.dart`
- **Viewport:** 390×844 logical/physical pixels، `devicePixelRatio=1.0`
- **الخطوط:** حُمّلت عبر `test/helpers/load_app_fonts.dart`
- **Fixture:** ستة `TicketModel` وستة `Event` محلية صريحة، مع overrides لموفري `currentTicketsProvider` و`ticketEventProvider`؛ لا توجد كاميرا أو أذونات مصطنعة.
- **المرجع:** `design/ui/assets/screens/24-notifications.png` بحجم 1440×2560.
- **التحويل:** قص ثابت بصندوق PIL `(184,154,1258,2476)` (يسار، أعلى، يمين، أسفل)، ثم إعادة حجم إلى 390×844.
- **التشغيل:** نجح `flutter test ... --update-goldens` ثم نجح التشغيل الثاني بدون `--update-goldens`.
- **المقارنة:** المرجع يساراً وFlutter يميناً في `comparisons/screen_24_reference_vs_flutter.png`.
- **Different pixels:** 95.6441% (أي فرق قناة لونية > 0).
- **Different pixels (threshold > 10):** 40.0358%.
- **MAE:** 49.6030 على مقياس 0–255.

## الفروق الرئيسية

1. صفحة Flutter تعرض رأس `DesignHeader` بشعار المنصة وعنواناً أخضر داكناً، بينما المرجع يعرض اسم الحساب ورأساً أخضر مع بنية مختلفة.
2. Flutter يعرض بطاقات تذكير موحدة مشتقة من التذاكر المحلية، بينما المرجع يعرض ستة أنواع إشعارات متنوعة بأيقونات وألوان ونقاط unread.
3. صفحة Flutter الحالية لا تركب شريط التنقل السفلي الموجود في المرجع.
4. تخطيط البطاقات والمسافات والنصوص الزمنية في Flutter تختلف عن المرجع؛ هذه مقارنة صادقة للتنفيذ الحالي وليست ادعاءً بتطابق التصميم.
