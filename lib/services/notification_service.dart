import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String walkChannelId = 'locallens_walk_channel';
  static const String walkChannelName = 'Active Walk Route';
  static const String walkChannelDescription =
      'Shows ongoing live walk status and route stop actions';
  static const int walkNotificationId = 1001;
  static const String stopWalkActionId = 'stop_walk_action';

  VoidCallback? onStopWalkTapped;

  Future<void> initialize({VoidCallback? onStopWalk}) async {
    onStopWalkTapped = onStopWalk;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.actionId == stopWalkActionId) {
          onStopWalkTapped?.call();
        }
      },
    );

    final androidImpl = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (androidImpl != null) {
      await androidImpl.requestNotificationsPermission();
    }
  }

  Future<void> showLiveWalkNotification({
    required int stopCount,
    required String firstStopName,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      walkChannelId,
      walkChannelName,
      channelDescription: walkChannelDescription,
      importance: Importance.high,
      priority: Priority.high,
      ongoing: true,
      autoCancel: false,
      actions: <AndroidNotificationAction>[
        AndroidNotificationAction(
          stopWalkActionId,
          'Stop Trip',
          showsUserInterface: true,
          cancelNotification: true,
        ),
      ],
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: false,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notificationsPlugin.show(
      walkNotificationId,
      '🚶 Active Walk in Progress',
      'Exploring $stopCount stops • Next: $firstStopName',
      notificationDetails,
    );
  }

  Future<void> cancelWalkNotification() async {
    await _notificationsPlugin.cancel(walkNotificationId);
  }
}
