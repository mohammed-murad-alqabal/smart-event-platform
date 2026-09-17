# Backlog وتعريف MVP

## تعريف MVP
نسخة تثبت دورة الفعالية محلياً من إنشاء الفعالية إلى التسجيل والتذكرة وQR والحضور، مع أدوار واضحة، وتقييم وتوصية محلية، دون Firebase.

| الأولوية | العنصر | التقدير | الاعتماديات | المتطلبات |
|---|---|---:|---|---|
| Must | Users/Roles والجلسة | 5 | — | FR-001, FR-002 |
| Must | Events والتواريخ والسعة والإغلاق | 8 | SQLite | FR-003..006 |
| Must | Registration وTicket PDF وQR | 8 | Events | FR-007..009 |
| Must | مسح QR والحضور | 8 | Ticket | FR-010 |
| Must | Sessions/Rooms/Speakers | 8 | Events | FR-007 |
| Must | تقييم بعد الحضور | 3 | Attendance | FR-011 |
| Must | Offline-First | مستمر | SQLite | NFR-001..003 |
| Should | OCR وجهات الاتصال | 8 | Camera | FR-013..014 |
| Should | توصيات أفضل خمس | 5 | Ratings/Sessions | FR-012 |
| Should | تقارير PDF | 5 | Attendance | FR-016 |
| Could | تبادل QR لجهات الاتصال | 3 | QR | توسعة |
| Won’t v1 | Firebase والمزامنة والإشعارات | — | MVP مكتمل | المرحلة 8 فقط |

يُراجع كل عنصر مقابل [خطة الاختبار](14-test-strategy-and-requirements-traceability.md) قبل اعتباره منجزاً.
