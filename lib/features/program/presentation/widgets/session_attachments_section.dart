import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import 'session_attachment_tile.dart';

class SessionAttachmentsSection extends ConsumerStatefulWidget {
  const SessionAttachmentsSection({super.key, required this.sessionId});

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
    final attachments = ref.watch(sessionAttachmentsProvider(widget.sessionId));
    return attachments.when(
      loading: () => const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(),
      ),
      error: (_, _) => const SizedBox.shrink(),
      data: (files) {
        if (files.isEmpty) return const SizedBox.shrink();
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'مواد الجلسة',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: AppColors.brand,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'هذه الملفات محفوظة محلياً على هذا الجهاز.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ],
                const SizedBox(height: 10),
                for (var index = 0; index < files.length; index++) ...[
                  if (index > 0) const SizedBox(height: 8),
                  SessionAttachmentTile(
                    attachment: files[index],
                    busy: _openingId == files[index].id,
                    onOpen: () => _open(files[index].id),
                  ),
                ],
              ],
            ),
          ),
        );
      },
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
