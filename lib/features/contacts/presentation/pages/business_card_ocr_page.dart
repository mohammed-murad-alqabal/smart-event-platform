import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../data/models/business_contact_model.dart';
import '../../data/services/business_card_ocr_service.dart';

class BusinessCardOcrPage extends ConsumerStatefulWidget {
  const BusinessCardOcrPage({super.key});
  @override
  ConsumerState<BusinessCardOcrPage> createState() =>
      _BusinessCardOcrPageState();
}

class _BusinessCardOcrPageState extends ConsumerState<BusinessCardOcrPage> {
  final picker = ImagePicker();
  final ocr = BusinessCardOcrService();
  final name = TextEditingController();
  final company = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  String? imagePath;
  String? rawText;
  String? errorMessage;
  bool processing = false;
  bool saving = false;
  bool showFields = false;
  bool manualMode = false;

  @override
  void dispose() {
    final capturedImagePath = imagePath;
    if (capturedImagePath != null) {
      unawaited(_deleteTemporaryCapture(capturedImagePath));
    }
    ocr.close();
    name.dispose();
    company.dispose();
    email.dispose();
    phone.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    setState(() {
      processing = true;
      errorMessage = null;
    });
    try {
      final image = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (image == null) return;
      final previousImagePath = imagePath;
      imagePath = image.path;
      if (previousImagePath != null && previousImagePath != image.path) {
        unawaited(_deleteTemporaryCapture(previousImagePath));
      }
      final draft = await ocr.recognizeFile(image.path);
      if (!mounted) return;
      rawText = draft.rawText;
      showFields = true;
      manualMode = false;
      name.text = draft.name;
      company.text = draft.company;
      email.text = draft.email;
      phone.text = draft.phone;
    } on BusinessCardOcrException catch (error) {
      errorMessage = error.message;
    } catch (_) {
      errorMessage =
          'تعذر فتح الكاميرا أو قراءة البطاقة. يمكنك إدخال البيانات يدوياً.';
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty) {
      setState(() => errorMessage = 'اكتب اسم جهة الاتصال قبل الحفظ.');
      return;
    }
    final user = await ref.read(currentUserProvider.future);
    if (user == null) {
      setState(
        () => errorMessage = 'انتهت الجلسة؛ سجّل الدخول ثم أعد المحاولة.',
      );
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأكيد حفظ جهة الاتصال'),
        content: const Text(
          'ستُحفظ البيانات التي راجعتها محلياً على هذا الجهاز فقط. هل تريد المتابعة؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('مراجعة لاحقاً'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حفظ محلياً'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final now = DateTime.now().toUtc();
    final contact = BusinessContactModel(
      id: 'contact-${user.id}-${now.microsecondsSinceEpoch}',
      ownerId: user.id,
      name: name.text.trim(),
      company: company.text.trim(),
      email: email.text.trim(),
      phone: phone.text.trim(),
      source: manualMode ? 'manual' : 'ocr',
      consentedAt: now,
      createdAt: now,
      updatedAt: now,
    );
    setState(() {
      saving = true;
      errorMessage = null;
    });
    try {
      await LocalDataScope.of(context).contacts.save(contact);
      if (mounted) {
        _notice('تم حفظ جهة الاتصال بعد المراجعة');
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => errorMessage = 'تعذر حفظ جهة الاتصال في التخزين المحلي.',
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void _notice(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _deleteTemporaryCapture(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException {
      // image_picker may already have cleared its cache file.
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('مسح بطاقة العمل')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        DesignCard(
          child: Column(
            children: [
              Container(
                height: 220,
                width: double.infinity,
                decoration: BoxDecoration(
                  color: AppColors.brand.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.accent, width: 2),
                ),
                child: imagePath == null
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.document_scanner_outlined,
                              size: 76,
                              color: AppColors.brand,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'ضع بطاقة العمل داخل الإطار',
                              style: TextStyle(color: AppColors.brand),
                            ),
                          ],
                        ),
                      )
                    : ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.file(File(imagePath!), fit: BoxFit.cover),
                            const Align(
                              alignment: AlignmentDirectional.topEnd,
                              child: Padding(
                                padding: EdgeInsets.all(10),
                                child: StatusPill(
                                  label: 'تم الالتقاط',
                                  color: AppColors.success,
                                  icon: Icons.check_circle,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Text(
                imagePath == null
                    ? 'التقط البطاقة لتحليل العربية والإنجليزية محلياً'
                    : 'تمت القراءة؛ راجع الحقول قبل الحفظ',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (errorMessage case final message?)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              message,
              style: const TextStyle(color: AppColors.danger),
            ),
          ),
        ElevatedButton.icon(
          onPressed: processing ? null : _capture,
          icon: processing
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.camera_alt_outlined),
          label: Text(
            processing ? 'جارٍ تحليل البطاقة...' : 'التقاط وتحليل البطاقة',
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'يعالج Tesseract الصورة محلياً دون رفعها. راجع الحقول وصححها قبل الحفظ؛ يبقى الإدخال اليدوي متاحاً.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.muted),
        ),
        TextButton.icon(
          onPressed: processing
              ? null
              : () => setState(() {
                  final capturedImagePath = imagePath;
                  if (capturedImagePath != null) {
                    unawaited(_deleteTemporaryCapture(capturedImagePath));
                  }
                  showFields = true;
                  manualMode = true;
                  imagePath = null;
                  rawText = null;
                  errorMessage = null;
                }),
          icon: const Icon(Icons.edit_outlined),
          label: const Text('إدخال البيانات يدوياً'),
        ),
        if (showFields) ...[
          const SizedBox(height: 18),
          const DesignSectionTitle('مراجعة البيانات المستخرجة'),
          const SizedBox(height: 10),
          TextField(
            controller: name,
            decoration: const InputDecoration(
              labelText: 'الاسم',
              prefixIcon: Icon(Icons.person_outline),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: company,
            decoration: const InputDecoration(
              labelText: 'الشركة / الجهة',
              prefixIcon: Icon(Icons.business_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: email,
            decoration: const InputDecoration(
              labelText: 'البريد الإلكتروني',
              prefixIcon: Icon(Icons.email_outlined),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: phone,
            decoration: const InputDecoration(
              labelText: 'الهاتف',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 14),
          if (rawText != null && rawText!.isNotEmpty)
            OutlinedButton(
              onPressed: () => showDialog<void>(
                context: context,
                builder: (_) => AlertDialog(
                  title: const Text('النص الخام'),
                  content: Text(rawText!),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إغلاق'),
                    ),
                  ],
                ),
              ),
              child: const Text('عرض النص الخام'),
            ),
          const SizedBox(height: 8),
          ElevatedButton.icon(
            onPressed: saving ? null : _save,
            icon: saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_outlined),
            label: Text(saving ? 'جارٍ الحفظ...' : 'مراجعة وحفظ محلياً'),
          ),
        ],
      ],
    ),
  );
}
