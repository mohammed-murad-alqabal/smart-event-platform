import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/features/program/domain/entities/cloud_session_attachment.dart';
import '../../../lib/features/program/domain/entities/session_attachment.dart';
import '../../../lib/features/program/presentation/widgets/session_attachments_section.dart';

void main() {
  testWidgets('لا يقرأ Storage حتى يضغط المشارك البحث عن مواد سحابية', (
    tester,
  ) async {
    var cloudReads = 0;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionAttachmentsProvider('session-1')
              .overrideWith((ref) async => <SessionAttachment>[]),
          cloudSessionAttachmentsProvider(('event-1', 'session-1'))
              .overrideWith((ref) async {
                cloudReads++;
                return const [];
              }),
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

    expect(cloudReads, 0);
    expect(find.text('مواد الجلسة'), findsOneWidget);
    expect(find.text('البحث عن مواد سحابية'), findsNothing);

    await tester.tap(find.text('مواد الجلسة'));
    await tester.pumpAndSettle();

    expect(cloudReads, 0);
    expect(find.text('البحث عن مواد سحابية'), findsOneWidget);

    await tester.tap(find.text('البحث عن مواد سحابية'));
    await tester.pumpAndSettle();

    expect(cloudReads, 1);
    expect(find.text('لا توجد ملفات سحابية لهذه الجلسة.'), findsOneWidget);
  });

  testWidgets('يعرض إجراء إصلاح عندما يبقى سجل SQLite والملف المحلي مفقود', (
    tester,
  ) async {
    final hash = List.filled(64, 'a').join();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionAttachmentsProvider('session-1').overrideWith(
            (ref) async => [
              SessionAttachment(
                id: 'local-copy',
                sessionId: 'session-1',
                fileName: 'agenda.pdf',
                extension: 'pdf',
                mimeType: 'application/pdf',
                sizeBytes: 64,
                sha256: hash,
                createdAt: DateTime.utc(2026),
                isAvailable: false,
              ),
            ],
          ),
          cloudSessionAttachmentsProvider(('event-1', 'session-1'))
              .overrideWith(
                (ref) async => [
                  CloudSessionAttachment(
                    eventId: 'event-1',
                    sessionId: 'session-1',
                    id: 'remote-file',
                    fileName: 'agenda.pdf',
                    extension: 'pdf',
                    mimeType: 'application/pdf',
                    sizeBytes: 64,
                    sha256: hash,
                    storagePath: 'events/event-1/session_attachments/session-1/remote-file.pdf',
                    uploadedAt: DateTime.utc(2026),
                  ),
                ],
              ),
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
    await tester.tap(find.text('البحث عن مواد سحابية'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('تنزيل إلى هذا الجهاز'), findsOneWidget);
  });

  testWidgets('تبقي إعادة التنزيل متاحة للتحقق أو إصلاح بايتات تالفة', (
    tester,
  ) async {
    final hash = List.filled(64, 'b').join();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sessionAttachmentsProvider('session-1').overrideWith(
            (ref) async => [
              SessionAttachment(
                id: 'local-copy',
                sessionId: 'session-1',
                fileName: 'agenda.pdf',
                extension: 'pdf',
                mimeType: 'application/pdf',
                sizeBytes: 64,
                sha256: hash,
                createdAt: DateTime.utc(2026),
              ),
            ],
          ),
          cloudSessionAttachmentsProvider(('event-1', 'session-1'))
              .overrideWith(
                (ref) async => [
                  CloudSessionAttachment(
                    eventId: 'event-1',
                    sessionId: 'session-1',
                    id: 'remote-file',
                    fileName: 'agenda.pdf',
                    extension: 'pdf',
                    mimeType: 'application/pdf',
                    sizeBytes: 64,
                    sha256: hash,
                    storagePath: 'events/event-1/session_attachments/session-1/remote-file.pdf',
                    uploadedAt: DateTime.utc(2026),
                  ),
                ],
              ),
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
    await tester.tap(find.text('البحث عن مواد سحابية'));
    await tester.pumpAndSettle();

    expect(
      find.byTooltip('إعادة تنزيل للتحقق أو إصلاح النسخة المحلية'),
      findsOneWidget,
    );
  });
}
