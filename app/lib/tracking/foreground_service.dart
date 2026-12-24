import 'dart:async';

import 'package:drift/drift.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';
import 'package:ratmap/config/app_config.dart';
import 'package:ratmap/data/db/app_database.dart';
import 'package:ratmap/data/sync/sync_client.dart';
import 'package:ratmap/tracking/state_machine.dart';
import 'package:uuid/uuid.dart';

/// Top-level entry point invoked by `flutter_foreground_task` in the
/// background isolate.
@pragma('vm:entry-point')
void ratMapStartCallback() {
  FlutterForegroundTask.setTaskHandler(RatMapTaskHandler());
}

/// Foreground service handler that owns GPS polling, the Moving/Still battery
/// state machine, local SQLite writes, and daily synced-point cleanup.
class RatMapTaskHandler extends TaskHandler {
  static const Uuid _uuid = Uuid();

  late final AppDatabase _db;
  late final TrackingStateMachine _fsm;
  late final SyncClient _syncClient;
  StreamSubscription<Position>? _positionSub;
  int _lastCleanupDayUtcMs = 0;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    _db = AppDatabase();
    _fsm = TrackingStateMachine();
    _syncClient = SyncClient(
      database: _db,
      baseUrl: AppConfig.apiBaseUrl,
      apiKey: AppConfig.apiKey,
    );

    final state = await _db.getAppState();
    if (state.isPaused) {
      await FlutterForegroundTask.stopService();
      return;
    }

    await _maybeRunRetentionCleanup();
    await _updateNotification(TrackingMode.moving);
    _startMovingStream();
  }

  /// Fired every 5 minutes by `ForegroundTaskEventAction.repeat(300000)`.
  /// Used for one-shot GPS polls while in [TrackingMode.still] so the GPS
  /// radio sleeps between 5-minute fixes.
  @override
  Future<void> onRepeatEvent(DateTime timestamp) async {
    await _maybeRunRetentionCleanup();
    final syncResult = await _syncClient.syncNow();
    if (syncResult.uploadedCount > 0 || syncResult.error != null) {
      FlutterForegroundTask.sendDataToMain('db_updated');
    }

    if (_fsm.mode != TrackingMode.still) return;

    try {
      final position = await Geolocator.getCurrentPosition(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
        ),
      );
      await _handlePosition(position);
    } catch (_) {
      // Timeout or temporary indoor GPS loss — keep waiting for next 5m poll.
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    await _stopMovingStream();
    await _db.close();
  }

  @override
  void onReceiveData(Object data) {
    if (data == 'pause') {
      _fsm.pause();
      _stopMovingStream();
      FlutterForegroundTask.stopService();
    }
  }

  void _startMovingStream() {
    _positionSub?.cancel();
    _positionSub = Geolocator.getPositionStream(
      locationSettings: AndroidSettings(
        accuracy: LocationAccuracy.high,
        intervalDuration: TrackingStateMachine.movingInterval,
      ),
    ).listen(
      (position) {
        _handlePosition(position);
      },
      onError: (_) {
        // Ignore transient GPS stream errors; service stays alive.
      },
    );
  }

  Future<void> _stopMovingStream() async {
    await _positionSub?.cancel();
    _positionSub = null;
  }

  Future<void> _handlePosition(Position pos) async {
    final nowUtc = pos.timestamp.toUtc();
    final speed = pos.speed >= 0 ? pos.speed : null;

    final decision = _fsm.processFix(
      LocationFix(
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracyM: pos.accuracy,
        timestampUtc: nowUtc,
        speedMps: speed,
      ),
    );

    if (decision.shouldRecord) {
      await _db.insertPoint(
        LocationPointsCompanion.insert(
          id: _uuid.v4(),
          recordedAtMs: nowUtc.millisecondsSinceEpoch,
          latitude: pos.latitude,
          longitude: pos.longitude,
          accuracyM: pos.accuracy,
          speedMps: Value(speed),
        ),
      );
      FlutterForegroundTask.sendDataToMain('db_updated');
    }

    if (decision.modeChanged) {
      if (decision.mode == TrackingMode.still) {
        await _stopMovingStream();
        await _updateNotification(TrackingMode.still);
      } else if (decision.mode == TrackingMode.moving) {
        await _updateNotification(TrackingMode.moving);
        _startMovingStream();
      }
    }
  }

  Future<void> _updateNotification(TrackingMode mode) async {
    final text = mode == TrackingMode.still ? 'Still (slow)' : 'Recording';
    await FlutterForegroundTask.updateService(
      notificationTitle: 'RatMap',
      notificationText: text,
    );
  }

  Future<void> _maybeRunRetentionCleanup() async {
    final startOfTodayUtcMs = AppDatabase.startOfLocalDayUtcMs(DateTime.now());
    if (startOfTodayUtcMs != _lastCleanupDayUtcMs) {
      await _db.deleteSyncedBefore(startOfTodayUtcMs);
      _lastCleanupDayUtcMs = startOfTodayUtcMs;
    }
  }
}

/// UI-side controller for initializing, starting, and stopping the foreground
/// recording service.
abstract final class RatMapTrackingService {
  static bool _initialized = false;

  static void init() {
    if (_initialized) return;
    _initialized = true;

    FlutterForegroundTask.initCommunicationPort();
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'ratmap_tracking_channel',
        channelName: 'RatMap Location Recording',
        channelDescription: 'Keeps RatMap recording location in the background.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(
          TrackingStateMachine.stillInterval.inMilliseconds,
        ),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: true,
        allowWifiLock: false,
      ),
    );
  }

  static Future<void> start() async {
    init();
    if (await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.startService(
      serviceId: 1001,
      notificationTitle: 'RatMap',
      notificationText: 'Recording',
      callback: ratMapStartCallback,
    );
  }

  static Future<void> stop() async {
    if (await FlutterForegroundTask.isRunningService) {
      FlutterForegroundTask.sendDataToTask('pause');
      await FlutterForegroundTask.stopService();
    }
  }

  static Future<void> syncWithPauseState(bool isPaused) async {
    if (isPaused) {
      await stop();
    } else {
      await start();
    }
  }
}
