import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

class ReminderService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  Future<void> cancel() async {
    if (kIsWeb) return;
    await _plugin.cancel(id: 100);
  }

  Future<void> daily({
    required bool enabled,
    int hour = 19,
    int minute = 0,
  }) async {
    if (kIsWeb) {
      throw UnsupportedError(
        'Daily device reminders are available in the Android and iOS app.',
      );
    }
    if (!_initialized) {
      tzdata.initializeTimeZones();
      final zone = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(zone.identifier));
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_michi'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _initialized = true;
    }
    await _plugin.cancel(id: 100);
    if (!enabled) return;
    final androidGranted = await _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.requestNotificationsPermission();
    final iosGranted = await _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >()
        ?.requestPermissions(alert: true, badge: false, sound: true);
    if (androidGranted == false || iosGranted == false) {
      throw StateError(
        'Notification permission was declined. Enable it in device settings to use reminders.',
      );
    }
    final now = tz.TZDateTime.now(tz.local);
    var date = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!date.isAfter(now)) date = date.add(const Duration(days: 1));
    await _plugin.zonedSchedule(
      id: 100,
      title: 'A little Japanese, a little closer.',
      body: 'Your Michi study plan is ready. Take one small step today.',
      scheduledDate: date,
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'study_reminders',
          'Study reminders',
          channelDescription: 'Your optional daily Japanese study reminder',
          importance: Importance.defaultImportance,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }
}
