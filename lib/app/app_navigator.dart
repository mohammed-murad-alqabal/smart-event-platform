import 'package:flutter/material.dart';

import 'router/app_routes.dart';

abstract final class AppNavigator {
  static final navigatorKey = GlobalKey<NavigatorState>();
  static bool _hasPendingNotification = false;
  static String? _pendingEventId;

  static void openFromEventId(String? eventId) {
    final navigator = navigatorKey.currentState;
    if (navigator == null) {
      _hasPendingNotification = true;
      _pendingEventId = eventId;
      return;
    }
    _open(navigator, eventId);
  }

  static void flushPendingNotification() {
    if (!_hasPendingNotification) return;
    final navigator = navigatorKey.currentState;
    if (navigator == null) return;

    final eventId = _pendingEventId;
    _hasPendingNotification = false;
    _pendingEventId = null;
    _open(navigator, eventId);
  }

  static void _open(NavigatorState navigator, String? eventId) {
    final normalizedId = eventId?.trim();
    if (normalizedId == null || normalizedId.isEmpty) {
      navigator.pushNamed(AppRoutes.notifications);
      return;
    }
    navigator.pushNamed(AppRoutes.eventDetails, arguments: normalizedId);
  }
}
