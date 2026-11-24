import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../auth/domain/entities/user.dart';
import '../../data/models/business_contact_model.dart';
import '../../data/repositories/business_contact_repository_impl.dart';
import '../../data/services/contact_card_qr_codec.dart';

typedef ContactCardCameraBuilder = Widget Function(
  BuildContext context,
  ValueChanged<BarcodeCapture> onDetect,
);

typedef ContactCardSaveHandler = Future<void> Function(
  ContactCardQrPayload payload,
);

class ContactCardQrDisplay extends StatelessWidget {
  const ContactCardQrDisplay({super.key, required this.encodedPayload});

  final String encodedPayload;

  @override
  Widget build(BuildContext context) => QrImageView(
    data: encodedPayload,
    version: QrVersions.auto,
    size: 240,
    backgroundColor: Colors.white,
    eyeStyle: const QrEyeStyle(
      eyeShape: QrEyeShape.square,
      color: AppColors.brand,
    ),
    dataModuleStyle: const QrDataModuleStyle(
      dataModuleShape: QrDataModuleShape.square,
      color: AppColors.brand,
    ),
  );
}

class MyContactCardPage extends ConsumerStatefulWidget {
  const MyContactCardPage({super.key});

  @override
  ConsumerState<MyContactCardPage> createState() => _MyContactCardPageState();
}

class _MyContactCardPageState extends ConsumerState<MyContactCardPage>
    with WidgetsBindingObserver {
  final TextEditingController _companyController = TextEditingController();
  bool _shareEmail = false;
  bool _sharePhone = false;
  bool _consent = false;
  String? _encodedQr;
  DateTime? _expiresAt;
  String? _errorMessage;
  Timer? _expiryTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _expireIfNeeded();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _expiryTimer?.cancel();
    _companyController.dispose();
    super.dispose();
  }

  void _expireIfNeeded() {
    final expiresAt = _expiresAt;
    if (expiresAt != null && !DateTime.now().toUtc().isBefore(expiresAt)) {
      _clearQr(expired: true);
    }
  }

  void _clearQr({bool expired = false}) {
    _expiryTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _encodedQr = null;
      _expiresAt = null;
      _errorMessage = expired
          ? 'انتهت صلاحية الرمز؛ أنشئ رمزاً جديداً عند الحاجة.'
          : null;
    });
  }

  void _createQr(User user) {
    if (!_consent) return;
    final now = DateTime.now().toUtc();
    try {
      final encoded = ContactCardQrCodec.encodeSelected(
        name: user.name,
        company: _companyController.text,
        profileEmail: user.email,
        profilePhone: user.phone,
        shareEmail: _shareEmail,
        sharePhone: _sharePhone,
        now: now,
      );
      final expiresAt = now.add(ContactCardQrCodec.lifetime);
      _expiryTimer?.cancel();
      setState(() {
        _encodedQr = encoded;
        _expiresAt = expiresAt;
        _errorMessage = null;
      });
      _expiryTimer = Timer(ContactCardQrCodec.lifetime, () {
        _clearQr(expired: true);
      });
    } on FormatException catch (error) {
      setState(() => _errorMessage = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const DesignHeader(title: 'بطاقتي الرقمية'),
          Expanded(
            child: ref
                .watch(currentUserProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => const Center(
                    child: Text('تعذر تحميل بيانات الحساب. أعد المحاولة.'),
                  ),
                  data: (user) => user == null || user.role != 'participant'
                      ? const Center(
                          child: Text('يلزم حساب مشارك لعرض بطاقة الاتصال.'),
                        )
                      : _buildCardForm(user),
                ),
          ),
        ],
      ),
    ),
  );

  Widget _buildCardForm(User user) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'اعرض رمزاً مؤقتاً لشخص يقف معك. لا يُرسل الرمز إلى خادم ولا يُحفظ في ملفك.',
        style: TextStyle(fontSize: 15),
      ),
      const SizedBox(height: 12),
      Card(
        child: ListTile(
          leading: const Icon(Icons.person_outline),
          title: const Text('الاسم الذي سيظهر'),
          subtitle: Text(user.name),
        ),
      ),
      TextField(
        controller: _companyController,
        enabled: _encodedQr == null,
        maxLength: 120,
        onChanged: (_) {
          if (_consent) setState(() => _consent = false);
        },
        decoration: const InputDecoration(
          labelText: 'الجهة أو الشركة (اختياري)',
          prefixIcon: Icon(Icons.business_outlined),
        ),
      ),
      CheckboxListTile(
        value: _shareEmail && user.email.trim().isNotEmpty,
        onChanged: _encodedQr != null || user.email.trim().isEmpty
            ? null
            : (value) => setState(() {
                _shareEmail = value ?? false;
                _consent = false;
              }),
        title: const Text('مشاركة البريد الإلكتروني'),
        subtitle: Text(
          user.email.trim().isEmpty
              ? 'لا يوجد بريد في الملف.'
              : 'لن يُضمَّن في رمز QR إلا عند اختياره والموافقة.',
        ),
        controlAffinity: ListTileControlAffinity.leading,
      ),
      CheckboxListTile(
        value: _sharePhone && user.phone.trim().isNotEmpty,
        onChanged: _encodedQr != null || user.phone.trim().isEmpty
            ? null
            : (value) => setState(() {
                _sharePhone = value ?? false;
                _consent = false;
              }),
        title: const Text('مشاركة رقم الهاتف'),
        subtitle: Text(
          user.phone.trim().isEmpty
              ? 'لا يوجد هاتف في الملف.'
              : 'لن يُضمَّن في رمز QR إلا عند اختياره والموافقة.',
        ),
        controlAffinity: ListTileControlAffinity.leading,
      ),
      Card(
        color: const Color(0xFFFFF4E5),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'تنبيه: بيانات QR غير مشفرة وغير موقّعة. أي شخص يرى الرمز يستطيع نسخها، ولا يمكن التحقق رقمياً من هوية حامل الرمز. اختر الحقول التي توافق على عرضها.',
            style: TextStyle(color: Colors.brown.shade900),
          ),
        ),
      ),
      CheckboxListTile(
        key: const Key('contact-share-consent'),
        value: _consent,
        onChanged: _encodedQr == null
            ? (value) => setState(() => _consent = value ?? false)
            : null,
        title: const Text('أوافق على عرض البيانات المحددة في رمز QR مؤقت.'),
        controlAffinity: ListTileControlAffinity.leading,
      ),
      if (_errorMessage case final message?) ...[
        const SizedBox(height: 8),
        Text(
          message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      if (_encodedQr case final encoded?) ...[
        const SizedBox(height: 12),
        Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: const Color(0xFFE4E7EC)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: ContactCardQrDisplay(
                key: const Key('my-contact-card-qr'),
                encodedPayload: encoded,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'ينتهي الرمز عند ${_formatTime(_expiresAt!)}؛ لا تحفظ لقطة شاشة له.',
          textAlign: TextAlign.center,
        ),
      ],
      const SizedBox(height: 16),
      FilledButton.icon(
        key: const Key('create-contact-card-qr'),
        onPressed: _encodedQr == null
            ? (_consent ? () => _createQr(user) : null)
            : () => _clearQr(),
        icon: Icon(_encodedQr == null ? Icons.qr_code_2 : Icons.visibility_off),
        label: Text(
          _encodedQr == null ? 'عرض QR لمدة 10 دقائق' : 'إخفاء الرمز',
        ),
      ),
    ],
  );

  String _formatTime(DateTime? value) {
    if (value == null) return '';
    final local = value.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

class ContactCardScannerPage extends ConsumerStatefulWidget {
  const ContactCardScannerPage({
    super.key,
    this.cameraBuilder,
    this.saveHandler,
  });

  final ContactCardCameraBuilder? cameraBuilder;
  final ContactCardSaveHandler? saveHandler;

  @override
  ConsumerState<ContactCardScannerPage> createState() =>
      _ContactCardScannerPageState();
}

class _ContactCardScannerPageState
    extends ConsumerState<ContactCardScannerPage> {
  late final MobileScannerController _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _processing = false;
  bool _cameraStopFailed = false;
  String? _errorMessage;
  String? _infoMessage;
  bool _saved = false;

  @override
  void dispose() {
    if (widget.cameraBuilder == null) _controller.dispose();
    super.dispose();
  }

  Future<void> _handleCapture(BarcodeCapture capture) async {
    if (_processing || _cameraStopFailed || capture.barcodes.isEmpty) return;
    final rawValue = capture.barcodes.first.rawValue;
    if (rawValue == null) return;
    setState(() {
      _processing = true;
      _errorMessage = null;
      _infoMessage = null;
      _saved = false;
    });
    final cameraStopped = await _stopCamera();
    if (!cameraStopped) {
      if (mounted) {
        setState(() {
          _processing = false;
          _cameraStopFailed = true;
          _errorMessage = 'تعذر إيقاف الكاميرا بأمان؛ لم تُعرض البطاقة.';
        });
      }
      return;
    }
    try {
      final payload = ContactCardQrCodec.decode(rawValue);
      if (!mounted) return;
      final confirmed = await _showContactImportConfirmation(context, payload);
      if (!mounted) return;
      if (confirmed != true) {
        setState(() => _infoMessage = 'أُلغي الاستيراد؛ لم تُحفظ أي بيانات.');
        return;
      }

      // Re-parse after consent: the QR must still be within its lifetime.
      final currentPayload = ContactCardQrCodec.decode(rawValue);
      if (currentPayload.shareId != payload.shareId) {
        throw const FormatException('تغيرت بيانات الرمز؛ امسحه مرة أخرى.');
      }
      final saveHandler = widget.saveHandler;
      if (saveHandler != null) {
        await saveHandler(currentPayload);
      } else {
        await _saveLocally(currentPayload);
      }
      if (!mounted) return;
      ref.invalidate(contactsProvider);
      setState(() {
        _saved = true;
        _infoMessage = 'تم حفظ جهة الاتصال محلياً على هذا الجهاز.';
      });
    } on FormatException catch (error) {
      if (mounted) setState(() => _errorMessage = error.message);
    } on DuplicateBusinessContactException catch (error) {
      if (mounted) setState(() => _errorMessage = error.toString());
    } catch (_) {
      if (mounted) {
        setState(
          () => _errorMessage = 'تعذر حفظ جهة الاتصال محلياً. أعد المحاولة.',
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _saveLocally(ContactCardQrPayload payload) async {
    final user = await ref.read(currentUserProvider.future);
    if (user == null || user.role != 'participant') {
      throw StateError('يلزم حساب مشارك لحفظ جهة الاتصال.');
    }
    final now = DateTime.now().toUtc();
    await LocalDataScope.of(context).contacts.saveImportedLocally(
      BusinessContactModel(
        id: 'contact-${user.id}-qr-${payload.shareId}',
        ownerId: user.id,
        name: payload.name,
        company: payload.company,
        email: payload.email,
        phone: payload.phone,
        source: 'qr',
        consentedAt: now,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }

  Future<bool> _stopCamera() async {
    if (widget.cameraBuilder != null) return true;
    try {
      await _controller.stop();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _scanAgain() async {
    setState(() {
      _processing = true;
      _errorMessage = null;
      _infoMessage = null;
      _saved = false;
    });
    try {
      if (widget.cameraBuilder == null) {
        try {
          await _controller.stop();
        } catch (_) {
          // A permission failure can leave the controller stopped already.
        }
        await _controller.start();
      }
      _cameraStopFailed = false;
    } catch (_) {
      _cameraStopFailed = true;
      if (mounted) {
        setState(() => _errorMessage = 'تعذر تشغيل الكاميرا؛ تحقق من الإذن.');
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const DesignHeader(title: 'استلام بطاقة اتصال'),
          Expanded(
            child: Stack(
              alignment: Alignment.center,
              children: [
                widget.cameraBuilder?.call(context, _handleCapture) ??
                    MobileScanner(
                      controller: _controller,
                      onDetect: _handleCapture,
                      errorBuilder: (context, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text(
                                'تعذر تشغيل الكاميرا. تحقق من الإذن ثم أعد المحاولة.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              TextButton.icon(
                                onPressed: _scanAgain,
                                icon: const Icon(Icons.refresh),
                                label: const Text('إعادة المحاولة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                      onDetectError: (_, _) {
                        if (mounted) {
                          setState(
                            () => _errorMessage =
                                'تعذر قراءة الرمز؛ أعد المحاولة.',
                          );
                        }
                      },
                    ),
                if (_processing)
                  const ColoredBox(
                    color: Colors.black45,
                    child: Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                  ),
                const _ContactScannerFrame(),
              ],
            ),
          ),
          if (_errorMessage case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_infoMessage case final message?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(message, textAlign: TextAlign.center),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'تأكد من هوية الشخص بنفسك. رمز البطاقة غير موقّع وقد تكون بياناته غير صحيحة.',
                  textAlign: TextAlign.center,
                ),
                if (_errorMessage != null || _infoMessage != null)
                  TextButton.icon(
                    onPressed: _processing ? null : _scanAgain,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: const Text('مسح بطاقة أخرى'),
                  ),
                if (_saved)
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('العودة إلى جهات الاتصال'),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Future<bool?> _showContactImportConfirmation(
  BuildContext context,
  ContactCardQrPayload payload,
) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) => AlertDialog(
    title: const Text('مراجعة بطاقة الاتصال'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          payload.name,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        if (payload.company.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(payload.company),
        ],
        if (payload.email.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(payload.email, textDirection: TextDirection.ltr),
        ],
        if (payload.phone.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(payload.phone, textDirection: TextDirection.ltr),
        ],
        const SizedBox(height: 12),
        const Text(
          'سيُحفظ ما سبق محلياً فقط بعد موافقتك. محتوى QR غير موقّع؛ تحقق من البيانات مع صاحب البطاقة.',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    ),
    actions: [
      TextButton(
        key: const Key('cancel-contact-card'),
        onPressed: () => Navigator.of(dialogContext).pop(false),
        child: const Text('إلغاء'),
      ),
      FilledButton.icon(
        key: const Key('save-contact-card'),
        onPressed: () => Navigator.of(dialogContext).pop(true),
        icon: const Icon(Icons.save_outlined),
        label: const Text('حفظ محلياً'),
      ),
    ],
  ),
);

class _ContactScannerFrame extends StatelessWidget {
  const _ContactScannerFrame();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Center(
      child: SizedBox(
        width: 250,
        height: 250,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.accent, width: 4),
            borderRadius: BorderRadius.circular(22),
          ),
          child: const Center(
            child: Icon(Icons.qr_code_2, color: AppColors.accent, size: 42),
          ),
        ),
      ),
    ),
  );
}
