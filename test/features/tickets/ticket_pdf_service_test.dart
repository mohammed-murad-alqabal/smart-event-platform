import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/tickets/data/models/ticket_model.dart';
import '../../../lib/features/tickets/data/services/ticket_pdf_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory outputDirectory;
  late TicketPdfService service;

  setUp(() async {
    outputDirectory = await Directory.systemTemp.createTemp(
      'smart-event-ticket-pdf-test-',
    );
    addTearDown(() async {
      if (await outputDirectory.exists()) {
        await outputDirectory.delete(recursive: true);
      }
    });
    service = TicketPdfService(documentsDirectory: () async => outputDirectory);
  });

  test('ينشئ التذكرة الفردية PDF بخط عربي واسم المشارك', () async {
    final file = await service.export(
      ticket: _ticket('ticket-individual', 'nonce-individual-123456'),
      event: _event,
      participantName: 'ليان أحمد العتيبي',
    );

    expect(await file.exists(), isTrue);
    expect(file.path, contains('/tickets/ticket_ticket-individual.pdf'));
    expect(await _isPdf(file), isTrue);
    expect(await _hasPartFile(outputDirectory), isFalse);
  });

  test('ينشئ PDF جماعياً من صفحتين لخمس بطاقات دون PII في اسم الملف', () async {
    final badges = List.generate(
      5,
      (index) => TicketBadgePdfEntry(
        participantName: 'مشارك رقم ${index + 1}',
        ticketId: 'ticket-batch-${index + 1}',
        qrNonce: 'nonce-batch-${index + 1}-0123456789',
      ),
    );
    final file = await service.exportBatch(event: _event, badges: badges);
    final pdfText = latin1.decode(await file.readAsBytes());

    expect(await file.exists(), isTrue);
    expect(file.path, contains('/badge_batches/event_badges_event-22_'));
    expect(file.path, isNot(contains('مشارك')));
    expect(file.path, isNot(contains('nonce')));
    expect(pdfText.startsWith('%PDF-'), isTrue);
    expect(RegExp(r'/Count\s+2\b').hasMatch(pdfText), isTrue);
    expect(await _hasPartFile(outputDirectory), isFalse);
  });

  test('يدعم تصدير 500 شارة محلية إلى 125 صفحة A4', () async {
    final badges = List.generate(
      500,
      (index) => TicketBadgePdfEntry(
        participantName: 'مشارك فعالية رقم ${index + 1}',
        ticketId: 'ticket-load-${index + 1}',
        qrNonce: 'nonce-load-${index + 1}-0123456789',
      ),
    );
    final file = await service.exportBatch(event: _event, badges: badges);
    final bytes = await file.readAsBytes();
    final pdfText = latin1.decode(bytes);

    expect(RegExp(r'/Count\s+125\b').hasMatch(pdfText), isTrue);
    expect(bytes.length, lessThan(12 * 1024 * 1024));
    expect(await _hasPartFile(outputDirectory), isFalse);
  });

  test('يرفض دفعة فارغة أو رموز QR قصيرة ومكررة قبل حفظ الملف', () async {
    await expectLater(
      service.exportBatch(event: _event, badges: const []),
      throwsArgumentError,
    );
    await expectLater(
      service.exportBatch(
        event: _event,
        badges: const [
          TicketBadgePdfEntry(
            participantName: 'مشارك',
            ticketId: 'ticket-short-token',
            qrNonce: 'short',
          ),
        ],
      ),
      throwsArgumentError,
    );
    await expectLater(
      service.exportBatch(
        event: _event,
        badges: const [
          TicketBadgePdfEntry(
            participantName: 'مشارك أول',
            ticketId: 'ticket-one',
            qrNonce: 'nonce-repeated-0123456789',
          ),
          TicketBadgePdfEntry(
            participantName: 'مشارك ثان',
            ticketId: 'ticket-two',
            qrNonce: 'nonce-repeated-0123456789',
          ),
        ],
      ),
      throwsArgumentError,
    );
    expect(
      await Directory('${outputDirectory.path}/badge_batches').exists(),
      isFalse,
    );
  });
}

final _event = Event(
  id: 'event-22',
  organizerId: 'organizer-1',
  title: 'ملتقى التقنية العربي',
  description: 'فعالية لاختبار PDF.',
  startsAt: DateTime.utc(2026, 12, 1, 9),
  endsAt: DateTime.utc(2026, 12, 1, 17),
  location: 'قاعة المؤتمرات',
  city: 'الرياض',
  country: 'السعودية',
  capacity: 100,
  status: 'active',
  createdAt: DateTime.utc(2026, 10, 1),
);

TicketModel _ticket(String id, String nonce) => TicketModel(
  id: id,
  registrationId: 'registration-$id',
  qrNonce: nonce,
  issuedAt: DateTime.utc(2026, 11, 1),
  status: 'issued',
);

Future<bool> _isPdf(File file) async {
  final bytes = await file
      .openRead(0, 5)
      .fold<List<int>>(<int>[], (previous, chunk) => [...previous, ...chunk]);
  return latin1.decode(bytes) == '%PDF-';
}

Future<bool> _hasPartFile(Directory directory) async =>
    (await directory.list(recursive: true).toList()).any(
      (entity) => entity.path.endsWith('.part'),
    );
