import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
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
  String? _error;

  @override
  Widget build(BuildContext context) {
    final localState = ref.watch(sessionAttachmentsProvider(widget.sessionId));
    final localFiles = localState.valueOrNull ?? const [];
    return Card(
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        title: const Text('مواد الجلسة'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          const Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'ملفات محفوظة على هذا الجهاز',
              style: TextStyle(
                color: AppColors.brand,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (_error != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                _error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          if (localState.isLoading && localFiles.isEmpty)
            const LinearProgressIndicator()
          else if (localState.hasError && localFiles.isEmpty)
            TextButton.icon(
              onPressed: () =>
                  ref.invalidate(sessionAttachmentsProvider(widget.sessionId)),
              icon: const Icon(Icons.refresh),
              label: const Text('تعذر تحميل الملفات — إعادة المحاولة'),
            )
          else if (localFiles.isEmpty)
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                'لا توجد ملفات لهذه الجلسة على هذا الجهاز.',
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

  String _safeMessage(Object error) => error
      .toString()
      .replaceFirst('Bad state: ', '')
      .replaceFirst('SessionAttachmentFailure: ', '')
      .replaceFirst('FileSystemException: ', '');
}
