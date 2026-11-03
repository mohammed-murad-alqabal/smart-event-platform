import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/widgets.dart';

import '../../firebase_options.dart';
import 'local_notification_service.dart';
import 'notification_preferences.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
}

final class PushNotificationService {
  PushNotificationService._();

  static final instance = PushNotificationService._();

  final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  final LocalNotificationService _localNotifications =
      LocalNotificationService.instance;
  final NotificationPreferences _preferences = const NotificationPreferences();
  final StreamController<String> _registeredInstallationIds =
      StreamController<String>.broadcast();

  StreamSubscription<String>? _registrationSubscription;
  StreamSubscription<RemoteMessage>? _foregroundSubscription;
  StreamSubscription<RemoteMessage>? _openedSubscription;
  ValueChanged<String?>? _onNotificationTap;
  String? _lastRegisteredInstallationId;
  bool _initialized = false;

  Stream<String> get registeredInstallationIds =>
      _registeredInstallationIds.stream;

  String? get lastRegisteredInstallationId => _lastRegisteredInstallationId;

  Future<void> initialize({
    required ValueChanged<String?> onNotificationTap,
  }) async {
    _onNotificationTap = onNotificationTap;
    await _localNotifications.initialize(
      onNotificationTap: _handleLocalNotificationTap,
    );
    if (_initialized) return;

    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: false,
      sound: false,
    );
    _registrationSubscription = _messaging.onRegistered.listen((
      installationId,
    ) {
      _lastRegisteredInstallationId = installationId;
      _registeredInstallationIds.add(installationId);
    });
    _foregroundSubscription = FirebaseMessaging.onMessage.listen(
      _showForegroundMessage,
    );
    _openedSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
      _handleOpenedMessage,
    );

    final initialMessage = await _messaging.getInitialMessage();
    _initialized = true;
    if (initialMessage != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _handleOpenedMessage(initialMessage);
      });
    }
  }

  Future<bool> enable() async {
    if (!_initialized) {
      throw StateError('يجب تهيئة خدمة الإشعارات أولاً.');
    }
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (!_isAuthorized(settings.authorizationStatus)) {
      await _messaging.setAutoInitEnabled(false);
      return false;
    }
    await _messaging.setAutoInitEnabled(true);
    await _messaging.register();
    return true;
  }

  Future<void> restoreEnabledPreference() async {
    if (!await _preferences.readPushEnabled()) return;

    final settings = await _messaging.getNotificationSettings();
    if (!_isAuthorized(settings.authorizationStatus)) {
      await _preferences.savePushEnabled(false);
      await _messaging.setAutoInitEnabled(false);
      return;
    }
    await _messaging.setAutoInitEnabled(true);
    await _messaging.register();
  }

  Future<bool> hasNotificationPermission() async {
    final settings = await _messaging.getNotificationSettings();
    return _isAuthorized(settings.authorizationStatus);
  }

  Future<void> disable() async {
    await _messaging.setAutoInitEnabled(false);
    await _messaging.unregister();
  }

  Future<void> dispose() async {
    await _registrationSubscription?.cancel();
    await _foregroundSubscription?.cancel();
    await _openedSubscription?.cancel();
    _registrationSubscription = null;
    _foregroundSubscription = null;
    _openedSubscription = null;
    _initialized = false;
  }

  bool _isAuthorized(AuthorizationStatus status) =>
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;

  Future<void> _showForegroundMessage(RemoteMessage message) async {
    final notification = message.notification;
    final title = notification?.title ?? message.data['title']?.toString();
    final body = notification?.body ?? message.data['body']?.toString();
    if ((title == null || title.trim().isEmpty) &&
        (body == null || body.trim().isEmpty)) {
      return;
    }

    await _localNotifications.showPushNotification(
      id: _notificationId(message),
      title: title?.trim().isNotEmpty == true ? title! : 'تحديث في الفعالية',
      body: body ?? '',
      eventId: message.data['eventId']?.toString(),
    );
  }

  void _handleOpenedMessage(RemoteMessage message) {
    _onNotificationTap?.call(message.data['eventId']?.toString());
  }

  void _handleLocalNotificationTap(String? eventId) {
    _onNotificationTap?.call(eventId);
  }

  int _notificationId(RemoteMessage message) {
    final source = message.messageId;
    final candidate = source?.hashCode ?? DateTime.now().millisecondsSinceEpoch;
    return candidate & 0x7fffffff;
  }
}
