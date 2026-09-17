import 'package:flutter/material.dart';

import '../../app/app_models.dart';
import '../../app/app_theme.dart';

class EmptyStateView extends StatelessWidget {
  const EmptyStateView({super.key, required this.title, required this.message, this.icon = Icons.inbox_outlined});

  final String title;
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: AppColors.muted),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(message, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.muted), textAlign: TextAlign.center),
          ]),
        ),
      );
}

class EventCard extends StatelessWidget {
  const EventCard({super.key, required this.event, this.onTap});

  final DemoEvent event;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(height: 8, color: Color(event.color)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(event.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 12),
                _EventMeta(icon: Icons.calendar_month_outlined, text: event.date),
                const SizedBox(height: 6),
                _EventMeta(icon: Icons.location_on_outlined, text: event.location),
                const SizedBox(height: 6),
                _EventMeta(icon: Icons.people_outline, text: event.attendees),
              ]),
            ),
          ]),
        ),
      );
}

class _EventMeta extends StatelessWidget {
  const _EventMeta({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(children: [Icon(icon, size: 18, color: AppColors.accent), const SizedBox(width: 8), Expanded(child: Text(text))]);
}

class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: const Color(0xFFFFF4E8),
        child: const Row(children: [Icon(Icons.wifi_off, color: AppColors.accent, size: 18), SizedBox(width: 8), Expanded(child: Text('تعمل البيانات المحلية دون اتصال بالإنترنت'))]),
      );
}
