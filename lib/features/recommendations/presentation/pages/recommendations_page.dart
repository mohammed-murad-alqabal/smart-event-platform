import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/ui_components.dart';

class RecommendationsPage extends ConsumerWidget {
  const RecommendationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(recommendationsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const EmptyStateView(
            title: 'تعذر إعداد التوصيات',
            message: 'حدث خطأ أثناء قراءة بياناتك المحلية. حاول مرة أخرى.',
            icon: Icons.error_outline,
          ),
          data: (sessions) => sessions.isEmpty
              ? const EmptyStateView(
                  title: 'لا توجد توصيات بعد',
                  message: 'ستظهر هنا الجلسات القادمة التي لم تقيّمها بعد.',
                  icon: Icons.auto_awesome_outlined,
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text(
                      'موصى به لك',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'اقتراحات محلية مبنية على الجلسات المحفوظة والتقييمات.',
                    ),
                    const SizedBox(height: 18),
                    ...sessions.map(
                      (session) => Card(
                        margin: const EdgeInsets.only(bottom: 12),
                        child: ListTile(
                          contentPadding: const EdgeInsets.all(14),
                          leading: const CircleAvatar(
                            backgroundColor: AppColors.brand,
                            child: Icon(
                              Icons.auto_awesome,
                              color: Colors.white,
                            ),
                          ),
                          title: Text(
                            session.title,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Text(
                              '${session.description}\n${session.startsAt.day}/${session.startsAt.month}/${session.startsAt.year} - ${session.startsAt.hour}:${session.startsAt.minute.toString().padLeft(2, '0')}',
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        );
  }
}
