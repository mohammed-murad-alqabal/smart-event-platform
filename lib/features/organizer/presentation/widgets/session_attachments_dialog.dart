import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../features/program/presentation/widgets/session_attachment_tile.dart';

Future<void> showSessionAttachmentsDialog(
  BuildContext context, {
  required String sessionId,
  required String sessionTitle,
}) => showDialog<void>(
  context: context,
  builder: (_) => SessionAttachmentsDialog(
    sessionId: sessionId,
    sessionTitle: sessionTitle,
  ),
);

class SessionAttachmentsDialog extends ConsumerStatefulWidget {
  const SessionAttachmentsDialog({
    super.key,
    required this.sessionId,
    required this.sessionTitle,
  });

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
    final attachments = ref.watch(sessionAttachmentsProvider(widget.sessionId));
    final screenHeight = MediaQuery.sizeOf(context).height;
    final contentHeight = math.min(math.max(screenHeight * .55, 220.0), 480.0);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        title: const Text('مواد الجلسة'),
        content: SizedBox(
          width: 520,
          height: contentHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                'PDF وPPT وPPTX • حتى 25 MiB لكل ملف. تُحفظ الملفات داخل التطبيق على هذا الجهاز فقط ولا تُرفع إلى السحابة حالياً.',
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
              Expanded(
                child: attachments.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (error, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('تعذر تحميل المواد المحلية.'),
                        TextButton.icon(
                          onPressed: () => ref.invalidate(
                            sessionAttachmentsProvider(widget.sessionId),
                          ),
                          icon: const Icon(Icons.refresh),
                          label: const Text('إعادة المحاولة'),
                        ),
                      ],
                    ),
                  ),
                  data: (files) => files.isEmpty
                      ? const Center(
                          child: Text(
                            'لم تُضف ملفات لهذه الجلسة على هذا الجهاز بعد.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.muted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: files.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final attachment = files[index];
                            return SessionAttachmentTile(
                              attachment: attachment,
                              busy: _busy,
                              onOpen: () => _open(attachment.id),
                              onDelete: () => _confirmDelete(
                                attachment.id,
                                attachment.fileName,
                              ),
                            );
                          },
                        ),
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
            label: Text(_busy ? 'جارٍ التنفيذ…' : 'إضافة ملف'),
          ),
        ],
      ),
    );
  }

  Future<void> _add() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      final added = await repository.addFromPicker(widget.sessionId);
      if (!mounted) return;
      ref.invalidate(sessionAttachmentsProvider(widget.sessionId));
      if (added != null) _showMessage('تم حفظ الملف محلياً.');
    } on Object catch (error) {
      if (mounted) setState(() => _error = _safeMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _open(String attachmentId) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      await repository.open(attachmentId);
    } on Object catch (error) {
      if (mounted) setState(() => _error = _safeMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmDelete(String attachmentId, String fileName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الملف؟'),
        content: Text('سيُحذف «$fileName» من تخزين هذا الجهاز.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      await repository.delete(attachmentId);
      if (!mounted) return;
      ref.invalidate(sessionAttachmentsProvider(widget.sessionId));
      _showMessage('تم حذف الملف.');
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
