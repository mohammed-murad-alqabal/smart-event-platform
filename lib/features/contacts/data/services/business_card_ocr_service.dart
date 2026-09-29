import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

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

final class BusinessCardOcrService {
  BusinessCardOcrService({TextRecognizer? recognizer})
    : _recognizer =
          recognizer ?? TextRecognizer(script: TextRecognitionScript.latin);
  final TextRecognizer _recognizer;

  Future<BusinessCardDraft> recognizeFile(String imagePath) async {
    final inputImage = InputImage.fromFilePath(imagePath);
    final result = await _recognizer.processImage(inputImage);
    return extractFields(result.text);
  }

  /// استخراج حذر؛ يعرض الحقول للمراجعة ولا يحفظ شيئاً تلقائياً.
  static BusinessCardDraft extractFields(String rawText) {
    final lines = rawText
        .split(RegExp(r'\r?\n'))
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
    final emailMatch = RegExp(r'[\w.+-]+@[\w.-]+\.[A-Za-z]{2,}')
        .firstMatch(rawText);
    final phoneMatch = RegExp(r'(?:\+?\d[\d\s().-]{7,}\d)').firstMatch(rawText);
    final email = emailMatch?.group(0) ?? '';
    final phone = phoneMatch?.group(0)?.trim() ?? '';
    final candidates = lines
        .where(
          (line) =>
              line != email &&
              line != phone &&
              !line.contains('@') &&
              !_looksLikePhone(line),
        )
        .toList();
    final name = candidates.isNotEmpty ? candidates.first : '';
    final company = candidates.length > 1 ? candidates[1] : '';
    return BusinessCardDraft(
      name: name,
      company: company,
      email: email,
      phone: phone,
      rawText: rawText,
    );
  }

  static bool _looksLikePhone(String value) =>
      RegExp(r'^\+?[\d\s().-]{8,}$').hasMatch(value);
  Future<void> close() => _recognizer.close();
}
