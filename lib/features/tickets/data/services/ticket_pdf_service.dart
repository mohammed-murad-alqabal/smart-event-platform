import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../events/domain/entities/event.dart';
import '../models/ticket_model.dart';

final class TicketBadgePdfEntry {
  const TicketBadgePdfEntry({
    required this.participantName,
    required this.ticketId,
    required this.qrNonce,
  });

  final String participantName;
  final String ticketId;
  final String qrNonce;
}

final class TicketPdfService {
  TicketPdfService({
    Future<Directory> Function()? documentsDirectory,
    Future<ByteData> Function(String assetPath)? loadAsset,
  }) : _documentsDirectory =
           documentsDirectory ?? getApplicationDocumentsDirectory,
       _loadAsset = loadAsset ?? rootBundle.load;

  final Future<Directory> Function() _documentsDirectory;
  final Future<ByteData> Function(String assetPath) _loadAsset;
  Future<_TicketPdfFonts>? _fontsFuture;

  static const int badgesPerPage = 4;
  static const _brandColor = PdfColor(0.0, 0.30, 0.30);
  static const _accentColor = PdfColor(0.89, 0.39, 0.09);
  static const _borderColor = PdfColor(0.78, 0.83, 0.83);

  /// ينشئ تذكرة PDF فردية؛ لا يضيف معلومات شخصية إلى حمولة QR.
  Future<File> export({
    required TicketModel ticket,
    Event? event,
    String? participantName,
  }) async {
    final fonts = await _fonts();
    final document = pw.Document(theme: fonts.theme);
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        textDirection: pw.TextDirection.rtl,
        build: (_) => pw.Center(
          child: pw.Container(
            width: 500,
            padding: const pw.EdgeInsets.all(28),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: _brandColor, width: 2),
              borderRadius: pw.BorderRadius.circular(18),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                _brandHeader(fonts, fontSize: 20),
                pw.SizedBox(height: 20),
                pw.Directionality(
                  textDirection: _directionFor(event?.title ?? 'تذكرة فعالية'),
                  child: pw.Text(
                    event?.title ?? 'تذكرة فعالية',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      font: fonts.bold,
                      fontSize: 20,
                      color: _brandColor,
                    ),
                  ),
                ),
                if (participantName?.trim().isNotEmpty ?? false) ...[
                  pw.SizedBox(height: 9),
                  pw.Directionality(
                    textDirection: _directionFor(participantName!.trim()),
                    child: pw.Text(
                      participantName.trim(),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(font: fonts.bold, fontSize: 18),
                    ),
                  ),
                ],
                if (event != null) ...[
                  pw.SizedBox(height: 6),
                  pw.Directionality(
                    textDirection: pw.TextDirection.ltr,
                    child: pw.Text(
                      _formatDate(event.startsAt),
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(font: fonts.regular, fontSize: 11),
                    ),
                  ),
                  pw.Directionality(
                    textDirection: _directionFor(event.displayLocation),
                    child: pw.Text(
                      event.displayLocation,
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(font: fonts.regular, fontSize: 11),
                    ),
                  ),
                ],
                pw.SizedBox(height: 22),
                pw.Center(child: _qr(ticket.qrNonce, size: 210)),
                pw.SizedBox(height: 16),
                pw.Text(
                  'رقم التذكرة',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: fonts.regular,
                    fontSize: 10,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.Directionality(
                  textDirection: pw.TextDirection.ltr,
                  child: pw.Text(
                    ticket.id,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(font: fonts.regular, fontSize: 9),
                  ),
                ),
                pw.SizedBox(height: 10),
                pw.Text(
                  'رمز QR لا يحتوي الاسم أو البريد؛ يعتمد التحقق على سجل التذكرة.',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: fonts.regular,
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final base = await _documentsDirectory();
    final directory = Directory('${base.path}/tickets');
    final file = File('${directory.path}/ticket_${_safe(ticket.id)}.pdf');
    return _writeAtomically(document, directory, file);
  }

  /// ينشئ ملف PDF واحداً للطباعة الجماعية، أربع بطاقات على كل صفحة A4.
  /// تستقبل الخدمة بياناتاً سبق تقييدها بمالك الفعالية وحالة التذكرة.
  Future<File> exportBatch({
    required Event event,
    required List<TicketBadgePdfEntry> badges,
  }) async {
    _validateBatch(event, badges);
    final fonts = await _fonts();
    final document = pw.Document(theme: fonts.theme);

    for (var start = 0; start < badges.length; start += badgesPerPage) {
      final pageEntries = badges.skip(start).take(badgesPerPage).toList();
      document.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(18),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Expanded(
                child: _badgeRow(
                  event,
                  fonts,
                  _entryAt(pageEntries, 0),
                  _entryAt(pageEntries, 1),
                ),
              ),
              pw.SizedBox(height: 9),
              pw.Expanded(
                child: _badgeRow(
                  event,
                  fonts,
                  _entryAt(pageEntries, 2),
                  _entryAt(pageEntries, 3),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final base = await _documentsDirectory();
    final directory = Directory('${base.path}/badge_batches');
    final timestamp = DateTime.now().toUtc().microsecondsSinceEpoch;
    final file = File(
      '${directory.path}/event_badges_${_safe(event.id)}_$timestamp.pdf',
    );
    return _writeAtomically(document, directory, file);
  }

  /// يفتح ملف PDF في تطبيق النظام لتمكين المعاينة والطباعة/المشاركة منه.
  Future<void> open(File file) async {
    final result = await OpenFilex.open(file.path);
    if (result.type != ResultType.done) {
      throw FileSystemException(
        result.message.isEmpty ? 'تعذر فتح ملف PDF.' : result.message,
      );
    }
  }

  Future<_TicketPdfFonts> _fonts() => _fontsFuture ??= () async {
    final regular = pw.Font.ttf(
      await _loadAsset('assets/fonts/NotoSansArabic-Regular.ttf'),
    );
    final bold = pw.Font.ttf(
      await _loadAsset('assets/fonts/NotoSansArabic-Bold.ttf'),
    );
    final latin = pw.Font.ttf(
      await _loadAsset('assets/fonts/Roboto-Regular.ttf'),
    );
    final latinBold = pw.Font.ttf(
      await _loadAsset('assets/fonts/Roboto-Bold.ttf'),
    );
    return _TicketPdfFonts(
      regular: regular,
      bold: bold,
      theme: pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        fontFallback: [latin, latinBold],
      ),
    );
  }();

  Future<File> _writeAtomically(
    pw.Document document,
    Directory directory,
    File destination,
  ) async {
    await directory.create(recursive: true);
    final temporary = File(
      '${destination.path}.${DateTime.now().toUtc().microsecondsSinceEpoch}.part',
    );
    try {
      await temporary.writeAsBytes(await document.save(), flush: true);
      return await temporary.rename(destination.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  pw.Widget _badgeRow(
    Event event,
    _TicketPdfFonts fonts,
    TicketBadgePdfEntry? first,
    TicketBadgePdfEntry? second,
  ) => pw.Row(
    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
    children: [
      pw.Expanded(
        child: first == null ? pw.SizedBox() : _badgeCard(event, fonts, first),
      ),
      pw.SizedBox(width: 9),
      pw.Expanded(
        child: second == null
            ? pw.SizedBox()
            : _badgeCard(event, fonts, second),
      ),
    ],
  );

  static TicketBadgePdfEntry? _entryAt(
    List<TicketBadgePdfEntry> entries,
    int index,
  ) => index < entries.length ? entries[index] : null;

  pw.Widget _badgeCard(
    Event event,
    _TicketPdfFonts fonts,
    TicketBadgePdfEntry badge,
  ) => pw.Container(
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: _borderColor, width: 1),
      borderRadius: pw.BorderRadius.circular(12),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        _brandHeader(fonts, fontSize: 9),
        pw.SizedBox(height: 5),
        pw.Directionality(
          textDirection: _directionFor(badge.participantName),
          child: pw.Text(
            badge.participantName.trim(),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(
              font: fonts.bold,
              fontSize: _nameFontSize(badge.participantName),
              color: _brandColor,
            ),
          ),
        ),
        pw.SizedBox(height: 4),
        pw.Directionality(
          textDirection: _directionFor(event.title),
          child: pw.Text(
            event.title,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(font: fonts.bold, fontSize: 9),
          ),
        ),
        pw.SizedBox(height: 2),
        pw.Directionality(
          textDirection: pw.TextDirection.ltr,
          child: pw.Text(
            _formatDate(event.startsAt),
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(font: fonts.regular, fontSize: 7.5),
          ),
        ),
        pw.Directionality(
          textDirection: _directionFor(event.displayLocation),
          child: pw.Text(
            event.displayLocation,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(font: fonts.regular, fontSize: 7.5),
          ),
        ),
        pw.Expanded(child: pw.Center(child: _qr(badge.qrNonce, size: 116))),
        pw.Text(
          'رقم التذكرة',
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            font: fonts.regular,
            fontSize: 7,
            color: PdfColors.grey700,
          ),
        ),
        pw.Directionality(
          textDirection: pw.TextDirection.ltr,
          child: pw.Text(
            badge.ticketId,
            textAlign: pw.TextAlign.center,
            style: pw.TextStyle(font: fonts.regular, fontSize: 7),
          ),
        ),
      ],
    ),
  );

  pw.Widget _brandHeader(_TicketPdfFonts fonts, {required double fontSize}) =>
      pw.Column(
        children: [
          pw.Directionality(
            textDirection: pw.TextDirection.ltr,
            child: pw.Text(
              'Smart Event Platform',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                font: fonts.bold,
                fontSize: fontSize,
                color: _accentColor,
              ),
            ),
          ),
          pw.SizedBox(height: 2),
          pw.Container(width: 38, height: 1.5, color: _accentColor),
        ],
      );

  pw.Widget _qr(String nonce, {required double size}) => pw.BarcodeWidget(
    barcode: pw.Barcode.qrCode(),
    data: 'smart-event://ticket?nonce=${Uri.encodeComponent(nonce)}',
    width: size,
    height: size,
    padding: const pw.EdgeInsets.all(5),
    backgroundColor: PdfColors.white,
    color: PdfColors.black,
    drawText: false,
  );

  void _validateBatch(Event event, List<TicketBadgePdfEntry> badges) {
    if (event.id.trim().isEmpty || badges.isEmpty) {
      throw ArgumentError('يلزم اختيار فعالية وتذكرة صادرة واحدة على الأقل.');
    }
    final ticketIds = <String>{};
    final nonces = <String>{};
    for (final badge in badges) {
      final name = badge.participantName.trim();
      final ticketId = badge.ticketId.trim();
      final nonce = badge.qrNonce.trim();
      if (name.isEmpty ||
          ticketId.isEmpty ||
          ticketId != badge.ticketId ||
          nonce != badge.qrNonce ||
          !_isValidNonce(nonce)) {
        throw ArgumentError(
          'تحتوي بيانات إحدى البطاقات على قيمة ناقصة أو غير صالحة.',
        );
      }
      if (!ticketIds.add(ticketId) || !nonces.add(nonce)) {
        throw ArgumentError('يجب أن تكون أرقام التذاكر ورموز QR فريدة.');
      }
    }
  }

  static bool _isValidNonce(String value) =>
      value.length >= 8 &&
      value.length <= 256 &&
      !value.contains(RegExp(r'[\s<>]'));

  static double _nameFontSize(String value) => switch (value.runes.length) {
    > 56 => 9,
    > 36 => 11,
    > 24 => 13,
    _ => 15,
  };

  static pw.TextDirection _directionFor(String value) =>
      RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]').hasMatch(value)
      ? pw.TextDirection.rtl
      : pw.TextDirection.ltr;

  static String _safe(String value) {
    final safe = value
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')
        .replaceAll(RegExp('_+'), '_');
    if (safe.isEmpty) return 'event';
    return safe.substring(0, min(safe.length, 64));
  }

  static String _formatDate(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/'
      '${value.month.toString().padLeft(2, '0')}/${value.year}';
}

final class _TicketPdfFonts {
  const _TicketPdfFonts({
    required this.regular,
    required this.bold,
    required this.theme,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.ThemeData theme;
}
