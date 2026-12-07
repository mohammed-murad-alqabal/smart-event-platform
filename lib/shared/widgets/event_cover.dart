import 'package:flutter/material.dart';

import '../../app/app_theme.dart';
import '../../features/events/domain/entities/event.dart';

String eventCoverAsset(Event event) {
  final title = '${event.title} ${event.description}'.toLowerCase();
  if (title.contains('ريادة') || title.contains('entrepreneur')) {
    return 'assets/events/entrepreneurship-day.jpg';
  }
  if (title.contains('بيانات') ||
      title.contains('ذكاء') ||
      title.contains('data') ||
      title.contains('ai')) {
    return 'assets/events/ai-data-forum.jpg';
  }
  return 'assets/events/technology-innovation.jpg';
}

class EventCover extends StatelessWidget {
  const EventCover({
    super.key,
    required this.event,
    this.height = 150,
    this.borderRadius = 0,
  });

  final Event event;
  final double height;
  final double borderRadius;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(borderRadius),
    child: Image.asset(
      eventCoverAsset(event),
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (_, __, ___) => Container(
        height: height,
        color: AppColors.brand,
        alignment: Alignment.center,
        child: const Icon(
          Icons.event_available_rounded,
          color: Colors.white,
          size: 48,
        ),
      ),
    ),
  );
}
