import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../features/program/presentation/widgets/session_attachment_tile.dart';

Future<void> showSessionAttachmentsDialog(
  BuildContext context, {
  required String eventId,
  required String sessionId,
  required String sessionTitle,
}) => showDialog<void>(
  context: context,
  builder: (_) => SessionAttachmentsDialog(
    eventId: eventId,
    sessionId: sessionId,
    sessionTitle: sessionTitle,
  ),
);

class SessionAttachmentsDialog extends ConsumerStatefulWidget {
  const SessionAttachmentsDialog({
    super.key,
    required this.eventId,
    required this.sessionId,
    required this.sessionTitle,
  });

  final String eventId;
  final String sessionId;
  final String sessionTitle;

  @override
  ConsumerState<SessionAttachmentsDialog> createState() =>
      _SessionAttachmentsDialogState();
}

class _SessionAttachmentsDialogState
    extends ConsumerState<SessionAttachmentsDialog> {
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(sessionAttachmentsProvider(widget.sessionId));
    final screenHeight = MediaQuery.sizeOf(context).height;
    final contentHeight = math.min(math.max(screenHeight * .7, 280.0), 620.0);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('مواد الجلسة'),
        content: SizedBox(
          width: 560,
          height: contentHeight,
          child: ListView(
            children: [
              Text(
                widget.sessionTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.brand,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'PDF وPPT وPPTX • حتى 25 MiB لكل ملف. تحفظ الملفات داخل مساحة التطبيق على هذا الجهاز فقط.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.danger.withValues(alpha: .08),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              files.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton.icon(
                  onPressed: () => ref.invalidate(
                    sessionAttachmentsProvider(widget.sessionId),
                  ),
                  icon: const Icon(Icons.refresh),
                  label: const Text(
                    'تعذر تحميل الملفات المحلية — إعادة المحاولة',
                  ),
                ),
                data: (items) => items.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          'لم تُضف ملفات لهذه الجلسة على هذا الجهاز بعد.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      )
                    : Column(
                        children: [
                          for (
                            var index = 0;
                            index < items.length;
                            index++
                          ) ...[
                            if (index > 0) const SizedBox(height: 8),
                            SessionAttachmentTile(
                              attachment: items[index],
                              busy: _busy,
                              onOpen: () => _open(items[index].id),
                              onDelete: () => _confirmDelete(
                                items[index].id,
                                items[index].fileName,
                              ),
                            ),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
          FilledButton.icon(
            onPressed: _busy ? null : _add,
            icon: const Icon(Icons.attach_file),
            label: Text(_busy ? 'جارٍ التنفيذ…' : 'إضافة ملف من الجهاز'),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    await _runBusy(() async {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      final added = await repository.addFromPicker(widget.sessionId);
      ref.invalidate(sessionAttachmentsProvider(widget.sessionId));
      if (added != null) _showMessage('حُفظ الملف على هذا الجهاز فقط.');
    });
  }

  Future<void> _open(String attachmentId) async {
    await _runBusy(() async {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      await repository.open(attachmentId);
    });
  }

  Future<void> _confirmDelete(String attachmentId, String fileName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الملف المحلي؟'),
        content: Text('سيُحذف «$fileName» من هذا الجهاز.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('حذف الملف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runBusy(() async {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      await repository.delete(attachmentId);
      ref.invalidate(sessionAttachmentsProvider(widget.sessionId));
      _showMessage('حُذف الملف من هذا الجهاز.');
    });
  }

  Future<void> _runBusy(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } on Object catch (error) {
      if (mounted) setState(() => _error = _safeMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  String _safeMessage(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('SessionAttachmentFailure: ', '')
      .replaceFirst('FileSystemException: ', '');
}
