# مخططات التسلسل للحالات الحرجة

## التسجيل وإصدار التذكرة

```mermaid
sequenceDiagram
  actor P as المشارك
  participant UI as واجهة التسجيل
  participant UC as RegisterForEvent
  participant E as EventRepository
  participant R as RegistrationRepository
  participant T as TicketRepository
  participant DB as SQLite
  P->>UI: اختيار فعالية وإرسال التسجيل
  UI->>UC: execute(eventId, userId)
  UC->>E: findById(eventId)
  E->>DB: SELECT event
  DB-->>E: Event
  UC->>R: findForUser(eventId, userId)
  R->>DB: SELECT registration
  DB-->>R: لا يوجد سجل
  UC->>DB: BEGIN
  UC->>R: save(registration)
  R->>DB: INSERT registration
  UC->>T: save(ticket)
  T->>DB: INSERT ticket + nonce
  UC->>DB: COMMIT
  UI-->>P: نجاح وفتح التذكرة
```

## مسح QR وتسجيل الحضور

```mermaid
sequenceDiagram
  actor O as المنظم
  participant UI as ماسح QR
  participant UC as CheckInAttendee
  participant T as TicketRepository
  participant R as RegistrationRepository
  participant A as AttendanceRepository
  participant DB as SQLite
  O->>UI: مسح nonce
  UI->>UC: execute(nonce, sessionId)
  UC->>T: findByQrNonce(nonce)
  T->>DB: SELECT ticket
  DB-->>T: Ticket
  UC->>R: findByTicket(ticket.registrationId)
  R->>DB: SELECT registration
  UC->>A: findForTicket(ticket.id, sessionId)
  A->>DB: SELECT attendance
  alt سجل سابق
    UI-->>O: رفض التكرار
  else صالح وغير مستخدم
    UC->>DB: BEGIN
    UC->>A: checkIn(attendance)
    A->>DB: INSERT attendance
    UC->>T: markUsed(ticket.id)
    T->>DB: UPDATE ticket status
    UC->>DB: COMMIT
    UI-->>O: نجاح الحضور
  end
```

## تقييم الجلسة

```mermaid
sequenceDiagram
  actor P as المشارك
  participant UC as RateSession
  participant A as AttendanceRepository
  participant R as RatingRepository
  participant DB as SQLite
  P->>UC: تقييم الجلسة
  UC->>A: تحقق من حضور المستخدم
  A->>DB: JOIN ticket, registration, attendance
  DB-->>A: نتيجة الحضور
  UC->>R: findForUser(userId, sessionId)
  R->>DB: SELECT rating
  alt لا حضور أو تقييم سابق
    UC-->>P: رفض مع السبب
  else صالح
    R->>DB: INSERT rating
    UC-->>P: حفظ محلي ناجح
  end
```

## شروط الاتساق

لا تنفذ الواجهة `INSERT` مباشرة. تمر كل عملية عبر حالة استخدام تتحقق من القاعدة قبل الحفظ، ثم تعتمد قيود SQLite كخط دفاع ثانٍ.

## المراجع

[1]: 07-use-cases.md "حالات الاستخدام"
[2]: 08-process-flows.md "تدفقات العمليات"
[3]: 14-test-strategy-and-requirements-traceability.md "خطة الاختبار والتتبع"
