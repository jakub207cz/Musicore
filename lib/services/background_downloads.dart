import 'dart:async';
import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// Na Androidu drží během stahování službu v popředí s notifikací.
/// Systém pak appku neuspí ani po zhasnutí displeje nebo přepnutí jinam,
/// a stahování doběhne i se zavřenou appkou.
class BackgroundDownloads {
  BackgroundDownloads._();

  static bool get supported => Platform.isAndroid;
  static bool _initialized = false;
  static bool _running = false;
  static bool _askedPermission = false;
  static DateTime _lastUpdate = DateTime.fromMillisecondsSinceEpoch(0);
  static Future<void> _chain = Future.value();

  static void _init() {
    if (_initialized) return;
    _initialized = true;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'musicore_downloads',
        channelName: 'Stahování',
        channelDescription: 'Průběh stahování skladeb',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
          showNotification: false, playSound: false),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: true,
        stopWithTask: false,
      ),
    );
  }

  /// Volá se při každé změně fronty: [active] = počet běžících stahování,
  /// [title] a [progress] = právě stahovaná skladba.
  static void update(int active, {String? title, double? progress}) {
    if (!supported) return;
    final now = DateTime.now();
    final startOrStop = (active > 0) != _running;
    // Průběh stačí obnovit jednou za sekundu, start a konec hned.
    if (!startOrStop && now.difference(_lastUpdate).inMilliseconds < 1000) {
      return;
    }
    _lastUpdate = now;
    _chain = _chain.then((_) => _apply(active, title, progress)).catchError((_) {});
  }

  static Future<void> _apply(int active, String? title, double? progress) async {
    _init();
    if (active == 0) {
      if (_running) {
        _running = false;
        await FlutterForegroundTask.stopService();
      }
      return;
    }
    final heading =
        active == 1 ? 'Stahuji 1 skladbu' : 'Stahuji $active skladeb';
    final pct = progress == null || progress <= 0
        ? ''
        : ' · ${(progress * 100).round()} %';
    final text = '${title ?? ''}$pct';
    if (!_running) {
      if (!_askedPermission) {
        _askedPermission = true;
        final perm = await FlutterForegroundTask.checkNotificationPermission();
        if (perm != NotificationPermission.granted) {
          await FlutterForegroundTask.requestNotificationPermission();
        }
      }
      _running = true;
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.updateService(
            notificationTitle: heading, notificationText: text);
      } else {
        await FlutterForegroundTask.startService(
          serviceId: 4242,
          serviceTypes: [ForegroundServiceTypes.dataSync],
          notificationTitle: heading,
          notificationText: text,
        );
      }
    } else {
      await FlutterForegroundTask.updateService(
          notificationTitle: heading, notificationText: text);
    }
  }
}
