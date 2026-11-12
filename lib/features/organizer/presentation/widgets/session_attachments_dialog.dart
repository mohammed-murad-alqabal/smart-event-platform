import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../features/program/domain/entities/cloud_session_attachment.dart';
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
    final localFiles = ref.watch(sessionAttachmentsProvider(widget.sessionId));
    final consent = ref.watch(
      sessionAttachmentCloudConsentProvider(widget.eventId),
    );
    final cloudFiles = ref.watch(
      cloudSessionAttachmentsProvider((widget.eventId, widget.sessionId)),
    );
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
                'PDF وPPT وPPTX • حتى 25 MiB لكل ملف. تبقى الملفات محلية ما لم توافق للفعالية ثم ترفع كل ملف يدوياً.',
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 10),
              _ConsentPanel(
                state: consent,
                busy: _busy,
                onChanged: _confirmConsentChange,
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
              Text(
                'الملفات على هذا الجهاز',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: AppColors.brand,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              localFiles.when(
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
                data: (files) => files.isEmpty
                    ? const Text(
                        'لم تُضف ملفات لهذه الجلسة على هذا الجهاز بعد.',
                        style: TextStyle(color: AppColors.muted),
                      )
                    : Column(
                        children: [
                          for (
                            var index = 0;
                            index < files.length;
                            index++
                          ) ...[
                            if (index > 0) const SizedBox(height: 8),
                            SessionAttachmentTile(
                              attachment: files[index],
                              busy: _busy,
                              onOpen: () => _open(files[index].id),
                              onDelete: () => _confirmDeleteLocal(
                                files[index].id,
                                files[index].fileName,
                              ),
                              onCloudUpload:
                                  files[index].isAvailable &&
                                      consent.valueOrNull?.available == true &&
                                      consent.valueOrNull?.enabled == true
                                  ? () => _confirmUpload(
                                      files[index].id,
                                      files[index].fileName,
                                    )
                                  : null,
                            ),
                          ],
                        ],
                      ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'النسخ السحابية لهذه الجلسة',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.brand,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'تحديث النسخ السحابية',
                    onPressed: _busy
                        ? null
                        : () => ref.invalidate(
                            cloudSessionAttachmentsProvider((
                              widget.eventId,
                              widget.sessionId,
                            )),
                          ),
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              cloudFiles.when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => const Text(
                  'تعذر قراءة النسخ السحابية حالياً. تحقق من الاتصال أو صلاحية الوصول.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                data: (files) => files.isEmpty
                    ? const Text(
                        'لا توجد نسخ سحابية لهذه الجلسة.',
                        style: TextStyle(color: AppColors.muted),
                      )
                    : Column(
                        children: [
                          for (
                            var index = 0;
                            index < files.length;
                            index++
                          ) ...[
                            if (index > 0) const SizedBox(height: 8),
                            _CloudFileTile(
                              file: files[index],
                              busy: _busy,
                              onDelete: () => _confirmDeleteCloud(files[index]),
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
            label: Text(_busy ? 'جارٍ التنفيذ…' : 'إضافة ملف محلي'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmConsentChange(bool enabled) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          enabled ? 'مشاركة مواد الفعالية سحابياً؟' : 'إيقاف الوصول السحابي؟',
        ),
        content: Text(
          enabled
              ? 'ستبقى الملفات محلية حتى تضغط رفعاً لكل ملف. يستطيع كل مسجل فعّال في الفعالية مشاهدة اسم الملف وامتداده وحجمه واسم الجلسة وتنزيل نسخة محلية لا يمكن سحبها لاحقاً. قد يتضمن اسم الملف بيانات شخصية؛ راجعه قبل كل رفع. يستطيع المنظم حذف النسخة السحابية. يعمل التنظيف المجدول يومياً عند 02:00 UTC ويحذف في أول تشغيل ناجح بعد 90 يوماً من نهاية الفعالية، وقد يتأخر إذا تعطلت الوظيفة. حذف الفعالية من التطبيق يلغي النشر ويسحب الموافقة ويمنع وصولاً جديداً لكنه لا يحذف النسخ السحابية فوراً؛ الحذف الخادمي الصريح لسجل الفعالية يطلق purge مع إعادة المحاولة. يتطلب التنظيف نشر Firebase Rules وFunctions؛ وحتى ذلك الحين احذف كل نسخة سحابية يدوياً قبل حذف الفعالية.'
              : 'سيُمنع الوصول والتنزيل الجديد للمشاركين. لا يحذف هذا الإجراء النسخ السحابية القديمة أو النسخ التي سبق تنزيلها؛ يمكن للمنظم حذف النسخ السحابية من القائمة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(enabled ? 'أوافق وأفعّل' : 'إيقاف الوصول'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runBusy(() async {
      final service = await ref.read(
        sessionAttachmentCloudServiceProvider.future,
      );
      await service.setConsent(widget.eventId, enabled: enabled);
      ref.invalidate(sessionAttachmentCloudConsentProvider(widget.eventId));
      ref.invalidate(
        cloudSessionAttachmentsProvider((widget.eventId, widget.sessionId)),
      );
      _showMessage(
        enabled
            ? 'فُعّلت موافقة التخزين السحابي للفعالية.'
            : 'أُوقف وصول المشاركين إلى الملفات السحابية.',
      );
    });
  }

  Future<void> _confirmUpload(String id, String fileName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('رفع نسخة سحابية؟'),
        content: Text(
          'سيُرفع «$fileName» ويظهر اسمه ونوعه وحجمه لكل مسجل فعّال في الفعالية، ويمكنه تنزيله محلياً. سيبقى الأصل المحلي كما هو.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('رفع الملف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runBusy(() async {
      final service = await ref.read(
        sessionAttachmentCloudServiceProvider.future,
      );
      await service.upload(
        eventId: widget.eventId,
        sessionId: widget.sessionId,
        attachmentId: id,
      );
      ref.invalidate(
        cloudSessionAttachmentsProvider((widget.eventId, widget.sessionId)),
      );
      _showMessage('رُفعت نسخة سحابية للملف.');
    });
  }

  Future<void> _confirmDeleteCloud(CloudSessionAttachment file) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف النسخة السحابية؟'),
        content: Text(
          'سيُحذف «${file.fileName}» من Firebase Storage. لا تُحذف النسخ التي نزّلها المشاركون سابقاً.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('حذف النسخة السحابية'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _runBusy(() async {
      final service = await ref.read(
        sessionAttachmentCloudServiceProvider.future,
      );
      await service.deleteCloud(file);
      ref.invalidate(
        cloudSessionAttachmentsProvider((widget.eventId, widget.sessionId)),
      );
      _showMessage('حُذفت النسخة السحابية.');
    });
  }

  Future<void> _add() async {
    await _runBusy(() async {
      final repository = await ref.read(
        sessionAttachmentRepositoryProvider.future,
      );
      final added = await repository.addFromPicker(widget.sessionId);
      ref.invalidate(sessionAttachmentsProvider(widget.sessionId));
      if (added != null) _showMessage('تم حفظ الملف محلياً فقط.');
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

  Future<void> _confirmDeleteLocal(String attachmentId, String fileName) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف النسخة المحلية؟'),
        content: Text(
          'سيُحذف «$fileName» من هذا الجهاز فقط؛ استخدم قسم النسخ السحابية لحذف النسخة البعيدة.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف محلي'),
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
      _showMessage('حُذفت النسخة المحلية فقط.');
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
      .replaceFirst('SessionAttachmentCloudException: ', '')
      .replaceFirst('FileSystemException: ', '');
}

class _ConsentPanel extends StatelessWidget {
  const _ConsentPanel({
    required this.state,
    required this.busy,
    required this.onChanged,
  });

  final AsyncValue<AttachmentCloudConsent> state;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Card(
    color: AppColors.brand.withValues(alpha: .04),
    child: state.when(
      loading: () => const ListTile(
        leading: SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text('التحقق من موافقة الفعالية…'),
      ),
      error: (_, _) => const ListTile(
        leading: Icon(Icons.cloud_off_outlined, color: AppColors.muted),
        title: Text('تعذر قراءة موافقة التخزين السحابي.'),
        subtitle: Text('تبقى الملفات محلية؛ أعد المحاولة عند توفر الاتصال.'),
      ),
      data: (consent) => consent.available
          ? SwitchListTile.adaptive(
              value: consent.enabled,
              onChanged: busy ? null : onChanged,
              title: const Text('موافقة سحابية لهذه الفعالية'),
              subtitle: const Text(
                'كل مسجل فعّال يرى اسم/نوع/حجم ملفات الجلسات ويمكنه تنزيلها؛ الرفع لكل ملف يدوي.',
              ),
            )
          : const ListTile(
              leading: Icon(Icons.cloud_off_outlined, color: AppColors.muted),
              title: Text('النسخ السحابي غير متاح بعد'),
              subtitle: Text(
                'يجب نشر الفعالية في الكتالوج العام أولاً. تبقى الملفات محلية.',
              ),
            ),
    ),
  );
}

class _CloudFileTile extends StatelessWidget {
  const _CloudFileTile({
    required this.file,
    required this.busy,
    required this.onDelete,
  });

  final CloudSessionAttachment file;
  final bool busy;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: ListTile(
      leading: const Icon(Icons.cloud_done_outlined, color: AppColors.brand),
      title: Text(file.fileName, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${file.extension.toUpperCase()} • ${_size(file.sizeBytes)}',
      ),
      trailing: IconButton(
        tooltip: 'حذف النسخة السحابية',
        onPressed: busy ? null : onDelete,
        color: AppColors.danger,
        icon: const Icon(Icons.delete_outline),
      ),
    ),
  );

  static String _size(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
