import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/local_app_data.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../events/domain/entities/event.dart';
import '../../../ratings/presentation/pages/rate_session_dialog.dart';
import '../../domain/entities/session.dart';
import '../widgets/session_attachments_section.dart';

class SessionDetailsPage extends ConsumerWidget {
  const SessionDetailsPage({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final storedSessionState = ref.watch(
      participantSessionDetailProvider(session.id),
    );
    if (storedSessionState.isLoading) {
      return _gatedView(
        context,
        loading: true,
        message: '',
        onRetry: () =>
            ref.invalidate(participantSessionDetailProvider(session.id)),
      );
    }
    final activeSession = storedSessionState.asData?.value;
    if (storedSessionState.hasError ||
        activeSession == null ||
        activeSession.eventId != session.eventId) {
      return _gatedView(
        context,
        message: 'هذه الجلسة غير متاحة للمشاركين على هذا الجهاز.',
        onRetry: () =>
            ref.invalidate(participantSessionDetailProvider(session.id)),
      );
    }

    final eventState = ref.watch(eventProvider(activeSession.eventId));
    if (eventState.isLoading) {
      return _gatedView(
        context,
        loading: true,
        message: '',
        onRetry: () => ref.invalidate(eventProvider(activeSession.eventId)),
      );
    }
    final event = eventState.asData?.value;
    if (eventState.hasError || event == null || !event.isPublished) {
      return _gatedView(
        context,
        message: 'هذه الجلسة غير متاحة للمشاركين على هذا الجهاز.',
        onRetry: () => ref.invalidate(eventProvider(activeSession.eventId)),
      );
    }

    final ratingState = ref.watch(
      sessionRatingStatusProvider(activeSession.id),
    );
    final savedState = ref.watch(
      savedSessionControllerProvider(activeSession.id),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            _SessionHeader(onBack: () => Navigator.of(context).maybePop()),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                children: [
                  _SessionCard(
                    session: activeSession,
                    eventState: eventState,
                    onRetryEvent: () =>
                        ref.invalidate(eventProvider(activeSession.eventId)),
                  ),
                  const SizedBox(height: 14),
                  _RatingCard(
                    state: ratingState,
                    onRetry: () => ref.invalidate(
                      sessionRatingStatusProvider(activeSession.id),
                    ),
                    onRate: () => showRateSessionDialog(
                      context,
                      ref,
                      sessionId: activeSession.id,
                      sessionTitle: activeSession.title,
                    ),
                  ),
                  const SizedBox(height: 14),
                  _SavedButton(
                    state: savedState,
                    onPressed: () async {
                      await ref
                          .read(
                            savedSessionControllerProvider(activeSession.id)
                                .notifier,
                          )
                          .toggle();
                      if (!context.mounted) return;
                      final result = ref.read(
                        savedSessionControllerProvider(activeSession.id),
                      );
                      final message = result.hasError
                          ? 'تعذر تحديث جدولك المحلي: ${_safeMessage(result.error!)}'
                          : result.value == true
                          ? 'أضيفت الجلسة إلى جدولك المحلي.'
                          : 'أزيلت الجلسة من جدولك المحلي.';
                      ScaffoldMessenger.of(context)
                          .showSnackBar(SnackBar(content: Text(message)));
                    },
                  ),
                  const SizedBox(height: 14),
                  SessionAttachmentsSection(
                    eventId: activeSession.eventId,
                    sessionId: activeSession.id,
                  ),
                ],
              ),
            ),
            DesignBottomNav(
              selectedIndex: 0,
              onTap: (index) => _navigate(context, index),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gatedView(
    BuildContext context, {
    required String message,
    required VoidCallback onRetry,
    bool loading = false,
  }) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          _SessionHeader(onBack: () => Navigator.of(context).maybePop()),
          Expanded(
            child: Center(
              child: loading
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(message, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: onRetry,
                            child: const Text('إعادة المحاولة'),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
          DesignBottomNav(
            selectedIndex: 0,
            onTap: (index) => _navigate(context, index),
          ),
        ],
      ),
    ),
  );

  void _navigate(BuildContext context, int index) {
    final route = switch (index) {
      0 => AppRoutes.home,
      1 => AppRoutes.recommendations,
      2 => AppRoutes.contacts,
      _ => AppRoutes.profile,
    };
    Navigator.of(context).pushNamedAndRemoveUntil(route, (_) => false);
  }
}

class _SessionHeader extends StatelessWidget {
  const _SessionHeader({required this.onBack});
  final VoidCallback onBack;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
    decoration: const BoxDecoration(
      color: AppColors.brand,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(34)),
    ),
    child: Row(
      children: [
        IconButton(
          tooltip: 'العودة',
          onPressed: onBack,
          color: Colors.white,
          icon: const Icon(Icons.arrow_back),
        ),
        const Expanded(
          child: Column(
            children: [
              Text(
                'تفاصيل الجلسة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
              SizedBox(height: 4),
              Text(
                'Smart Event Platform',
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 13,
                  fontFamily: 'Roboto',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );
}

class _SessionCard extends StatelessWidget {
  const _SessionCard({
    required this.session,
    required this.eventState,
    required this.onRetryEvent,
  });
  final Session session;
  final AsyncValue<Event?> eventState;
  final VoidCallback onRetryEvent;
  @override
  Widget build(BuildContext context) => DesignCard(
    padding: const EdgeInsets.all(18),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          session.title,
          textAlign: TextAlign.right,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 14),
        Text(
          session.description.trim().isEmpty
              ? 'لا يوجد وصف إضافي لهذه الجلسة.'
              : session.description,
          textAlign: TextAlign.right,
          style: Theme.of(context).textTheme.bodyLarge
              ?.copyWith(color: AppColors.muted, height: 1.6),
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _SessionMeta(
              icon: Icons.calendar_month_outlined,
              label: _arabicDate(session.startsAt),
            ),
            _SessionMeta(
              icon: Icons.schedule_outlined,
              label: '${_time(session.startsAt)} – ${_time(session.endsAt)}',
            ),
            if (session.maxAttendees != null)
              _SessionMeta(
                icon: Icons.people_outline,
                label: 'السعة ${session.maxAttendees} مقعداً',
              ),
          ],
        ),
        const SizedBox(height: 18),
        eventState.when(
          loading: () => const LoadingView(message: 'جارٍ تحميل الفعالية…'),
          error: (_, _) => ErrorView(
            message: 'تعذر تحميل الفعالية المرتبطة بهذه الجلسة.',
            onRetry: onRetryEvent,
          ),
          data: (event) => event == null
              ? const EmptyView(
                  message: 'الفعالية المرتبطة لم تعد متاحة محلياً.',
                )
              : OutlinedButton.icon(
                  onPressed: () => Navigator.of(context)
                      .pushNamed(AppRoutes.eventDetails, arguments: event.id),
                  icon: const Icon(Icons.event_outlined),
                  label: Text('الفعالية: ${event.title}'),
                ),
        ),
      ],
    ),
  );
}

class _RatingCard extends StatelessWidget {
  const _RatingCard({
    required this.state,
    required this.onRetry,
    required this.onRate,
  });
  final AsyncValue<SessionRatingStatus> state;
  final VoidCallback onRetry;
  final VoidCallback onRate;
  @override
  Widget build(BuildContext context) => DesignCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'تقييم الجلسة',
          style: Theme.of(context).textTheme.titleMedium
              ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        state.when(
          loading: () => const LoadingView(message: 'جارٍ التحقق من الحضور…'),
          error: (_, _) => ErrorView(
            message: 'تعذر التحقق من حالة الحضور.',
            onRetry: onRetry,
          ),
          data: (status) {
            if (status.rating case final rating?) {
              return Text(
                'حُفظ تقييمك محلياً: ${rating.stars} من 5.',
                style: const TextStyle(color: AppColors.success),
              );
            }
            if (!status.hasAttended) {
              return const Text(
                'يُتاح التقييم بعد تسجيل حضورك لهذه الجلسة.',
                style: TextStyle(color: AppColors.muted),
              );
            }
            return FilledButton.icon(
              onPressed: onRate,
              icon: const Icon(Icons.star_outline),
              label: const Text('قيّم الجلسة'),
            );
          },
        ),
      ],
    ),
  );
}

class _SavedButton extends StatelessWidget {
  const _SavedButton({required this.state, required this.onPressed});
  final AsyncValue<bool> state;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => state.when(
    loading: () => const FilledButton(
      onPressed: null,
      child: SizedBox.square(
        dimension: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
    error: (_, _) =>
        const ErrorView(message: 'تعذر قراءة حالة الحفظ لهذه الجلسة.'),
    data: (saved) => FilledButton.icon(
      onPressed: onPressed,
      icon: Icon(saved ? Icons.bookmark_remove_outlined : Icons.bookmark_add),
      label: Text(saved ? 'إزالة من جدولي' : 'إضافة إلى جدولي'),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.brand,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(54),
      ),
    ),
  );
}

class _SessionMeta extends StatelessWidget {
  const _SessionMeta({required this.icon, required this.label});
  final IconData icon;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: AppColors.brand),
        const SizedBox(width: 7),
        Text(label, style: const TextStyle(color: AppColors.brand)),
      ],
    ),
  );
}

String _safeMessage(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
String _arabicDate(DateTime date) {
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  final local = date.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}

String _time(DateTime date) {
  final local = date.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  return '$hour:${local.minute.toString().padLeft(2, '0')} ${local.hour < 12 ? 'ص' : 'م'}';
}
