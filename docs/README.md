# فهرس وثائق ما قبل التطوير

تصف هذه الوثائق النظام قبل كتابة كود Flutter، وتعمل معاً كمرجع تسليم أكاديمي قابل للمراجعة.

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

## قرارات ADR
- [ADR-0001: Offline-First وSQLite](adr/0001-offline-first-with-sqlite.md)
- [ADR-0002: الصلاحيات حسب الدور](adr/0002-role-based-access-control.md)
- [ADR-0003: تحقق تذكرة QR والحضور](adr/0003-qr-ticket-and-attendance-validation.md)
- [ADR-0004: OCR المحلي وجهات الاتصال](adr/0004-local-ocr-contact-management.md)
- [ADR-0005: تأجيل المزامنة السحابية](adr/0005-cloud-sync-deferred-to-final-phase.md)
