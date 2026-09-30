import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../data/services/qr_attendance_service.dart';

final class QrScannerArguments {
  const QrScannerArguments({
    required this.sessionId,
    required this.organizerId,
  });

  final String sessionId;
  final String organizerId;
}

class QrScannerPage extends StatefulWidget {
  const QrScannerPage({super.key, this.sessionId, this.organizerId});
  final String? sessionId;
  final String? organizerId;
  @override
  State<QrScannerPage> createState() => _QrScannerPageState();
}

class _QrScannerPageState extends State<QrScannerPage> {
  final controller = MobileScannerController();
  bool processing = false;
  String? errorMessage;
  QrCheckInResult? result;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> _handleCapture(BarcodeCapture capture) async {
    if (processing || capture.barcodes.isEmpty) return;
    final rawValue = capture.barcodes.first.rawValue;
    if (rawValue == null) return;
    if (widget.sessionId == null || widget.organizerId == null) {
      setState(() => errorMessage = 'اختر جلسة وفعالية قبل بدء تسجيل الحضور.');
      await controller.stop();
      return;
    }
    setState(() {
      processing = true;
      errorMessage = null;
      result = null;
    });
    await controller.stop();
    try {
      final service = QrAttendanceService(LocalDataScope.of(context).database);
      final checkIn = await service.checkIn(
        rawValue: rawValue,
        sessionId: widget.sessionId!,
        organizerId: widget.organizerId!,
      );
      if (mounted) setState(() => result = checkIn);
    } on QrAttendanceFailure catch (error) {
      if (mounted) setState(() => errorMessage = error.message);
    } catch (_) {
      if (mounted) setState(() => errorMessage = 'تعذر إكمال التحقق المحلي.');
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  Future<void> _scanNext() async {
    setState(() {
      result = null;
      errorMessage = null;
      processing = false;
    });
    await controller.start();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('ماسح الدخول'),
      actions: [
        IconButton(
          onPressed: () => controller.toggleTorch(),
          icon: const Icon(Icons.flash_on),
        ),
      ],
    ),
    body: Column(
      children: [
        Expanded(
          child: Stack(
            alignment: Alignment.center,
            children: [
              MobileScanner(controller: controller, onDetect: _handleCapture),
              IgnorePointer(
                child: Container(
                  width: 250,
                  height: 250,
                  decoration: BoxDecoration(
                    border: Border.all(color: AppColors.accent, width: 4),
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
              ),
              if (processing)
                const ColoredBox(
                  color: Colors.black45,
                  child: Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              if (result case final value?) _ResultCard(value: value),
              if (errorMessage case final message?)
                DesignCard(
                  child: Row(
                    children: [
                      const Icon(Icons.cancel, color: AppColors.danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          message,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: result != null || errorMessage != null
                      ? _scanNext
                      : null,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('مسح الرمز التالي'),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.value});
  final QrCheckInResult value;
  @override
  Widget build(BuildContext context) => DesignCard(
    child: Column(
      children: [
        const StatusPill(label: 'تم التحقق بنجاح'),
        const SizedBox(height: 8),
        Text(
          value.userName,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.brand,
          ),
        ),
        Text(value.eventTitle),
        Text(
          value.sessionTitle,
          style: const TextStyle(color: AppColors.muted),
        ),
        Text('التذكرة: ${value.ticketId}'),
        Text(
          'تم التحقق: ${value.checkedInAt.hour.toString().padLeft(2, '0')}:${value.checkedInAt.minute.toString().padLeft(2, '0')}',
          style: const TextStyle(color: AppColors.muted),
        ),
      ],
    ),
  );
}
