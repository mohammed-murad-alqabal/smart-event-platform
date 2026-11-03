import 'dart:io';

import 'dart:async';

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
    if (processing || saving) return;
    setState(() {
      processing = true;
      errorMessage = null;
    });
    String? newImagePath;
    try {
      final image = await picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (image == null) return;
      newImagePath = image.path;
      final draft = await ocr.recognizeFile(image.path);
      if (!mounted) {
        await _deleteTemporaryCapture(image.path);
        return;
      }
      final previousImagePath = imagePath;
      setState(() {
        imagePath = image.path;
        rawText = draft.rawText;
        showFields = true;
        manualMode = false;
        name.text = draft.name;
        company.text = draft.company;
        email.text = draft.email;
        phone.text = draft.phone;
      });
      if (previousImagePath != null && previousImagePath != image.path) {
        unawaited(_deleteTemporaryCapture(previousImagePath));
      }
    } on BusinessCardOcrException catch (error) {
      if (newImagePath != null && newImagePath != imagePath) {
        unawaited(_deleteTemporaryCapture(newImagePath));
      }
      if (mounted) setState(() => errorMessage = error.message);
    } catch (_) {
      if (newImagePath != null && newImagePath != imagePath) {
        unawaited(_deleteTemporaryCapture(newImagePath));
      }
      if (mounted) {
        setState(() {
          errorMessage = 'تعذر فتح الكاميرا أو قراءة البطاقة. يمكنك إدخال البيانات يدوياً.';
        });
      }
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  Future<void> _save() async {
    if (saving) return;
    if (name.text.trim().isEmpty) {
      setState(() => errorMessage = 'اكتب اسم جهة الاتصال قبل الحفظ.');
      return;
    }

    setState(() {
      saving = true;
      errorMessage = null;
    });
    try {
      final user = await ref.read(currentUserProvider.future);
      if (user == null) {
        throw StateError('انتهت الجلسة؛ سجّل الدخول ثم أعد المحاولة.');
      }

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تأكيد حفظ جهة الاتصال'),
          content: const Text(
            'ستُحفظ البيانات محلياً، ولا تُزامن إلى Firebase إلا بعد تفعيل المزامنة صراحةً. هل تريد المتابعة؟',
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
      await LocalDataScope.of(context).contacts.save(contact);
      if (mounted) {
        _notice('تم حفظ جهة الاتصال بعد المراجعة على هذا الجهاز.');
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => errorMessage =
              'تعذر الوصول إلى الجلسة أو حفظ جهة الاتصال محلياً. أعد المحاولة.',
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
    body: SafeArea(
      child: Column(
        children: [
          Stack(
            children: [
              const DesignHeader(
                title: 'مسح بطاقة الأعمال',
                subtitle: 'مراجعة محلية قبل الحفظ',
              ),
              PositionedDirectional(
                start: 8,
                top: 8,
                child: IconButton(
                  tooltip: 'رجوع',
                  onPressed: saving ? null : () => Navigator.maybePop(context),
                  color: Colors.white,
                  icon: const Icon(Icons.arrow_back),
                ),
              ),
              const PositionedDirectional(
                end: 20,
                bottom: 24,
                child: Icon(Icons.camera_alt_outlined, color: Colors.white),
              ),
            ],
          ),
          Expanded(
            child: ListView(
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
                            ? Stack(
                                children: [
                                  const Center(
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
                                          'ضع بطاقة الأعمال داخل الإطار',
                                          style: TextStyle(
                                            color: AppColors.brand,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (processing)
                                    const PositionedDirectional(
                                      start: 16,
                                      end: 16,
                                      top: 108,
                                      child: LinearProgressIndicator(
                                        color: AppColors.accent,
                                        backgroundColor: Colors.white54,
                                      ),
                                    ),
                                ],
                              )
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    Image.file(
                                      File(imagePath!),
                                      fit: BoxFit.cover,
                                    ),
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
                            ? 'التقط البطاقة لتحليل النص العربي والإنجليزي محلياً'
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
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ),
                  ),
                ElevatedButton.icon(
                  onPressed: processing || saving ? null : _capture,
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
                    processing
                        ? 'جارٍ تحليل البطاقة...'
                        : 'التقاط صورة البطاقة',
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'يعالج Tesseract النص العربي والإنجليزي على الجهاز. راجع الحقول قبل الحفظ؛ والإدخال اليدوي متاح عند الحاجة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.muted),
                ),
                TextButton.icon(
                  onPressed: processing || saving
                      ? null
                      : () {
                          final capturedImagePath = imagePath;
                          setState(() {
                            showFields = true;
                            manualMode = true;
                            imagePath = null;
                            rawText = null;
                            errorMessage = null;
                          });
                          if (capturedImagePath != null) {
                            unawaited(
                              _deleteTemporaryCapture(capturedImagePath),
                            );
                          }
                        },
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('إدخال البيانات يدوياً'),
                ),
                if (showFields) ...[
                  const SizedBox(height: 18),
                  DesignCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const DesignSectionTitle('مراجعة البيانات المستخرجة'),
                        const SizedBox(height: 10),
                        TextField(
                          controller: name,
                          textDirection: TextDirection.rtl,
                          decoration: const InputDecoration(
                            labelText: 'الاسم',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: company,
                          textDirection: TextDirection.rtl,
                          decoration: const InputDecoration(
                            labelText: 'الشركة / الجهة',
                            prefixIcon: Icon(Icons.business_outlined),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'البريد الإلكتروني',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: phone,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'الهاتف',
                            prefixIcon: Icon(Icons.phone_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        if (rawText != null && rawText!.isNotEmpty)
                          OutlinedButton(
                            onPressed: saving
                                ? null
                                : () => showDialog<void>(
                                    context: context,
                                    builder: (_) => AlertDialog(
                                      title: const Text('النص الخام'),
                                      content: SingleChildScrollView(
                                        child: Text(rawText!),
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () =>
                                              Navigator.pop(context),
                                          child: const Text('إغلاق'),
                                        ),
                                      ],
                                    ),
                                  ),
                            child: const Text('عرض النص الخام'),
                          ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.brand,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: saving ? null : _save,
                          icon: saving
                              ? const SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.save_outlined),
                          label: Text(
                            saving
                                ? 'جارٍ الحفظ...'
                                : 'مراجعة وحفظ في جهات الاتصال (محلياً)',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
