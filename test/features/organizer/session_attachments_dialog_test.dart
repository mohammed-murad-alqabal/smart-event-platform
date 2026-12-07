import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/features/organizer/presentation/widgets/session_attachments_dialog.dart';
import '../../../lib/features/program/domain/entities/session_attachment.dart';

void main() {
  testWidgets('يعرض نطاق تخزين مواد الجلسة محلياً دون أي موافقة سحابية', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionAttachmentsProvider('session-1')
              .overrideWith((ref) async => <SessionAttachment>[]),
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

    expect(find.text('مواد الجلسة'), findsOneWidget);
    expect(
      find.textContaining('تحفظ الملفات داخل مساحة التطبيق على هذا الجهاز فقط'),
      findsOneWidget,
    );
    expect(
      find.text('لم تُضف ملفات لهذه الجلسة على هذا الجهاز بعد.'),
      findsOneWidget,
    );
    expect(find.text('إضافة ملف من الجهاز'), findsOneWidget);
    expect(find.textContaining('موافقة سحابية'), findsNothing);
    expect(find.textContaining('Firestore'), findsNothing);
  });
}
