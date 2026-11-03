import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:image/image.dart' as image_lib;
import 'package:path/path.dart' as path_lib;
import 'package:path_provider/path_provider.dart';

final class BusinessCardDraft {
  const BusinessCardDraft({
    required this.name,
    required this.company,
    required this.email,
    required this.phone,
    required this.rawText,
  });

  final String name;
  final String company;
  final String email;
  final String phone;
  final String rawText;
}

typedef BusinessCardOcrRunner = Future<String> Function(
  String imagePath, {
  required String language,
  required Map<String, String> args,
});
typedef BusinessCardTempDirectoryProvider = Future<Directory> Function();

/// Converts a camera image to a corrected, moderately sized PNG, then runs
/// local Tesseract with Arabic and English recognition data.
///
/// The original capture is never changed. [runner] and [tempDirectoryProvider]
/// are injectable so image preparation and cleanup can be tested without a
/// native OCR platform.
final class BusinessCardOcrService {
  BusinessCardOcrService({
    BusinessCardOcrRunner? runner,
    BusinessCardTempDirectoryProvider? tempDirectoryProvider,
  }) : _runner = runner ?? _runTesseract,
       _tempDirectoryProvider = tempDirectoryProvider ?? getTemporaryDirectory;

  final BusinessCardOcrRunner _runner;
  final BusinessCardTempDirectoryProvider _tempDirectoryProvider;

  static const Map<String, String> fullCardOcrArgs = {
    'psm': '11',
    'preserve_interword_spaces': '1',
    // The Android engine is reused. Reinitialize once per card so field-pass
    // whitelists from the previous image cannot leak into this full-card pass.
    'reset_engine': '1',
  };

  static const Map<String, String> emailOcrArgs = {
    'psm': '11',
    'preserve_interword_spaces': '1',
    'tessedit_char_whitelist': "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789@._%+-!#\$&'*=/ ?^_`{|}~",
    'load_system_dawg': 'false',
    'load_freq_dawg': 'false',
  };

  static const Map<String, String> phoneOcrArgs = {
    'psm': '11',
    'preserve_interword_spaces': '1',
    'tessedit_char_whitelist': '0123456789٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹+()-.٬، ',
    'load_system_dawg': 'false',
    'load_freq_dawg': 'false',
  };

  static int _temporaryFileSequence = 0;

  Future<BusinessCardDraft> recognizeFile(String imagePath) async {
    final source = File(imagePath);
    if (!await source.exists()) {
      throw FileSystemException('لم يتم العثور على صورة البطاقة.', imagePath);
    }

    final directory = await _tempDirectoryProvider();
    await directory.create(recursive: true);
    final sequence = _temporaryFileSequence++;
    final processedFile = File(
      path_lib.join(
        directory.path,
        'smart_event_card_${DateTime.now().microsecondsSinceEpoch}_$sequence.png',
      ),
    );

    try {
      final inputBytes = await source.readAsBytes();
      final processedBytes = await compute(_preprocessImageBytes, inputBytes);
      await processedFile.writeAsBytes(processedBytes, flush: true);
      final recognizedText = await _runner(
        processedFile.path,
        language: 'ara+eng',
        args: fullCardOcrArgs,
      );
      if (recognizedText.trim().isEmpty) {
        throw const BusinessCardOcrException(
          'لم يُعثر على نص واضح. قرّب البطاقة، حسّن الإضاءة، أو أدخل البيانات يدوياً.',
        );
      }
      final emailText = await _runOptionalPass(
        processedFile.path,
        language: 'eng',
        args: emailOcrArgs,
      );
      final phoneText = await _runOptionalPass(
        processedFile.path,
        language: 'ara+eng',
        args: phoneOcrArgs,
      );
      return extractFields(
        recognizedText,
        emailText: emailText,
        phoneText: phoneText,
      );
    } finally {
      if (await processedFile.exists()) {
        await processedFile.delete();
      }
    }
  }

  Future<String> _runOptionalPass(
    String imagePath, {
    required String language,
    required Map<String, String> args,
  }) async {
    try {
      return await _runner(imagePath, language: language, args: args);
    } catch (_) {
      // Field-specific recognition is an enhancement; retain fields from the
      // successful full-card pass if a secondary native call fails.
      return '';
    }
  }

  static Future<String> _runTesseract(
    String imagePath, {
    required String language,
    required Map<String, String> args,
  }) => FlutterTesseractOcr.extractText(
    imagePath,
    language: language,
    args: args,
  );

  /// Normalizes photo orientation, scales unusually small/large captures, and
  /// writes PNG bytes. It deliberately avoids forced binarization/grayscale:
  /// colored card text can lose contrast, and Tesseract already preprocesses
  /// the image internally.
  static Uint8List preprocessImageBytes(Uint8List bytes) =>
      _preprocessImageBytes(bytes);

  /// Cleans invisible direction controls and spacing for display without
  /// rewriting Arabic letters, hamza, or vowel marks.
  static String normalizeDisplayText(String value) => value
      .replaceAll(
        RegExp('[\\u061C\\u200B-\\u200F\\u202A-\\u202E\\u2066-\\u2069\\uFEFF]'),
        '',
      )
      .replaceAll('\u0640', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// Converts Arabic-Indic and Persian digits to ASCII digits for parsing.
  static String normalizeDigits(String value) => String.fromCharCodes(
    value.runes.map((rune) {
      if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660 + 0x30;
      if (rune >= 0x06F0 && rune <= 0x06F9) return rune - 0x06F0 + 0x30;
      return rune;
    }),
  );

  /// Produces a comparison-friendly phone string. It preserves a leading +,
  /// changes international 00 to +, and never guesses a country calling code.
  static String normalizePhoneNumber(String value) {
    final ascii = normalizeDigits(normalizeDisplayText(value));
    final compact = ascii.replaceAll(RegExp(r'[^0-9+]'), '');
    if (compact.startsWith('00')) {
      return '+${compact.substring(2).replaceAll('+', '')}';
    }
    if (compact.startsWith('+')) {
      return '+${compact.substring(1).replaceAll('+', '')}';
    }
    return compact.replaceAll('+', '');
  }

  /// Extracts likely fields conservatively. The OCR text remains available in
  /// [BusinessCardDraft.rawText], and the UI still asks the user to review it.
  static BusinessCardDraft extractFields(
    String rawText, {
    String emailText = '',
    String phoneText = '',
  }) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map(normalizeDisplayText)
        .where((line) => line.isNotEmpty)
        .toList(growable: false);

    final emailPattern = RegExp(
      r'[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}',
      caseSensitive: false,
    );
    final email =
        _findEmail(emailText, emailPattern) ??
        _findEmail(rawText, emailPattern) ??
        '';
    final supplementalPhoneLines = phoneText
        .split(RegExp(r'\r?\n'))
        .map(normalizeDisplayText)
        .where((line) => line.isNotEmpty)
        .toList(growable: false);
    final phoneCandidate =
        _findPhone(lines) ?? _findPhone(supplementalPhoneLines);

    final candidates = <String>[];
    for (final line in lines) {
      var candidate = line.replaceAll(emailPattern, ' ');
      if (phoneCandidate != null && line == phoneCandidate.sourceLine) {
        candidate = normalizeDigits(candidate)
            .replaceAll(_phoneLabelPattern, ' ')
            .replaceAll(_phonePattern, ' ')
            .replaceAll(RegExp(r'^[\s:：,;،.()\-]+|[\s:：,;،.()\-]+$'), '');
      }
      candidate = normalizeDisplayText(candidate);
      if (candidate.isNotEmpty && !candidate.contains('@')) {
        candidates.add(candidate);
      }
    }

    return BusinessCardDraft(
      name: candidates.isNotEmpty ? candidates.first : '',
      company: candidates.length > 1 ? candidates[1] : '',
      email: email,
      phone: phoneCandidate?.number ?? '',
      rawText: rawText,
    );
  }

  static String? _findEmail(String text, RegExp emailPattern) {
    for (final line in text.split(RegExp(r'\r?\n'))) {
      // Narrow email OCR can insert spaces around punctuation or split an
      // address into adjacent tokens. Remove spacing only within that line.
      final compactLine = line.replaceAll(RegExp(r'\s+'), '');
      final match = emailPattern.firstMatch(compactLine);
      if (match != null) return match.group(0)?.toLowerCase();
    }
    return null;
  }

  static final RegExp _phoneLabelPattern = RegExp(
    r'\b(?:phone|mobile|telephone|tel|fax|whatsapp)\b|(?:رقم\s*)?(?:الهاتف|هاتف|الجوال|جوال|موبايل|موبایل|تلفون|تلفن|واتساب|فاكس|اتصال)',
    caseSensitive: false,
  );

  static final RegExp _phonePattern = RegExp(
    r'(?:\+|00)?[0-9](?:[0-9\s().,\-‐‑‒–—٬،]*[0-9])?',
  );

  static _PhoneCandidate? _findPhone(List<String> lines) {
    for (final sourceLine in lines) {
      final withoutLabels = sourceLine.replaceAll(_phoneLabelPattern, ' ');
      final normalized = normalizeDigits(withoutLabels);
      for (final match in _phonePattern.allMatches(normalized)) {
        final rawNumber = match.group(0);
        if (rawNumber == null) continue;
        final number = normalizePhoneNumber(rawNumber);
        final digitCount = number.replaceAll(RegExp(r'[^0-9]'), '').length;
        if (digitCount < 7 || digitCount > 15) continue;

        final remainder = normalized
            .replaceRange(match.start, match.end, ' ')
            .replaceAll(RegExp(r'[\s:：,;،.()\-]+'), '')
            .trim();
        if (remainder.isEmpty) {
          return _PhoneCandidate(number: number, sourceLine: sourceLine);
        }
      }
    }
    return null;
  }

  /// No native recognizer stays allocated by this wrapper between calls.
  Future<void> close() async {}
}

final class BusinessCardOcrException implements Exception {
  const BusinessCardOcrException(this.message);
  final String message;

  @override
  String toString() => message;
}

final class _PhoneCandidate {
  const _PhoneCandidate({required this.number, required this.sourceLine});
  final String number;
  final String sourceLine;
}

Uint8List _preprocessImageBytes(Uint8List bytes) {
  image_lib.Image? decoded;
  try {
    decoded = image_lib.decodeImage(bytes);
  } on RangeError {
    throw const FormatException('صيغة صورة بطاقة العمل غير مدعومة.');
  }
  if (decoded == null) {
    throw const FormatException('صيغة صورة بطاقة العمل غير مدعومة.');
  }
  if (decoded.width * decoded.height > 40_000_000) {
    throw const FormatException(
      'دقة صورة البطاقة أكبر من الحد الآمن للمعالجة.',
    );
  }

  var normalized = image_lib.bakeOrientation(decoded);
  final longestSide = math.max(normalized.width, normalized.height);
  const minimumLongestSide = 1600;
  const maximumLongestSide = 3200;
  final scale = longestSide < minimumLongestSide
      ? minimumLongestSide / longestSide
      : longestSide > maximumLongestSide
      ? maximumLongestSide / longestSide
      : 1.0;

  if (scale != 1.0) {
    normalized = image_lib.copyResize(
      normalized,
      width: math.max(1, (normalized.width * scale).round()),
      height: math.max(1, (normalized.height * scale).round()),
      interpolation: scale > 1
          ? image_lib.Interpolation.cubic
          : image_lib.Interpolation.linear,
    );
  }
  return Uint8List.fromList(image_lib.encodePng(normalized));
}
