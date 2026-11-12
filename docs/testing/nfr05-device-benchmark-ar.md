# قياس NFR-05 على جهاز Android/iOS

يوفر `integration_test/organizer_scale_benchmark_test.dart` قياساً زمنياً على SQLite الأصلية في الجهاز، باستخدام fixture مشتركة مع اختبار FFI: 500 مشارك، 50 جلسة، 5,000 check-in، و500 تقييم. يقيس الاختبار خمسة مسارات محلية (`listAttendees`، سجل الحضور، تقرير المنظم، ملخص التشغيل، والتقرير المحلي). ينفذ 5 مرات إحماء ثم 30 عينة لكل مسار، ويحسب p50/p95 بطريقة nearest-rank. لا يضع harness حد قبول زمني؛ يجب اعتماد الحد بعد مراجعة النتائج على الجهاز المرجعي.

## المتطلبات

استخدم هاتفاً فعلياً لا محاكي: معيار العمل Android 14 أو أحدث بذاكرة 6 GiB على الأقل، أو iOS 17 أو أحدث. هذه المتطلبات لا تُفرض برمجياً: أدخل الموديل/إصدار النظام/الذاكرة يدوياً في `benchmark_device_model`، وأكّد كون الوجهة هاتفاً فعلياً بالـdefine المخصص. الاختبار يتحقق من عائلة النظام ووضع `profile` فقط، ولا يكشف المحاكيات أو الذاكرة تلقائياً. وصّل الهاتف وثبّت أدوات Flutter/Android أو Xcode المناسبة، ثم تحقق من ظهوره عبر `flutter devices`. أغلق تطبيقات القياس الثقيلة، وثبّت حالة الشحن/الحرارة قدر الإمكان. يجمع كل تشغيل 30 عينة لكل مسار؛ أعد التشغيل في جولات مستقلة عند مقارنة أجهزة/إصدارات أو عند الحاجة إلى تقدير تباين القياس.

## التشغيل

```bash
flutter pub get
flutter drive \
  --profile \
  --dart-define=use_arabic=true \
  --dart-define=benchmark_device_model="Pixel 8 (Android 14, 8 GiB)" \
  --dart-define=benchmark_physical_device_confirmed=true \
  --dart-define=benchmark_git_sha="$(git rev-parse HEAD)" \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/organizer_scale_benchmark_test.dart \
  -d <device-id>
```

لـiOS استخدم `-d <UDID>` مع الجهاز المتصل وXcode المهيأ، وحدث `benchmark_device_model` إلى الموديل والإصدار الفعليين. يتطلب الاختبار Android/iOS ووضع `profile` وتأكيداً صريحاً `benchmark_physical_device_confirmed=true`؛ لا يمكنه كشف جميع المحاكيات برمجياً، لذلك لا تمرر التأكيد إلا بعد التحقق من أن الوجهة هاتف فعلي. لا يحتاج تسجيل دخول أو Firebase: ينشئ قاعدة SQLite اختبارية باسم فريد ويحذفها في teardown الطبيعي؛ الإيقاف القسري قد يترك ملفاً يتيماً باسم فريد ولا يمس قاعدة التطبيق.

يحفظ `integration_test_driver` النتيجة في `build/integration_response_data.json` ويطبعها تحت العلامة `NFR05_BENCHMARK_JSON:` عند الوصول إلى مرحلة إنشاء التقرير؛ إذا فشل الاختبار قبلها فقد يكون ملف البيانات `null` ولا تظهر العلامة. لكل مسار تظهر العينات بالمللي ثانية وp50/p95، إلى جانب `device_model` المدخل يدوياً، والمنصة و`runtime_version_raw` (قيمة تشخيصية خام وليست إصداراً تسويقياً موحداً) ونسخة schema وSHA الكود. احتفظ بالملف مع وصف ظروف القياس قبل تغيير حد الأداء.

## حدود التفسير

اختبار FFI (`flutter test test/features/organizer/organizer_scale_test.dart`) يتحقق من صحة الحسابات وخطط الفهارس وحدود استدعاءات القراءة، لكنه ليس بديلاً عن هذا القياس الميداني ولا يمثل زمن Android/iOS. لا تُعلن عبارة «دون تباطؤ ملحوظ» قبل اختيار حد قابل للقياس، وجمع نتائج الجهاز المرجعي، ومراجعة p50/p95. لم يُشغل هذا التكامل على جهاز في بيئة التطوير الحالية؛ المتاح فيها جهاز Linux فقط.
