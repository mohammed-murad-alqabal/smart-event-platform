import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';
import '../../domain/entities/session_attachment.dart';

class SessionAttachmentTile extends StatelessWidget {
  const SessionAttachmentTile({
    super.key,
    required this.attachment,
    required this.onOpen,
    this.onDelete,
    this.onCloudUpload,
    this.busy = false,
  });

  final SessionAttachment attachment;
  final VoidCallback? onOpen;
  final VoidCallback? onDelete;
  final VoidCallback? onCloudUpload;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(
                attachment.extension == 'pdf'
                    ? Icons.picture_as_pdf_outlined
                    : Icons.slideshow_outlined,
                color: AppColors.brand,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    attachment.fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${attachment.extension.toUpperCase()} • ${_formatSize(attachment.sizeBytes)}',
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                  if (!attachment.isAvailable)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text(
                        'الملف غير موجود محلياً.',
                        style: TextStyle(color: AppColors.danger, fontSize: 12),
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: attachment.isAvailable ? 'فتح الملف' : 'الملف غير متاح',
              onPressed: busy || !attachment.isAvailable ? null : onOpen,
              icon: busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.open_in_new_outlined),
            ),
            if (onCloudUpload != null)
              IconButton(
                tooltip: 'رفع نسخة سحابية',
                onPressed: busy ? null : onCloudUpload,
                icon: const Icon(Icons.cloud_upload_outlined),
              ),
            if (onDelete != null)
              IconButton(
                tooltip: 'حذف المرفق',
                onPressed: busy ? null : onDelete,
                color: AppColors.danger,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
      ),
    );
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024 * 1024) {
      final kilobytes = (bytes / 1024).ceil();
      return '$kilobytes KB';
    }
    final megabytes = bytes / (1024 * 1024);
    return '${megabytes.toStringAsFixed(1)} MB';
  }
}
