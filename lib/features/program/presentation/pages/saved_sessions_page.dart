import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../../shared/widgets/state_views.dart';

class SavedSessionsPage extends ConsumerWidget {
  const SavedSessionsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final savedState = ref.watch(savedSessionsProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('الجلسات المحفوظة'),
          actions: [
            IconButton(
              onPressed: () => ref.invalidate(savedSessionsProvider),
              tooltip: 'تحديث',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: savedState.when(
          loading: () =>
              const LoadingView(message: 'جاري تحميل جلساتك المحفوظة...'),
          error: (error, _) => ErrorView(
            message: 'تعذر تحميل الجلسات المحفوظة محلياً: $error',
            onRetry: () => ref.invalidate(savedSessionsProvider),
          ),
          data: (items) {
            if (items.isEmpty) {
              return const EmptyStateView(
                title: 'لا توجد جلسات محفوظة',
                message:
                    'احفظ جلسة من التوصيات أو من برنامج الفعالية لتظهر هنا.',
                icon: Icons.bookmark_border,
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _SavedSessionCard(
                item: items[index],
                onRemove: () => _remove(context, ref, items[index].session.id),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    String sessionId,
  ) async {
    await ref.read(savedSessionControllerProvider(sessionId).notifier).remove();
    if (!context.mounted) return;
    final state = ref.read(savedSessionControllerProvider(sessionId));
    final message = state.hasError
        ? 'تعذر إزالة الجلسة: ${state.error}'
        : 'تمت إزالة الجلسة من المحفوظات المحلية.';
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _SavedSessionCard extends StatelessWidget {
  const _SavedSessionCard({required this.item, required this.onRemove});

  final SavedSessionListItem item;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.session.title,
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: AppColors.brand,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.event?.title ?? 'الفعالية غير متاحة محلياً',
            textAlign: TextAlign.right,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 8),
          Text(
            '${_formatDate(item.session.startsAt)} • ${_formatTime(item.session.startsAt)} - ${_formatTime(item.session.endsAt)}',
            textAlign: TextAlign.right,
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.sessionDetails,
                    arguments: item.session,
                  ),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('تفاصيل الجلسة'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onRemove,
                tooltip: 'إزالة الحفظ',
                color: AppColors.danger,
                icon: const Icon(Icons.bookmark_remove_outlined),
              ),
            ],
          ),
          if (item.event != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.eventDetails,
                  arguments: item.event!.id,
                ),
                icon: const Icon(Icons.event_outlined, size: 18),
                label: const Text('تفاصيل الفعالية'),
              ),
            ),
        ],
      ),
    ),
  );
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  return '${local.day}/${local.month}/${local.year}';
}

String _formatTime(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  return '$hour:${local.minute.toString().padLeft(2, '0')} ${local.hour < 12 ? 'ص' : 'م'}';
}
