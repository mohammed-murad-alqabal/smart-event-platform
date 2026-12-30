# فهرس وثائق المشروع

تجمع هذه الوثائق متطلبات النظام وقراراته ومراجعاته. القرار التشغيلي الحالي هو تطبيق Flutter محلي على جهاز واحد، وقاعدة SQLite مشتركة كمصدر الحقيقة، دون اتصال بخدمات سحابية. الوثائق التي تصف Firebase أو المزامنة أو كتالوج الإنترنت محفوظة كسجل تاريخي للقرارات السابقة ولا تمثل البنية أو تعليمات التشغيل الحالية؛ راجع [ADR-0007](adr/0007-local-only-single-device.md) و[دليل المعمارية الحالي](11-architecture-and-technology-decisions.md).

| الرقم | الوثيقة | الغرض |
|---|---|---|
| 01 | [ميثاق المشروع](01-project-charter.md) | المشكلة والأهداف والقيود |
| 02 | [الرؤية والنطاق](02-vision-and-scope.md) | الحدود المرحلية وما هو مؤجل |
| 03 | [أصحاب المصلحة والأدوار](03-stakeholders-and-roles.md) | الصلاحيات والفصل بين الأدوار |
| 04 | [متطلبات الأعمال](04-business-requirements.md) | النتائج التجارية والأكاديمية |
| 05 | [مواصفة المتطلبات](05-software-requirements-specification.md) | المتطلبات القابلة للاختبار |
| 06 | [قصص المستخدم ومعايير القبول](06-user-stories-and-acceptance-criteria.md) | منظور المستخدم والتتبع |
| 07 | [حالات الاستخدام](07-use-cases.md) | المسارات الحرجة |
| 08 | [تدفقات العمليات](08-process-flows.md) | التدفقات ورسوم Mermaid |
| 09 | [المعلومات والواجهة](09-information-architecture-and-ui-guidelines.md) | IA وRTL وإرشادات التصميم |
| 10 | [نموذج البيانات](10-data-model-and-data-dictionary.md) | SQLite والكيانات والقيود |
| 11 | [المعمارية والقرارات](11-architecture-and-technology-decisions.md) | الطبقات والتقنيات |
| 12 | [الأمن والخصوصية](12-security-privacy-and-permissions.md) | الضوابط والاحتفاظ |
| 13 | [الجودة والمتطلبات غير الوظيفية](13-quality-attributes-and-nonfunctional-requirements.md) | المقاييس والاعتمادية |
| 14 | [خطة الاختبار والتتبع](14-test-strategy-and-requirements-traceability.md) | الاختبارات ومصفوفة التغطية |
| 15 | [سجل المخاطر](15-risk-register.md) | المخاطر والتخفيف |
| 16 | [خارطة الطريق](16-roadmap-and-eight-phase-plan.md) | ثماني مراحل مرتبة |
| 17 | [Backlog وMVP](17-backlog-and-mvp-definition.md) | الأولويات والاعتماديات |
| 18 | [المسرد](18-glossary.md) | المصطلحات |
| 19 | [تدقيق الجاهزية](19-pre-development-readiness-audit.md) | الفجوات وقرار الانتقال |
| 20 | [المخطط الأصلي والمعمارية](20-system-blueprint-and-architecture.md) | الحدود وحقن الاعتمادات ودورة التشغيل |
| 21 | [مخططات التسلسل](21-sequence-diagrams.md) | التسجيل وQR والتقييم |
| 22 | [مواصفات الشاشات](22-ui-screen-specification.md) | الشاشات وحالات العرض وقواعد RTL |
| 23 | [مصفوفة الصلاحيات والحالات](23-rbac-domain-state-matrix.md) | RBAC وانتقالات المجال |
| 24 | [دورة حياة البيانات](24-data-lifecycle-and-migration-plan.md) | schema وmigrations والنسخ المحلي |
| 25 | [كتالوج القبول](25-acceptance-test-catalog.md) | حالات الاختبار ومعايير الخروج |
| 26 | [خطة الانتقال إلى التطوير](26-development-readiness-plan.md) | حزم التنفيذ وDefinition of Done |
| 27 | [نموذج التشغيل والتحليل](27-product-operating-model-and-swot.md) | Personas وSWOT والسيناريوهات |
| 28 | [مطابقة تصاميم الواجهات مع التنفيذ](28-ui-implementation-mapping.md) | ربط الشاشات الخمس والعشرين بكود Flutter |
| 29 | [خدمات الكاميرا وQR وOCR](29-device-services-camera-qr-ocr.md) | منطق الجهاز والاختبارات وحدود المنصات |
| 30 | [دليل Firebase Auth وFirestore — تاريخي وغير مستخدم](firebase-auth-firestore-integration-guide-ar.md) | سجل إعداد سابق؛ ليس جزءاً من تشغيل التطبيق الحالي |
| 31 | [مواصفة مزامنة الخلفية NFR-06 — تاريخية وغير مستخدمة](testing/nfr06-background-sync-ar.md) | مواصفة قديمة؛ التطبيق الحالي لا يشغل مزامنة خلفية |
| 32 | [تقرير الفحص الميداني الأولي — Android](testing/physical-device-test-report-20261115-ar.md) | تسجيل smoke test محدود لإقلاع Android/SQLite وحدود قبوله |
| 33 | [الأهداف والمتطلبات الشاملة للنظام](33-system-goals-and-requirements-reference-ar.md) | مرجع موحد للأهداف والمتطلبات الوظيفية وغير الوظيفية والمكدس التقني المصدر |

## المخططات القابلة لإعادة الاستخدام

توجد مصادر Mermaid ومعايناتها في [مجلد المخططات](../diagrams/README.md)، وتشمل المعمارية، وتسلسل التسجيل، وتنقل الأدوار.

## حزمة التصميم

توجد [حزمة تصميم الواجهات](../design/ui/README.md) خارج مجلد الوثائق لأنها تحتوي على المصدر الأصلي والأصول البصرية ونسخة PDF، مع إبقاء مواصفات الواجهة العامة في الوثيقة رقم 22.

## قرارات ADR
- [ADR-0001: Offline-First وSQLite](adr/0001-offline-first-with-sqlite.md)
- [ADR-0002: الصلاحيات حسب الدور](adr/0002-role-based-access-control.md)
- [ADR-0003: تحقق تذكرة QR والحضور](adr/0003-qr-ticket-and-attendance-validation.md)
- [ADR-0004: OCR المحلي وجهات الاتصال](adr/0004-local-ocr-contact-management.md)
- [ADR-0005: تأجيل المزامنة — تاريخي](adr/0005-cloud-sync-deferred-to-final-phase.md)
- [ADR-0007: تشغيل محلي على جهاز واحد — القرار الحالي](adr/0007-local-only-single-device.md)

## تقارير المراجعة
- [تقرير التدقيق الشامل — 30 سبتمبر 2026](reviews/2026-09-30-comprehensive-audit-ar.md) | نتائج التحقق، المخاطر، وخطة الجاهزية التالية
- [تقرير التدقيق الهندسي والتنفيذ — 2 نوفمبر 2026](reviews/2026-11-02-comprehensive-audit-ar.md) | فجوات الشاشات، التغييرات المنفذة، الاختبارات وحدود الإصدار
- [ملخص لقطة الإصدار بعد PR #11 — 14 نوفمبر 2026](reviews/2026-11-14-release-summary-after-pr-11-ar.md) | وصف تاريخي للشجرة عند `15a58ee`، لا يمثل حالة main الحالية
