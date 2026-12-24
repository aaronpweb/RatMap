import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:ratmap/config/app_config.dart';
import 'package:ratmap/data/db/app_database.dart';
import 'package:ratmap/data/sync/sync_client.dart';

/// Listens to Wi-Fi / mobile data connectivity changes and triggers [SyncClient]
/// whenever unsent points exist — including while recording is paused.
class SyncCoordinator {
  SyncCoordinator({
    required AppDatabase database,
    SyncClient? client,
    Connectivity? connectivity,
  }) : _client =
           client ??
           SyncClient(
             database: database,
             baseUrl: AppConfig.apiBaseUrl,
             apiKey: AppConfig.apiKey,
           ),
       _connectivity = connectivity ?? Connectivity();

  final SyncClient _client;
  final Connectivity _connectivity;
  StreamSubscription<List<ConnectivityResult>>? _connSub;

  void start() {
    _connSub ??= _connectivity.onConnectivityChanged.listen((results) {
      if (_hasNetwork(results)) {
        _client.syncNow(ignoreBackoff: true);
      }
    });
    triggerIfOnline();
  }

  Future<void> triggerIfOnline({bool ignoreBackoff = false}) async {
    final results = await _connectivity.checkConnectivity();
    if (_hasNetwork(results)) {
      await _client.syncNow(ignoreBackoff: ignoreBackoff);
    }
  }

  bool _hasNetwork(List<ConnectivityResult> results) {
    return results.any(
      (r) =>
          r == ConnectivityResult.wifi ||
          r == ConnectivityResult.mobile ||
          r == ConnectivityResult.ethernet,
    );
  }

  Future<void> dispose() async {
    await _connSub?.cancel();
    _connSub = null;
  }
}
