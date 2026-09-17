# نموذج البيانات وقاموسها

## العلاقات
```mermaid
erDiagram
 USERS ||--o{ REGISTRATIONS : creates
 EVENTS ||--o{ REGISTRATIONS : receives
 REGISTRATIONS ||--|| TICKETS : issues
 TICKETS ||--o{ ATTENDANCE : validates
 EVENTS ||--o{ SESSIONS : contains
 ROOMS ||--o{ SESSIONS : hosts
 SPEAKERS ||--o{ SESSIONS : presents
 USERS ||--o{ SESSION_RATINGS : writes
 SESSIONS ||--o{ SESSION_RATINGS : receives
 USERS ||--o{ SAVED_SESSIONS : saves
 USERS ||--o{ BUSINESS_CONTACTS : owns
```

## الجداول والقيود
| الكيان | الحقول الأساسية | القيود |
|---|---|---|
| Users | id, name, email, role, created_at | email فريد، role من القيم الثلاث |
| Events | id, organizer_id, title, starts_at, ends_at, registration_closes_at, location, capacity, status | capacity موجب، النهاية بعد البداية |
| Registrations | id, event_id, user_id, created_at | UNIQUE(event_id,user_id) |
| Tickets | id, registration_id, qr_nonce, issued_at, status | registration فريد، nonce فريد |
| Attendance | id, ticket_id, session_id, checked_in_at | UNIQUE(ticket_id,session_id) |
| Rooms | id, event_id, name, capacity | الاسم فريد داخل الفعالية |
| Speakers | id, event_id, name, bio | event_id مطلوب |
| Sessions | id, event_id, room_id, speaker_id, title, starts_at, ends_at | وقت صالح، room ضمن الفعالية |
| SavedSessions | id, user_id, session_id, saved_at | UNIQUE(user_id,session_id) |
| SessionRatings | id, user_id, session_id, stars, rated_at | UNIQUE(user_id,session_id)، stars من 1 إلى 5 |
| BusinessContacts | id, owner_id, name, company, email, phone, source, consented_at | owner مطلوب وموافقة قبل الاحتفاظ |

تستخدم الفهارس على event_id وuser_id وqr_nonce والتواريخ. QR ليس نصاً موثوقاً بذاته؛ لا يقبل إلا بعد البحث في Ticket والتحقق من التسجيل والفعالية وحالة الاستخدام.
