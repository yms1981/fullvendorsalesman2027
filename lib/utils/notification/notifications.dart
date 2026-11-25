import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../platform_info.dart';

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

const AndroidInitializationSettings initializationSettingsAndroid =
    AndroidInitializationSettings('launcher_icon');

/// Note: permissions aren't requested here just to demonstrate that can be
/// done later
DarwinInitializationSettings initializationSettingsDarwin =
    DarwinInitializationSettings(
  requestAlertPermission: false,
  requestBadgePermission: false,
  requestSoundPermission: false,
  // defaultPresentAlert: false,
  // defaultPresentBadge: false,
  defaultPresentSound: false,
  // defaultPresentList: false,
  notificationCategories: [],
  //onDidReceiveLocalNotification: (id, title, body, payload) async {
  // Handle notification received in foreground
  //   show snack bar if application is in foreground
  //   SnackBar snackBar = SnackBar(content: Text());
  //fvlogisticdrivers.instance.currentContext.showSnackBar(body ?? '');
  //},
);

@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse notificationResponse) {
  // ignore: avoid_print
  print('notification(${notificationResponse.id}) action tapped: '
      '${notificationResponse.actionId} with'
      ' payload: ${notificationResponse.payload}');
  if (notificationResponse.input?.isNotEmpty ?? false) {
    // ignore: avoid_print
    print(
        'notification action tapped with input: ${notificationResponse.input}');
  }
}

class NotificationHelper {
  static final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static Future<bool> checkIsNotificationAllowed() async {
    if (kIsWeb) return false;
    var isIOS = isIOSPlatform;
    if (isIOS) {
      return (await flutterLocalNotificationsPlugin
                  .resolvePlatformSpecificImplementation<
                      IOSFlutterLocalNotificationsPlugin>()
                  ?.checkPermissions())
              ?.isEnabled ??
          false;
    } else {
      return (await flutterLocalNotificationsPlugin
              .resolvePlatformSpecificImplementation<
                  AndroidFlutterLocalNotificationsPlugin>()
              ?.areNotificationsEnabled()) ??
          false;
    }
  }

  static Future<void> initialize() async {
    if (kIsWeb) return;
    const AndroidInitializationSettings androidNotificationSetting =
        AndroidInitializationSettings('@mipmap/launcher_icon');
    InitializationSettings initializationSettings = InitializationSettings(
        android: androidNotificationSetting, iOS: initializationSettingsDarwin);
    await _notificationsPlugin.initialize(initializationSettings);
  }

  static Future<void> showProgressNotification({
    required ValueNotifier<double> progressNotifier,
    String title = "Database syncing",
    int? notificationId,
  }) async {
    /* notificationId ??= Random.secure().nextInt(1000);
    const int maxProgress = 100;
    const DarwinNotificationDetails iosPlatformChannelSpecifics =
        DarwinNotificationDetails(sound: null, presentAlert: false);

    Timer? timer;
    const AndroidNotificationDetails androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'progress_channel',
      'Progress Notifications',
      channelDescription: 'Notification channel for progress updates',
      importance: Importance.max,
      icon: 'ic_sync',
      priority: Priority.high,
      onlyAlertOnce: true,
      showProgress: true,
      // progress: progressNotifier.value.ceil().toInt(),
      maxProgress: maxProgress,
      indeterminate: true,
    );
    const NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iosPlatformChannelSpecifics,
    );

    // Listening to the progressNotifier changes and updating the notification
    progressNotifier.addListener(() async {
      // Decimal progress = Decimal.fromInt();
      double value = progressNotifier.value;
      if (value == 0) return;
      String progress = value.toStringWithoutRounding(2);
      _autoCancelTimer?.cancel();
      timer?.cancel();
      _autoCancelTimer = Timer(const Duration(minutes: 3), () async {
        progressNotifier.value = 0;
        await _notificationsPlugin.cancel(notificationId!);
      });

      String progressText = 'Progress: $progress%';
      if (progressText.contains("100")) {
        progressText = "Download completed.";
        _notificationsPlugin.cancel(notificationId!);
      } else {
        var delayInMs = isIOSPlatform ? 500 : 0;
        timer = Timer(Duration(milliseconds: delayInMs), () async {
          await _notificationsPlugin.show(
            notificationId!,
            title,
            progressText,
            platformChannelSpecifics,
            payload: 'progress_payload',
          );
        });
      }
    });*/
  }

  // function to ask notification permission
  static Future<bool?> askNotificationPermission() async {
    if (kIsWeb) return false;
    var isIOS = isIOSPlatform;
    var notificationPlugIn = flutterLocalNotificationsPlugin;
    bool? isAllowed;
    if (isIOS) {
      isAllowed = await notificationPlugIn
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } else {
      isAllowed = await notificationPlugIn
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    }
    return isAllowed;
  }

  /// Muestra una notificación de progreso para la sincronización de imágenes
  static Future<void> showImageSyncNotification({
    required String title,
    required String body,
    int? notificationId,
    int? progress,
    int? maxProgress,
  }) async {
    notificationId ??= 1001; // ID fijo para notificaciones de sincronización de imágenes
    
    const AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'image_sync_channel',
      'Sincronización de Imágenes',
      channelDescription: 'Notificaciones de progreso de sincronización de imágenes',
      importance: Importance.low,
      priority: Priority.low,
      showProgress: true,
      onlyAlertOnce: true,
      ongoing: true,
      icon: '@mipmap/launcher_icon',
    );

    const DarwinNotificationDetails iosPlatformChannelSpecifics =
        DarwinNotificationDetails(
      presentAlert: false,
      presentBadge: false,
      presentSound: false,
    );

    const NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iosPlatformChannelSpecifics,
    );

    await _notificationsPlugin.show(
      notificationId,
      title,
      body,
      platformChannelSpecifics,
      payload: 'image_sync',
    );
  }

  /// Actualiza una notificación de progreso de sincronización de imágenes
  static Future<void> updateImageSyncNotification({
    required String title,
    required String body,
    int? notificationId,
    int? progress,
    int? maxProgress,
  }) async {
    notificationId ??= 1001;
    
    final AndroidNotificationDetails androidPlatformChannelSpecifics =
        AndroidNotificationDetails(
      'image_sync_channel',
      'Sincronización de Imágenes',
      channelDescription: 'Notificaciones de progreso de sincronización de imágenes',
      importance: Importance.low,
      priority: Priority.low,
      showProgress: true,
      progress: progress ?? 0,
      maxProgress: maxProgress ?? 100,
      onlyAlertOnce: true,
      ongoing: true,
      icon: '@mipmap/launcher_icon',
    );

    const DarwinNotificationDetails iosPlatformChannelSpecifics =
        DarwinNotificationDetails(
      presentAlert: false,
      presentBadge: false,
      presentSound: false,
    );

    final NotificationDetails platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iosPlatformChannelSpecifics,
    );

    await _notificationsPlugin.show(
      notificationId,
      title,
      body,
      platformChannelSpecifics,
      payload: 'image_sync',
    );
  }

  /// Cancela la notificación de sincronización de imágenes
  static Future<void> cancelImageSyncNotification({int? notificationId}) async {
    notificationId ??= 1001;
    await _notificationsPlugin.cancel(notificationId);
  }

  /// Notificación de nuevos mensajes del chat empresarial
  static Future<void> showChatNotification({
    required String title,
    required String body,
    int notificationId = 2101,
  }) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'company_chat_channel',
      'Company Chat',
      channelDescription: 'Notificaciones de mensajes del chat empresarial',
      importance: Importance.high,
      priority: Priority.high,
      playSound: true,
      enableVibration: true,
      icon: '@mipmap/launcher_icon',
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const NotificationDetails details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notificationsPlugin.show(
      notificationId,
      title,
      body,
      details,
      payload: 'company_chat',
    );
  }
}
