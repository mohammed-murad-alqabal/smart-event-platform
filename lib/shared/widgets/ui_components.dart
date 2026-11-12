import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/app_providers.dart';
import '../../app/app_theme.dart';
import '../../features/events/domain/entities/event.dart';

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.inbox_outlined,
  });
  final String title;
  final String message;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 56, color: AppColors.muted),
          const SizedBox(height: 16),
          Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, this.onTap});
  final Event event;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 8, color: AppColors.brand),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                _EventMeta(
                  icon: Icons.calendar_month_outlined,
                  text: _date(event.startsAt),
                ),
                const SizedBox(height: 6),
                _EventMeta(
                  icon: Icons.location_on_outlined,
                  text: event.displayLocation,
                ),
                const SizedBox(height: 6),
                _EventMeta(
                  icon: Icons.people_outline,
                  text: '${event.capacity} مقعد',
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  static String _date(DateTime value) =>
      '${value.day}/${value.month}/${value.year}';
}

class _EventMeta extends StatelessWidget {
  const _EventMeta({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 18, color: AppColors.accent),
      const SizedBox(width: 8),
      Expanded(child: Text(text)),
    ],
  );
}

class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(syncSnapshotProvider)
      .when(
        loading: () => const _SyncBanner(
          text: 'جارٍ قراءة حالة التخزين المحلي...',
          icon: Icons.storage_outlined,
        ),
        error: (_, __) => const _SyncBanner(
          text: 'التخزين المحلي متاح، تعذر قراءة طابور المزامنة',
          icon: Icons.warning_amber_outlined,
        ),
        data: (snapshot) => _SyncBanner(
          text: snapshot.pendingCount == 0
              ? 'البيانات محفوظة محلياً — لا توجد عمليات معلقة'
              : '${snapshot.pendingCount} عملية محلية بانتظار المزامنة',
          icon: snapshot.pendingCount == 0
              ? Icons.wifi_off
              : Icons.sync_problem_outlined,
        ),
      );
}

class _SyncBanner extends StatelessWidget {
  const _SyncBanner({required this.text, required this.icon});
  final String text;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    color: const Color(0xFFFFF4E8),
    child: Row(
      children: [
        Icon(icon, color: AppColors.accent, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
