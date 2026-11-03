import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../ratings/presentation/pages/rate_session_dialog.dart';
import '../../data/repositories/room_repository_impl.dart';
import '../../data/repositories/speaker_repository_impl.dart';
import '../../domain/entities/room.dart';
import '../../domain/entities/session.dart';
import '../../domain/entities/speaker.dart';

final sessionRelatedInfoProvider =
    FutureProvider.family<SessionRelatedInfo, Session>((ref, session) async {
      final data = await ref.watch(localAppDataProvider.future);
      final room = session.roomId == null
          ? null
          : await RoomRepositoryImpl(data.database).findById(session.roomId!);
      final speaker = session.speakerId == null
          ? null
          : await SpeakerRepositoryImpl(data.database)
                .findById(session.speakerId!);
      return SessionRelatedInfo(room: room, speaker: speaker);
    });

class SessionsPage extends ConsumerWidget {
  const SessionsPage({super.key, required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: const Text(
          'جلسات المؤتمر',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: ref
            .watch(sessionsProvider(eventId))
            .when(
              loading: () =>
                  const LoadingView(message: 'جاري تحميل جلسات الفعالية...'),
              error: (error, _) => ErrorView(
                message: 'تعذر تحميل الجلسات المحلية: $error',
                onRetry: () => ref.invalidate(sessionsProvider(eventId)),
              ),
              data: (sessions) {
                if (sessions.isEmpty) {
                  return const EmptyStateView(
                    title: 'لا توجد جلسات',
                    message: 'لم تتم إضافة جلسات لهذه الفعالية بعد.',
                    icon: Icons.event_note_outlined,
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
                  itemCount: sessions.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 14),
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    return _SessionCard(
                      session: session,
                      number: index + 1,
                      onTap: () => _showSessionDetails(context, session),
                    );
                  },
                );
              },
            ),
      ),
    );
  }
}

class _SessionCard extends ConsumerWidget {
  const _SessionCard({
    required this.session,
    required this.number,
    required this.onTap,
  });

  final Session session;
  final int number;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedSessionControllerProvider(session.id));
    final related = ref.watch(sessionRelatedInfoProvider(session));

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: Color(0xFFE7ECEC)),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brand,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'الجلسة $number',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  _SaveButton(
                    state: saved,
                    onPressed: () => _toggleSave(context, ref, session.id),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                session.title,
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppColors.brand,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 10),
              related.when(
                loading: () => const Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: SizedBox(
                    width: 78,
                    child: LinearProgressIndicator(minHeight: 2),
                  ),
                ),
                error: (_, __) => const _RelatedText(
                  icon: Icons.person_outline,
                  text: 'بيانات المتحدث غير متاحة محلياً',
                ),
                data: (info) => _RelatedText(
                  icon: Icons.person_outline,
                  text: info.speaker?.name ?? 'المتحدث غير محدد',
                ),
              ),
              const SizedBox(height: 9),
              _SessionMeta(
                icon: Icons.schedule_outlined,
                text:
                    '${_formatTime(session.startsAt)} - ${_formatTime(session.endsAt)}',
              ),
              const SizedBox(height: 7),
              related.when(
                loading: () => const SizedBox(height: 20),
                error: (_, __) => const _RelatedText(
                  icon: Icons.location_on_outlined,
                  text: 'القاعة غير متاحة محلياً',
                ),
                data: (info) => _SessionMeta(
                  icon: Icons.location_on_outlined,
                  text: info.room?.name ?? 'القاعة غير محددة',
                ),
              ),
              const SizedBox(height: 11),
              Text(
                _formatDate(session.startsAt),
                textAlign: TextAlign.right,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: onTap,
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: const Text('عرض التفاصيل والتقييم'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SaveButton extends StatelessWidget {
  const _SaveButton({required this.state, required this.onPressed});

  final AsyncValue<bool> state;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return state.when(
      loading: () => const SizedBox(
        width: 76,
        height: 38,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      ),
      error: (_, __) => OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.refresh, size: 17),
        label: const Text('إعادة'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.danger,
          side: const BorderSide(color: AppColors.danger),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      ),
      data: (isSaved) => OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(isSaved ? Icons.bookmark : Icons.bookmark_border, size: 18),
        label: Text(isSaved ? 'محفوظ' : 'حفظ'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.accent,
          side: const BorderSide(color: AppColors.accent),
          padding: const EdgeInsets.symmetric(horizontal: 10),
        ),
      ),
    );
  }
}

class _SessionDetailsSheet extends ConsumerWidget {
  const _SessionDetailsSheet({required this.session});

  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedSessionControllerProvider(session.id));
    final related = ref.watch(sessionRelatedInfoProvider(session));

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
          child: ListView(
            shrinkWrap: true,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.muted.withValues(alpha: .35),
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      session.title,
                      style: const TextStyle(
                        color: AppColors.brand,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        height: 1.35,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: 'إغلاق',
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Card(
                color: AppColors.brand.withValues(alpha: .06),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: related.when(
                    loading: () => const LinearProgressIndicator(),
                    error: (_, __) => const Text(
                      'تعذر قراءة بيانات المتحدث والقاعة من التخزين المحلي.',
                      style: TextStyle(color: AppColors.danger),
                    ),
                    data: (info) => Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _DetailMeta(
                          icon: Icons.person_outline,
                          label: 'المتحدث',
                          value: info.speaker?.name ?? 'غير محدد',
                        ),
                        if (info.speaker?.bio.trim().isNotEmpty ?? false) ...[
                          const SizedBox(height: 5),
                          Text(
                            info.speaker!.bio,
                            style: const TextStyle(color: AppColors.muted),
                          ),
                        ],
                        const Divider(height: 24),
                        _DetailMeta(
                          icon: Icons.calendar_month_outlined,
                          label: 'التاريخ',
                          value: _formatDate(session.startsAt),
                        ),
                        const SizedBox(height: 9),
                        _DetailMeta(
                          icon: Icons.schedule_outlined,
                          label: 'الوقت',
                          value:
                              '${_formatTime(session.startsAt)} - ${_formatTime(session.endsAt)}',
                        ),
                        const SizedBox(height: 9),
                        _DetailMeta(
                          icon: Icons.location_on_outlined,
                          label: 'القاعة',
                          value: info.room?.name ?? 'غير محددة',
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'عن الجلسة',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.brand,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                session.description.trim().isEmpty
                    ? 'لم يُسجّل وصف لهذه الجلسة.'
                    : session.description,
                style: const TextStyle(
                  color: AppColors.muted,
                  height: 1.65,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context)
                    .pushNamed(AppRoutes.sessionDetails, arguments: session),
                icon: const Icon(Icons.open_in_full),
                label: const Text('فتح صفحة تفاصيل الجلسة'),
              ),
              const SizedBox(height: 16),
              _SaveButton(
                state: saved,
                onPressed: () => _toggleSave(context, ref, session.id),
              ),
              const SizedBox(height: 18),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'تقييم الجلسة',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.brand,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ref
                          .watch(sessionRatingStatusProvider(session.id))
                          .when(
                            loading: () => const LinearProgressIndicator(),
                            error: (error, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  'تعذر قراءة حالة التقييم: $error',
                                  style: const TextStyle(
                                    color: AppColors.danger,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => ref.invalidate(
                                    sessionRatingStatusProvider(session.id),
                                  ),
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('إعادة المحاولة'),
                                ),
                              ],
                            ),
                            data: (status) {
                              if (status.rating != null) {
                                return Row(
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
                                );
                              }
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  OutlinedButton.icon(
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
                                  if (!status.hasAttended)
                                    const Padding(
                                      padding: EdgeInsets.only(top: 7),
                                      child: Text(
                                        'لا يمكن إرسال تقييم قبل تسجيل حضورك في الجلسة.',
                                        style: TextStyle(
                                          color: AppColors.muted,
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SessionRelatedInfo {
  const SessionRelatedInfo({this.room, this.speaker});

  final Room? room;
  final Speaker? speaker;
}

class _SessionMeta extends StatelessWidget {
  const _SessionMeta({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => _RelatedText(icon: icon, text: text);
}

class _RelatedText extends StatelessWidget {
  const _RelatedText({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 19, color: AppColors.brand),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          textAlign: TextAlign.right,
          style: const TextStyle(color: AppColors.muted),
        ),
      ),
    ],
  );
}

class _DetailMeta extends StatelessWidget {
  const _DetailMeta({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.accent, size: 21),
      const SizedBox(width: 9),
      Text('$label: ', style: const TextStyle(fontWeight: FontWeight.w700)),
      Expanded(child: Text(value)),
    ],
  );
}

Future<void> _showSessionDetails(BuildContext context, Session session) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _SessionDetailsSheet(session: session),
  );
}

Future<void> _toggleSave(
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

String _formatDate(DateTime value) =>
    '${value.day}/${value.month}/${value.year}';

String _formatTime(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final period = value.hour < 12 ? 'ص' : 'م';
  return '$hour:${value.minute.toString().padLeft(2, '0')} $period';
}
