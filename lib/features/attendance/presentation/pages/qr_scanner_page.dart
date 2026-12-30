import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../core/cloud/cloud_callable_service.dart';
import '../../../../core/cloud/cloud_feature_flags.dart';
import '../../data/services/qr_attendance_service.dart';
import '../../../auth/domain/entities/user.dart';

final class QrScannerArguments {
  const QrScannerArguments({required this.sessionId});

  final String sessionId;
}

typedef QrCameraBuilder = Widget Function(
  BuildContext context,
  ValueChanged<BarcodeCapture> onDetect,
);

typedef QrCheckInHandler = Future<QrCheckInResult> Function({
  required String rawValue,
  required String sessionId,
  required User actor,
});

typedef QrCheckInPreviewHandler = Future<QrCheckInPreview> Function({
  required String rawValue,
  required String sessionId,
  required User actor,
});

class QrScannerPage extends ConsumerStatefulWidget {
  const QrScannerPage({
    super.key,
    this.sessionId,
    this.cameraBuilder,
    this.previewHandler,
    this.checkInHandler,
  });

  final String? sessionId;
  final QrCameraBuilder? cameraBuilder;
  final QrCheckInPreviewHandler? previewHandler;
  final QrCheckInHandler? checkInHandler;

  @override
  ConsumerState<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends ConsumerState<QrScannerPage> {
  late final MobileScannerController controller = MobileScannerController();
  bool processing = false;
  String? errorMessage;
  String? infoMessage;
  QrCheckInResult? result;

  @override
  void dispose() {
    if (widget.cameraBuilder == null) controller.dispose();
    super.dispose();
  }

  Future<void> _handleCapture(BarcodeCapture capture) async {
    if (processing || capture.barcodes.isEmpty) return;
    final rawValue = capture.barcodes.first.rawValue;
    if (rawValue == null) return;
    if (widget.sessionId == null || widget.sessionId!.trim().isEmpty) {
      setState(() => errorMessage = 'افتح الماسح من جلسة فعالية محددة.');
      await _stopCamera();
      return;
    }

    setState(() {
      processing = true;
      errorMessage = null;
      infoMessage = null;
      result = null;
    });
    await _stopCamera();
    try {
      final actor = await ref.read(currentUserProvider.future);
      if (actor == null) {
        throw const QrAttendanceFailure(
          'انتهت جلسة الحساب؛ سجّل الدخول مجدداً.',
        );
      }
      final cloudCallable = const CloudCallableService();
      final useCloudCheckIn =
          CloudFeatureFlags.syncEnabled && cloudCallable.available;
      final service =
          widget.previewHandler == null || widget.checkInHandler == null
          ? QrAttendanceService(LocalDataScope.of(context).database)
          : null;
      final preview = useCloudCheckIn
          ? await _cloudPreview(cloudCallable, rawValue)
          : await (widget.previewHandler?.call(
                  rawValue: rawValue,
                  sessionId: widget.sessionId!,
                  actor: actor,
                ) ??
                service!.preview(
                  rawValue: rawValue,
                  sessionId: widget.sessionId!,
                  actor: actor,
                ));
      if (!mounted) return;

      final confirmed = await _showCheckInConfirmation(context, preview);
      if (!mounted) return;
      if (confirmed != true) {
        setState(() => infoMessage = 'أُلغي التسجيل؛ لم يُحفظ أي حضور.');
        return;
      }

      // يعيد الفحص داخل معاملة الكتابة حتى لا نعتمد على معاينة قديمة.
      final checkIn = useCloudCheckIn
          ? await _cloudCheckIn(cloudCallable, rawValue)
          : await (widget.checkInHandler?.call(
                  rawValue: rawValue,
                  sessionId: widget.sessionId!,
                  actor: actor,
                ) ??
                service!.checkIn(
                  rawValue: rawValue,
                  sessionId: widget.sessionId!,
                  actor: actor,
                ));
      if (!mounted) return;
      setState(() => result = checkIn);
      ref.invalidate(organizerAttendeesProvider(null));
      ref.invalidate(organizerAttendeesProvider(checkIn.eventId));
      ref.invalidate(organizerAttendanceLogProvider(checkIn.eventId));
      ref.invalidate(organizerOperationalSummaryProvider);
      ref.invalidate(organizerEventReportProvider);
    } on QrAttendanceFailure catch (error) {
      if (mounted) setState(() => errorMessage = error.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => errorMessage = 'تعذر إكمال التحقق المحلي. أعد المحاولة.',
        );
      }
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  Future<QrCheckInPreview> _cloudPreview(
    CloudCallableService callable,
    String rawValue,
  ) async {
    try {
      final data = await callable.previewCheckIn(
        qrValue: rawValue,
        sessionId: widget.sessionId!,
      );
      return QrCheckInPreview(
        userName: data['userName'] as String? ?? 'مشارك',
        eventId: data['eventId'] as String? ?? '',
        eventTitle: data['eventTitle'] as String? ?? '',
        sessionTitle: data['sessionTitle'] as String? ?? '',
        ticketId: data['ticketId'] as String? ?? '',
      );
    } on CloudCallableFailure catch (error) {
      throw QrAttendanceFailure(error.message);
    }
  }

  Future<QrCheckInResult> _cloudCheckIn(
    CloudCallableService callable,
    String rawValue,
  ) async {
    try {
      final data = await callable.verifyCheckIn(
        qrValue: rawValue,
        sessionId: widget.sessionId!,
      );
      final checkedInAtMillis = (data['checkedInAt'] as num?)?.toInt();
      return QrCheckInResult(
        userName: 'مشارك',
        eventId: data['eventId'] as String? ?? '',
        eventTitle: '',
        sessionTitle: '',
        ticketId: data['ticketId'] as String? ?? '',
        checkedInAt: checkedInAtMillis == null
            ? DateTime.now().toUtc()
            : DateTime.fromMillisecondsSinceEpoch(
                checkedInAtMillis,
                isUtc: true,
              ),
      );
    } on CloudCallableFailure catch (error) {
      throw QrAttendanceFailure(error.message);
    }
  }

  Future<void> _stopCamera() async {
    if (widget.cameraBuilder != null) return;
    try {
      await controller.stop();
    } catch (_) {
      if (mounted) {
        setState(() => errorMessage ??= 'تعذر إيقاف الكاميرا بأمان.');
      }
    }
  }

  Future<void> _scanNext() async {
    if (widget.sessionId == null || widget.sessionId!.trim().isEmpty) return;
    setState(() {
      result = null;
      errorMessage = null;
      infoMessage = null;
      processing = true;
    });
    try {
      await controller.start();
    } catch (_) {
      if (mounted)
        setState(
          () => errorMessage =
              'تعذر تشغيل الكاميرا. تحقق من الإذن ثم أعد المحاولة.',
        );
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  Future<void> _toggleTorch() async {
    try {
      await controller.toggleTorch();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذر تشغيل ضوء الكاميرا على هذا الجهاز.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const DesignHeader(title: 'ماسح الدخول', organizer: true),
            if (widget.sessionId == null || widget.sessionId!.trim().isEmpty)
              const Expanded(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'افتح الماسح من بطاقة جلسة محددة حتى يرتبط الحضور بفعاليته الصحيحة.',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              )
            else
              Expanded(
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    widget.cameraBuilder?.call(context, _handleCapture) ??
                        MobileScanner(
                          controller: controller,
                          onDetect: _handleCapture,
                          errorBuilder: (context, _) =>
                              _CameraFailure(onRetry: _scanNext),
                          onDetectError: (error, stackTrace) {
                            if (mounted) {
                              setState(() {
                                errorMessage =
                                    'حدث خلل أثناء قراءة صورة الكاميرا.';
                              });
                            }
                          },
                        ),
                    const _ScannerFrame(),
                    if (processing)
                      const ColoredBox(
                        color: Colors.black45,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                    Positioned(
                      top: 12,
                      right: 12,
                      child: IconButton.filledTonal(
                        tooltip: 'تشغيل ضوء الكاميرا',
                        onPressed: _toggleTorch,
                        icon: const Icon(Icons.flash_on_outlined),
                      ),
                    ),
                  ],
                ),
              ),
            if (widget.sessionId != null && widget.sessionId!.trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (result case final value?) _ResultCard(value: value),
                    if (errorMessage case final message?)
                      _ErrorCard(message: message),
                    if (infoMessage case final message?)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: AppColors.brand),
                        ),
                      ),
                    if (result != null ||
                        errorMessage != null ||
                        infoMessage != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: processing ? null : _scanNext,
                          icon: const Icon(Icons.qr_code_scanner),
                          label: const Text('مسح الرمز التالي'),
                        ),
                      ),
                    ] else
                      const Padding(
                        padding: EdgeInsets.only(bottom: 8),
                        child: Text(
                          'وجّه الكاميرا نحو رمز تذكرة صالح لهذه الفعالية.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                  ],
                ),
              ),
            DesignBottomNav(
              selectedIndex: 0,
              organizer: true,
              onTap: (index) => _navigate(context, index),
            ),
          ],
        ),
      ),
    );
  }

  void _navigate(BuildContext context, int index) {
    final route = switch (index) {
      0 || 1 => AppRoutes.organizer,
      2 => AppRoutes.attendees,
      3 => AppRoutes.exportReports,
      _ => AppRoutes.settings,
    };
    Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
  }
}

class _CameraFailure extends StatelessWidget {
  const _CameraFailure({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: AppColors.surface,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.no_photography_outlined,
              size: 48,
              color: AppColors.danger,
            ),
            const SizedBox(height: 12),
            const Text(
              'تعذر تشغيل الكاميرا. تحقق من إذن استخدامها ثم أعد المحاولة.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('إعادة تشغيل الكاميرا'),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ScannerFrame extends StatelessWidget {
  const _ScannerFrame();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: 250,
        height: 250,
        child: Stack(
          children: [
            for (final alignment in const [
              Alignment.topLeft,
              Alignment.topRight,
              Alignment.bottomLeft,
              Alignment.bottomRight,
            ])
              Align(
                alignment: alignment,
                child: SizedBox(
                  width: 42,
                  height: 42,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: alignment.y < 0
                            ? const BorderSide(
                                color: AppColors.accent,
                                width: 5,
                              )
                            : BorderSide.none,
                        bottom: alignment.y > 0
                            ? const BorderSide(
                                color: AppColors.accent,
                                width: 5,
                              )
                            : BorderSide.none,
                        left: alignment.x < 0
                            ? const BorderSide(
                                color: AppColors.accent,
                                width: 5,
                              )
                            : BorderSide.none,
                        right: alignment.x > 0
                            ? const BorderSide(
                                color: AppColors.accent,
                                width: 5,
                              )
                            : BorderSide.none,
                      ),
                      borderRadius: BorderRadius.only(
                        topLeft: alignment == Alignment.topLeft
                            ? const Radius.circular(14)
                            : Radius.zero,
                        topRight: alignment == Alignment.topRight
                            ? const Radius.circular(14)
                            : Radius.zero,
                        bottomLeft: alignment == Alignment.bottomLeft
                            ? const Radius.circular(14)
                            : Radius.zero,
                        bottomRight: alignment == Alignment.bottomRight
                            ? const Radius.circular(14)
                            : Radius.zero,
                      ),
                    ),
                  ),
                ),
              ),
            Align(
              child: Container(
                height: 3,
                color: AppColors.accent.withValues(alpha: .9),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool?> _showCheckInConfirmation(
  BuildContext context,
  QrCheckInPreview preview,
) => showDialog<bool>(
  context: context,
  barrierDismissible: false,
  builder: (dialogContext) => AlertDialog(
    title: const Text('تأكيد تسجيل الحضور'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('المشارك'),
        Text(
          preview.userName,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
        ),
        const SizedBox(height: 12),
        const Text('الفعالية'),
        Text(preview.eventTitle),
        const SizedBox(height: 8),
        const Text('الجلسة'),
        Text(preview.sessionTitle),
        const SizedBox(height: 12),
        const Text(
          'لن يُسجل الحضور قبل التأكيد. ستُعاد صلاحية التذكرة وفحص التكرار قبل الحفظ.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ],
    ),
    actions: [
      TextButton(
        key: const Key('cancel-attendance'),
        onPressed: () => Navigator.of(dialogContext).pop(false),
        child: const Text('إلغاء'),
      ),
      FilledButton.icon(
        key: const Key('confirm-attendance'),
        onPressed: () => Navigator.of(dialogContext).pop(true),
        icon: const Icon(Icons.check_circle_outline),
        label: const Text('تأكيد الحضور'),
      ),
    ],
  ),
);

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.value});

  final QrCheckInResult value;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.brand,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white, width: 1.5),
    ),
    child: Column(
      children: [
        const StatusPill(
          label: 'تم التحقق بنجاح',
          color: Color(0xFF8FD46B),
          icon: Icons.check_circle,
        ),
        const SizedBox(height: 8),
        Text(
          value.userName,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          value.eventTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white),
        ),
        Text(
          value.sessionTitle,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70),
        ),
        Text(
          'تم تسجيل الحضور ${_localTime(value.checkedInAt)}',
          style: const TextStyle(color: Color(0xFF8FD46B)),
        ),
      ],
    ),
  );
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.danger.withValues(alpha: .06),
      border: Border.all(color: AppColors.danger.withValues(alpha: .55)),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        const Icon(Icons.cancel_outlined, color: AppColors.danger),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              color: AppColors.danger,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

String _localTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  return '$hour:${local.minute.toString().padLeft(2, '0')} ${local.hour < 12 ? 'ص' : 'م'}';
}
