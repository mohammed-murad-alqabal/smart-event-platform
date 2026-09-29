import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../domain/session_rating_failure.dart';

Future<void> showRateSessionDialog(
  BuildContext context,
  WidgetRef ref, {
  required String sessionId,
  required String sessionTitle,
}) async {
  var stars = 5;
  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('تقييم $sessionTitle'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('لا يمكن التقييم إلا بعد تسجيل حضورك في الجلسة.'),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(
                5,
                (index) => IconButton(
                  tooltip: '${index + 1} نجوم',
                  onPressed: () => setState(() => stars = index + 1),
                  icon: Icon(
                    index < stars ? Icons.star : Icons.star_border,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await ref
                    .read(rateSessionControllerProvider.notifier)
                    .rate(sessionId: sessionId, stars: stars);
                if (dialogContext.mounted) Navigator.pop(dialogContext);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('تم حفظ التقييم محلياً')),
                  );
                }
              } on SessionRatingFailure catch (error) {
                if (dialogContext.mounted) {
                  ScaffoldMessenger.of(dialogContext)
                      .showSnackBar(SnackBar(content: Text(error.message)));
                }
              }
            },
            child: const Text('حفظ التقييم'),
          ),
        ],
      ),
    ),
  );
}
