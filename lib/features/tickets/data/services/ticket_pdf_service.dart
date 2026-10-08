import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../events/domain/entities/event.dart';
import '../models/ticket_model.dart';

final class TicketPdfService {
  Future<File> export({required TicketModel ticket, Event? event}) async {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory('${base.path}/tickets');
    if (!directory.existsSync()) await directory.create(recursive: true);
    final file = File('${directory.path}/ticket_${_safe(ticket.id)}.pdf');
    final qrData = 'smart-event://ticket?nonce=${Uri.encodeComponent(ticket.qrNonce)}';
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Center(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.blueGrey)),
            child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
              pw.Text('Smart Event Platform', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 16),
              pw.Text(event?.title ?? 'Local Event Ticket', style: pw.TextStyle(fontSize: 18)),
              pw.SizedBox(height: 6),
              pw.Text(event?.location ?? 'Offline ticket'),
              pw.SizedBox(height: 18),
              pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qrData, width: 190, height: 190),
              pw.SizedBox(height: 14),
              pw.Text('Ticket: ${ticket.id}'),
              pw.Text('Status: ${ticket.status}'),
              pw.Text('Issued: ${ticket.issuedAt.toIso8601String()}'),
              pw.SizedBox(height: 12),
              pw.Text('Verify this ticket locally at the event entrance.'),
            ]),
          ),
        ),
      ),
    );
    await file.writeAsBytes(await document.save());
    return file;
  }

  String _safe(String value) => value.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
}
