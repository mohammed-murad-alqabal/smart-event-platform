import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../program/data/repositories/speaker_repository_impl.dart';
import '../../../program/domain/entities/session.dart';
import '../../../program/domain/entities/speaker.dart';

final _recommendationSpeakerProvider = FutureProvider.family<Speaker?, String>((
  ref,
  speakerId,
) async {
  final data = await ref.watch(localAppDataProvider.future);
  return SpeakerRepositoryImpl(data.database).findById(speakerId);
});

class RecommendationsPage extends ConsumerWidget {
  const RecommendationsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: Theme.of(context).textTheme.bodyMedium!,
        child: ref
            .watch(recommendationsProvider)
            .when(
              loading: () =>
                  const LoadingView(message: 'جاري إعداد التوصيات المحلية...'),
              error: (error, _) => ErrorView(
                message: 'تعذر إعداد التوصيات المحلية: $error',
                onRetry: () => ref.invalidate(recommendationsProvider),
              ),
              data: (sessions) {
                if (sessions.isEmpty) {
                  return const EmptyStateView(
                    title: 'لا توجد توصيات بعد',
                    message: 'ستظهر هنا الجلسات القادمة التي لم تقيّمها بعد، بناءً على بياناتك المحلية.',
                    icon: Icons.auto_awesome_outlined,
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                  itemCount: sessions.length + 1,
                  separatorBuilder: (_, index) =>
                      SizedBox(height: index == 0 ? 0 : 12),
                  itemBuilder: (context, index) {
                    if (index == 0) return const _RecommendationsHeader();
                    final session = sessions[index - 1];
                    return _RecommendationCard(session: session, rank: index);
                  },
                );
              },
            ),
      ),
    );
  }
}

class _RecommendationsHeader extends StatelessWidget {
  const _RecommendationsHeader();

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
    decoration: const BoxDecoration(
      color: AppColors.brand,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(26)),
    ),
    child: Row(
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.accent, width: 2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.auto_awesome,
            color: AppColors.accent,
            size: 27,
          ),
        ),
        const SizedBox(width: 13),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'جلسات مقترحة لك',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'محلياً: ترتيب تقديري من محاورك وتفضيلات جلسات مكتملة حضرتها، وقد يستفيد من تقييمات محلية مؤهلة لأقران عند توافرها. ليس تقييماً فعلياً للجلسة. لا يرفع حساب التوصية بياناتك؛ ومزامنة تقييماتك منفصلة وتتطلب موافقتك.',
                style: TextStyle(color: Colors.white70, height: 1.45),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _RecommendationCard extends ConsumerWidget {
  const _RecommendationCard({required this.session, required this.rank});

  final Session session;
  final int rank;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedSessionControllerProvider(session.id));
    final speaker = session.speakerId == null
        ? null
        : ref.watch(_recommendationSpeakerProvider(session.speakerId!));

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE7ECEC)),
      ),
      child: InkWell(
        onTap: () => Navigator.pushNamed(
          context,
          AppRoutes.sessionDetails,
          arguments: session,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '$rank',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      session.title,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: AppColors.brand,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        height: 1.35,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  _RecommendationSaveButton(
                    state: saved,
                    onPressed: () =>
                        _toggleRecommendationSave(context, ref, session.id),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.brand.withValues(alpha: .09),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    child: Text(
                      'اقتراح محلي',
                      style: TextStyle(
                        color: AppColors.brand,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                session.description.trim().isEmpty
                    ? 'جلسة قادمة من برنامج الفعالية.'
                    : session.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.right,
                style: const TextStyle(color: AppColors.muted, height: 1.45),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 19,
                    color: AppColors.brand,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: speaker == null
                        ? const Text(
                            'المتحدث غير محدد',
                            style: TextStyle(color: AppColors.muted),
                          )
                        : speaker.when(
                            loading: () => const Text('جاري قراءة المتحدث...'),
                            error: (_, __) => const Text(
                              'بيانات المتحدث غير متاحة محلياً',
                              style: TextStyle(color: AppColors.muted),
                            ),
                            data: (value) => Text(
                              value?.name ?? 'المتحدث غير محدد',
                              style: const TextStyle(color: AppColors.muted),
                            ),
                          ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.schedule_outlined,
                    size: 19,
                    color: AppColors.brand,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    '${_formatTime(session.startsAt)} - ${_formatTime(session.endsAt)}',
                    style: const TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 4,
                  children: [
                    TextButton.icon(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        AppRoutes.sessionDetails,
                        arguments: session,
                      ),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('تفاصيل الجلسة'),
                    ),
                    TextButton.icon(
                      onPressed: () => Navigator.pushNamed(
                        context,
                        AppRoutes.eventDetails,
                        arguments: session.eventId,
                      ),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: const Text('تفاصيل الفعالية'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecommendationSaveButton extends StatelessWidget {
  const _RecommendationSaveButton({
    required this.state,
    required this.onPressed,
  });

  final AsyncValue<bool> state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'حفظ الجلسة',
      child: state.when(
        loading: () => const SizedBox.square(
          dimension: 42,
          child: Center(
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        ),
        error: (_, __) => IconButton(
          onPressed: onPressed,
          tooltip: 'إعادة محاولة الحفظ',
          icon: const Icon(Icons.refresh, color: AppColors.danger),
        ),
        data: (isSaved) => IconButton(
          onPressed: onPressed,
          tooltip: isSaved ? 'إزالة من المحفوظات' : 'حفظ الجلسة',
          icon: Icon(
            isSaved ? Icons.favorite : Icons.favorite_border,
            color: isSaved ? AppColors.accent : AppColors.brand,
            size: 29,
          ),
        ),
      ),
    );
  }
}

Future<void> _toggleRecommendationSave(
  BuildContext context,
  WidgetRef ref,
  String sessionId,
) async {
  await ref.read(savedSessionControllerProvider(sessionId).notifier).toggle();
  if (!context.mounted) return;
  final result = ref.read(savedSessionControllerProvider(sessionId));
  final message = result.hasError
      ? 'تعذر تحديث الحفظ المحلي: ${result.error}'
      : result.value == true
      ? 'تم حفظ الجلسة محلياً.'
      : 'تمت إزالة الجلسة من المحفوظات المحلية.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

String _formatTime(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final period = value.hour < 12 ? 'ص' : 'م';
  return '$hour:${value.minute.toString().padLeft(2, '0')} $period';
}
