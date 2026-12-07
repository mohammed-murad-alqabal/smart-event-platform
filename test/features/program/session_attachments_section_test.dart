import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/features/program/domain/entities/session_attachment.dart';
import '../../../lib/features/program/presentation/widgets/session_attachments_section.dart';

void main() {
  testWidgets('يعرض حالة عدم وجود مرفقات محلية دون أي خيار سحابي', (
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
            body: SingleChildScrollView(
              child: SessionAttachmentsSection(
                eventId: 'event-1',
                sessionId: 'session-1',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('مواد الجلسة'));
    await tester.pumpAndSettle();

    expect(find.text('ملفات محفوظة على هذا الجهاز'), findsOneWidget);
    expect(
      find.text('لا توجد ملفات لهذه الجلسة على هذا الجهاز.'),
      findsOneWidget,
    );
    expect(find.textContaining('سحاب'), findsNothing);
    expect(find.textContaining('تنزيل'), findsNothing);
  });

  testWidgets('يعرض المرفق المحلي ووسيلة فتحه دون طلب من شبكة', (tester) async {
    final attachment = SessionAttachment(
      id: 'local-copy',
      sessionId: 'session-1',
      fileName: 'agenda.pdf',
      extension: 'pdf',
      mimeType: 'application/pdf',
      sizeBytes: 64,
      sha256: List.filled(64, 'a').join(),
      createdAt: DateTime.utc(2026),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionAttachmentsProvider('session-1')
              .overrideWith((ref) async => [attachment]),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SessionAttachmentsSection(
                eventId: 'event-1',
                sessionId: 'session-1',
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('مواد الجلسة'));
    await tester.pumpAndSettle();

    expect(find.text('agenda.pdf'), findsOneWidget);
    expect(find.byTooltip('فتح الملف'), findsOneWidget);
    expect(find.textContaining('سحاب'), findsNothing);
    expect(find.textContaining('إعادة تنزيل'), findsNothing);
  });
}
