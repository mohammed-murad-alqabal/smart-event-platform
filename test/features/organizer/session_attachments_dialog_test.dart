import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/features/organizer/presentation/widgets/session_attachments_dialog.dart';
import '../../../lib/features/program/domain/entities/cloud_session_attachment.dart';
import '../../../lib/features/program/domain/entities/session_attachment.dart';

void main() {
  testWidgets('يعرض نطاق consent ثم يطلب تأكيداً مستقلاً قبل التفعيل', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionAttachmentsProvider('session-1')
              .overrideWith((ref) async => <SessionAttachment>[]),
          sessionAttachmentCloudConsentProvider('event-1').overrideWith(
            (ref) async =>
                const AttachmentCloudConsent(available: true, enabled: false),
          ),
          cloudSessionAttachmentsProvider(('event-1', 'session-1'))
              .overrideWith((ref) async => <CloudSessionAttachment>[]),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SessionAttachmentsDialog(
              eventId: 'event-1',
              sessionId: 'session-1',
              sessionTitle: 'جلسة اختبار',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('موافقة سحابية لهذه الفعالية'), findsOneWidget);
    expect(
      find.text(
        'كل مسجل فعّال يرى اسم/نوع/حجم ملفات الجلسات ويمكنه تنزيلها؛ الرفع لكل ملف يدوي.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('موافقة سحابية لهذه الفعالية'));
    await tester.pumpAndSettle();

    expect(find.text('مشاركة مواد الفعالية سحابياً؟'), findsOneWidget);
    expect(find.text('أوافق وأفعّل'), findsOneWidget);
    expect(
      find.textContaining('نسخة محلية لا يمكن سحبها لاحقاً'),
      findsOneWidget,
    );
    expect(
      find.textContaining('قد يتضمن اسم الملف بيانات شخصية'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'الحذف الخادمي الصريح لسجل الفعالية يطلق purge مع إعادة المحاولة',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('يعمل التنظيف المجدول يومياً عند 02:00 UTC'),
      findsOneWidget,
    );
    expect(
      find.textContaining('حذف الفعالية من التطبيق يلغي النشر ويسحب الموافقة'),
      findsOneWidget,
    );
  });
}
