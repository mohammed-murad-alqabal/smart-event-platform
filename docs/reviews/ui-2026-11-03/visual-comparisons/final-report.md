# التقرير النهائي للمقارنة المرئية — 23 شاشة

**النتيجة التشغيلية:** جرى تشغيل اختبارات Widget الـ23 تسلسلياً باستخدام Flutter SDK المحلي، ونجحت `23/23`. الشاشة 11 جزئية لأن OCR native يتطلب جهازاً. أفاد المستخدم بأنه اختبر الكاميرا والأذونات على محاكي Android لديه؛ لم نُعد اختبارها في هذه البيئة التي لا توفر AVD/`adb`/`emulator`.

## المنهج

كل مرجع 1440×2560 قُصّ إلى منطقة الشاشة الداخلية (scaled box من `(184,120,1256,2440)` على أصل 1440×2560) ثم حُجّم بـLanczos إلى golden الاختبار. التقطت goldens على `390×844`, DPR `1.0`. حُسب فرق pixels الدقيق، وفرق pixels بسماحية 10/255، وMAE RGB. الصور الجانبية والتقارير الفردية ناتجة عن الأداة `tool/compare_visual_screens.py`.

> هذه المقاييس أدوات تشخيص لا درجات تطابق؛ اختلافات الخط/الموضع/الحواف والتصميم أو المحتوى قد تنتج نسباً عالية. لم يُجرِ هذا التقرير تعديلات تصميمية على كل شاشة، بل يوثق النتائج الفعلية.

## ملاحظة على أسماء المرجعين 01 و02

محتوى `01-splash-screen.png` هو نموذج تسجيل الدخول، ومحتوى `02-login-screen.png` هو نموذج Splash. عُكست أسماء الملفات عن صورها؛ لذلك اختبارات المقارنة موجّهة إلى `LoginPage` للشاشة 01 و`SplashPage` للشاشة 02. يجب تصحيح تسمية الأصول لاحقاً في المستودع إذا اعتمد مالك التصميم ذلك.

## سجل النتائج

| # | حالة التغطية | pixels مختلف exact | pixels مختلف tolerance 10 | MAE RGB | التقرير الفردي | الصورة الجانبية |
|---:|---|---:|---:|---:|---|---|
| 01 | rendered | 97.0321% | 47.8952% | 37.7255 | [التقرير](validated/screen-01.md) | [المقارنة](../comparisons/screen_01_reference_vs_flutter.png) |
| 02 | rendered | 99.9781% | 98.3397% | 18.7511 | [التقرير](validated/screen-02.md) | [المقارنة](../comparisons/screen_02_reference_vs_flutter.png) |
| 03 | rendered | 98.5989% | 47.9821% | 44.9953 | [التقرير](validated/screen-03.md) | [المقارنة](../comparisons/screen_03_reference_vs_flutter.png) |
| 04 | rendered | 98.4111% | 50.4320% | 56.4197 | [التقرير](validated/screen-04.md) | [المقارنة](../comparisons/screen_04_reference_vs_flutter.png) |
| 05 | rendered | 98.5691% | 56.5880% | 83.0621 | [التقرير](validated/screen-05.md) | [المقارنة](../comparisons/screen_05_reference_vs_flutter.png) |
| 06 | rendered | 98.6526% | 49.6819% | 45.1249 | [التقرير](validated/screen-06.md) | [المقارنة](../comparisons/screen_06_reference_vs_flutter.png) |
| 07 | rendered | 90.3937% | 28.5202% | 33.2994 | [التقرير](validated/screen-07.md) | [المقارنة](../comparisons/screen_07_reference_vs_flutter.png) |
| 08 | rendered | 99.0467% | 43.0550% | 55.1509 | [التقرير](validated/screen-08.md) | [المقارنة](../comparisons/screen_08_reference_vs_flutter.png) |
| 09 | rendered | 97.9578% | 38.7152% | 39.1083 | [التقرير](validated/screen-09.md) | [المقارنة](../comparisons/screen_09_reference_vs_flutter.png) |
| 10 | rendered | 95.1701% | 44.2870% | 55.6353 | [التقرير](validated/screen-10.md) | [المقارنة](../comparisons/screen_10_reference_vs_flutter.png) |
| 11 | partial | 99.8299% | 67.3022% | 75.3865 | [التقرير](validated/screen-11.md) | [المقارنة](../comparisons/screen_11_reference_vs_flutter.png) |
| 12 | rendered | 99.9787% | 80.8467% | 48.8196 | [التقرير](validated/screen-12.md) | [المقارنة](../comparisons/screen_12_reference_vs_flutter.png) |
| 13 | rendered | 97.3031% | 55.7865% | 53.1030 | [التقرير](validated/screen-13.md) | [المقارنة](../comparisons/screen_13_reference_vs_flutter.png) |
| 15 | rendered | 97.4815% | 43.9419% | 46.1842 | [التقرير](validated/screen-15.md) | [المقارنة](../comparisons/screen_15_reference_vs_flutter.png) |
| 16 | rendered | 97.6865% | 51.1332% | 44.5075 | [التقرير](validated/screen-16.md) | [المقارنة](../comparisons/screen_16_reference_vs_flutter.png) |
| 18 | rendered | 96.7217% | 40.5657% | 40.5935 | [التقرير](validated/screen-18.md) | [المقارنة](../comparisons/screen_18_reference_vs_flutter.png) |
| 19 | rendered | 98.4166% | 37.5070% | 47.3067 | [التقرير](validated/screen-19.md) | [المقارنة](../comparisons/screen_19_reference_vs_flutter.png) |
| 20 | rendered | 98.7423% | 46.4437% | 37.6892 | [التقرير](validated/screen-20.md) | [المقارنة](../comparisons/screen_20_reference_vs_flutter.png) |
| 21 | rendered | 98.9355% | 39.0078% | 46.5260 | [التقرير](validated/screen-21.md) | [المقارنة](../comparisons/screen_21_reference_vs_flutter.png) |
| 22 | rendered | 99.2250% | 47.0984% | 51.4503 | [التقرير](validated/screen-22.md) | [المقارنة](../comparisons/screen_22_reference_vs_flutter.png) |
| 23 | rendered | 94.9128% | 45.3442% | 59.0047 | [التقرير](validated/screen-23.md) | [المقارنة](../comparisons/screen_23_reference_vs_flutter.png) |
| 24 | rendered | 95.4955% | 38.9069% | 44.6308 | [التقرير](validated/screen-24.md) | [المقارنة](../comparisons/screen_24_reference_vs_flutter.png) |
| 25 | rendered | 96.5746% | 48.2616% | 53.0476 | [التقرير](validated/screen-25.md) | [المقارنة](../comparisons/screen_25_reference_vs_flutter.png) |

المتوسط الحسابي للاختلاف الدقيق: **97.6136%**؛ الوسيط: **98.4111%**. متوسط MAE: **48.5879/255**. لا يُفسر أي رقم على أنه نسبة تطابق.

## حدود الاختبار

- المقارنة عبر Flutter Widget renderer، لا محاكي Android أو جهاز حقيقي.
- البيانات/الهوية تُثبت محلياً في fixtures ولا تشمل Firebase أو شبكة حقيقية.
- QR screenshot لا يختبر فك الكاميرا أو الأذونات (اختبارها على محاكي المستخدم تأكيد مستقل). OCR لا يلتقط بطاقة فعلية ولا يثبت تشغيل Tesseract native بالعربية.
- 01/02 أصلان باسمين معكوسين؛ النتائج تتبع المحتوى الفعلي لا اسم الصورة.
- 14 و17 مستثنات من هذه الدفعة، ولهما goldens وتقارير منفصلة سابقة.
