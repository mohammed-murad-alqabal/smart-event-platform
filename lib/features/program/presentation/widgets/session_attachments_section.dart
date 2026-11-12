import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../domain/entities/cloud_session_attachment.dart';
import 'session_attachment_tile.dart';

class SessionAttachmentsSection extends ConsumerStatefulWidget {
  const SessionAttachmentsSection({
    super.key,
    required this.eventId,
    required this.sessionId,
  });

  final String eventId;
  final String sessionId;

  @override
  ConsumerState<SessionAttachmentsSection> createState() =>
      _SessionAttachmentsSectionState();
}

class _SessionAttachmentsSectionState
    extends ConsumerState<SessionAttachmentsSection> {
  String? _openingId;
  String? _downloadingId;
  String? _error;
  bool _cloudRequested = false;

  @override
  Widget build(BuildContext context) {
    final localState = ref.watch(sessionAttachmentsProvider(widget.sessionId));
    final cloudState = _cloudRequested
        ? ref.watch(
            cloudSessionAttachmentsProvider((widget.eventId, widget.sessionId)),
          )
        : null;
    final localFiles = localState.valueOrNull ?? const [];
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        title: const Text('مواد الجلسة'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          if (_error != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          ],
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'الملفات المحفوظة محلياً على هذا الجهاز',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: AppColors.brand,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (localState.isLoading && localFiles.isEmpty)
            const LinearProgressIndicator()
          else if (localState.hasError && localFiles.isEmpty)
            const Text(
              'تعذر تحميل قائمة الملفات المحلية.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            )
          else if (localFiles.isEmpty)
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'لا توجد ملفات محلية لهذه الجلسة.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            )
          else
            for (var index = 0; index < localFiles.length; index++) ...[
              if (index > 0) const SizedBox(height: 8),
              SessionAttachmentTile(
                attachment: localFiles[index],
                busy: _openingId == localFiles[index].id,
                onOpen: () => _open(localFiles[index].id),
              ),
            ],
          const SizedBox(height: 14),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'مواد سحابية لهذه الجلسة',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: AppColors.brand,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'تظهر الملفات عند موافقة المنظم ووجود تسجيل فعّال. سحب الموافقة لاحقاً لا يمحو نسخة نُزّلت مسبقاً.',
              style: TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ),
          const SizedBox(height: 8),
          if (!_cloudRequested)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  _cloudRequested = true;
                  _error = null;
                }),
                icon: const Icon(Icons.cloud_download_outlined),
                label: const Text('البحث عن مواد سحابية'),
              ),
            )
          else
            cloudState!.when(
              loading: () => const LinearProgressIndicator(),
              error: (_, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'لا توجد مواد متاحة حالياً أو تعذر التحقق من صلاحية الوصول والاتصال.',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  TextButton.icon(
                    onPressed: () => ref.invalidate(
                      cloudSessionAttachmentsProvider((
                        widget.eventId,
                        widget.sessionId,
                      )),
                    ),
                    icon: const Icon(Icons.refresh),
                    label: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
              data: (files) => files.isEmpty
                  ? const Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        'لا توجد ملفات سحابية لهذه الجلسة.',
                        style: TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    )
                  : Column(
                      children: [
                        for (var index = 0; index < files.length; index++) ...[
                          if (index > 0) const SizedBox(height: 8),
                          _CloudAttachmentTile(
                            attachment: files[index],
                            downloaded: localFiles.any(
                              (local) =>
                                  local.sessionId == files[index].sessionId &&
                                  local.sha256 == files[index].sha256 &&
                                  local.isAvailable,
                            ),
                            busy: _downloadingId == files[index].id,
                            onDownload: () => _download(files[index]),
                          ),
                        ],
                      ],
                    ),
            ),
        ],
      ),
    );
  }

  Future<void> _open(String id) async {
    setState(() {
      _openingId = id;
      _error = null;
    });
    try {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      await repository.open(id);
    } on Object catch (error) {
      if (mounted) setState(() => _error = _safeMessage(error));
    } finally {
      if (mounted) setState(() => _openingId = null);
    }
  }

  Future<void> _download(CloudSessionAttachment attachment) async {
    setState(() {
      _downloadingId = attachment.id;
      _error = null;
    });
    try {
      final service = await ref.read(
        sessionAttachmentCloudServiceProvider.future,
      );
      await service.download(attachment);
      if (!mounted) return;
      ref.invalidate(sessionAttachmentsProvider(widget.sessionId));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نُزّل الملف وحُفظ محلياً للتحقق دون اتصال.'),
        ),
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = _safeMessage(error));
    } finally {
      if (mounted) setState(() => _downloadingId = null);
    }
  }

  String _safeMessage(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('SessionAttachmentFailure: ', '')
      .replaceFirst('SessionAttachmentCloudException: ', '')
      .replaceFirst('FileSystemException: ', '');
}

class _CloudAttachmentTile extends StatelessWidget {
  const _CloudAttachmentTile({
    required this.attachment,
    required this.downloaded,
    required this.busy,
    required this.onDownload,
  });

  final CloudSessionAttachment attachment;
  final bool downloaded;
  final bool busy;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      leading: const Icon(Icons.cloud_outlined, color: AppColors.brand),
      title: Text(
        attachment.fileName,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        '${downloaded ? 'محفوظ محلياً • ' : ''}${attachment.extension.toUpperCase()} • ${_size(attachment.sizeBytes)}',
      ),
      trailing: IconButton(
        tooltip: downloaded
            ? 'إعادة تنزيل للتحقق أو إصلاح النسخة المحلية'
            : 'تنزيل إلى هذا الجهاز',
        onPressed: busy ? null : onDownload,
        icon: busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Icon(downloaded ? Icons.sync : Icons.download_outlined),
      ),
    ),
  );

  static String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
