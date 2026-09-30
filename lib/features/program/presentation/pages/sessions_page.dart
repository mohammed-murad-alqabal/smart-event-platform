import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../ratings/presentation/pages/rate_session_dialog.dart';

class SessionsPage extends ConsumerWidget {
  const SessionsPage({super.key, required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('برنامج الفعالية')),
    body: ref
        .watch(sessionsProvider(eventId))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const EmptyStateView(
            title: 'تعذر تحميل الجلسات',
            message: 'حدث خطأ أثناء قراءة البرنامج المحلي.',
            icon: Icons.error_outline,
          ),
          data: (sessions) => sessions.isEmpty
              ? const EmptyStateView(
                  title: 'لا توجد جلسات',
                  message: 'لم تتم إضافة جلسات لهذه الفعالية بعد.',
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: sessions.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    final saved = ref.watch(
                      savedSessionControllerProvider(session.id),
                    );
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                CircleAvatar(
                                  backgroundColor: AppColors.brand,
                                  child: Text(
                                    '${session.startsAt.hour}:${session.startsAt.minute.toString().padLeft(2, '0')}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    session.title,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                                saved.when(
                                  data: (isSaved) => IconButton(
                                    tooltip: isSaved
                                        ? 'إزالة من الجلسات المحفوظة'
                                        : 'حفظ الجلسة',
                                    onPressed: () => ref
                                        .read(
                                          savedSessionControllerProvider(
                                            session.id,
                                          ).notifier,
                                        )
                                        .toggle(),
                                    icon: Icon(
                                      isSaved
                                          ? Icons.bookmark
                                          : Icons.bookmark_border,
                                      color: isSaved ? AppColors.accent : null,
                                    ),
                                  ),
                                  loading: () => const SizedBox.square(
                                    dimension: 24,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  ),
                                  error: (_, __) => IconButton(
                                    onPressed: () => ref
                                        .read(
                                          savedSessionControllerProvider(
                                            session.id,
                                          ).notifier,
                                        )
                                        .toggle(),
                                    icon: const Icon(Icons.refresh),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(session.description),
                            const SizedBox(height: 10),
                            ref
                                .watch(sessionRatingStatusProvider(session.id))
                                .when(
                                  loading: () => const Align(
                                    alignment: AlignmentDirectional.centerStart,
                                    child: LinearProgressIndicator(),
                                  ),
                                  error: (_, __) => const Text(
                                    'تعذر قراءة حالة التقييم.',
                                    style: TextStyle(color: AppColors.danger),
                                  ),
                                  data: (status) => status.rating != null
                                      ? Row(
                                          children: [
                                            const Icon(
                                              Icons.check_circle,
                                              color: AppColors.success,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              'تم التقييم: ${status.rating!.stars}/5',
                                            ),
                                          ],
                                        )
                                      : OutlinedButton.icon(
                                          onPressed: status.hasAttended
                                              ? () => showRateSessionDialog(
                                                  context,
                                                  ref,
                                                  sessionId: session.id,
                                                  sessionTitle: session.title,
                                                )
                                              : null,
                                          icon: const Icon(Icons.star_border),
                                          label: Text(
                                            status.hasAttended
                                                ? 'تقييم الجلسة'
                                                : 'التقييم بعد تسجيل الحضور',
                                          ),
                                        ),
                                ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
  );
}
