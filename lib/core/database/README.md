# طبقة SQLite المحلية

`SqfliteLocalDatabase` هي مصدر الحقيقة في الإصدار المحلي. تستدعي `open()` مرة واحدة عند بدء التطبيق، ثم تستخدم عمليات `insert`, `query`, `findById`, `update`, و`delete`. يجب إغلاق القاعدة عند انتهاء دورة التطبيق المناسبة.

## قواعد الاستخدام

- استخدم `findById` بعد قراءة QR للتحقق من سجل التذكرة، ولا تثق في نص QR وحده.
- استخدم `transaction` عند تنفيذ عملية متعددة الجداول، مثل إنشاء `Registration` ثم `Ticket`.
- تعتمد القيود الفريدة على SQLite لمنع التسجيل أو التقييم أو الحفظ المكرر.
- تحفظ التواريخ بصيغة ISO-8601، وتتم مقارنة موعد إغلاق التسجيل في منطق المجال.
- لا توجد استدعاءات شبكة أو Firebase في هذه الطبقة.
- كل تغيير مخطط قاعدة البيانات يضاف إلى `DatabaseMigrations` بصورة غير مدمرة.

## مثال تسجيل ذري

```dart
await database.transaction((tx) async {
  await tx.insert('registrations', registrationValues);
  await tx.insert('tickets', ticketValues);
});
```

إذا فشلت عملية الإدراج الثانية، يتراجع SQLite عن العملية كاملة ولا يبقى تسجيل بلا تذكرة.
