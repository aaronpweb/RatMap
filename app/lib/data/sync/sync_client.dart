import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:ratmap/data/db/app_database.dart';

class SyncResult {
  const SyncResult({
    required this.success,
    required this.uploadedCount,
    this.error,
  });

  final bool success;
  final int uploadedCount;
  final String? error;
}

/// Uploads unsent local SQLite points to `POST /points` in chunks of 200.
///
/// Designed for Render's free tier (which sleeps after 15 idle minutes):
/// - Generous 75-second timeout per batch.
/// - Marks points synced ONLY after HTTP 200 confirmation.
/// - Exponential backoff (`30s -> 1m -> 2m -> 5m -> 15m` cap) on failure.
class SyncClient {
  SyncClient({
    required this.database,
    required this.baseUrl,
    required this.apiKey,
    http.Client? httpClient,
    this.batchSize = 200,
    this.requestTimeout = const Duration(seconds: 75),
    DateTime Function()? clock,
  }) : _http = httpClient ?? http.Client(),
       _clock = clock ?? (() => DateTime.now().toUtc());

  final AppDatabase database;
  final String baseUrl;
  final String apiKey;
  final http.Client _http;
  final int batchSize;
  final Duration requestTimeout;
  final DateTime Function() _clock;

  bool _isSyncing = false;
  int _consecutiveFailures = 0;
  DateTime? _nextAllowedAttemptUtc;

  int get consecutiveFailures => _consecutiveFailures;

  /// Backoff schedule: 30s, 60s, 120s, 300s, 900s (15 min cap).
  static Duration backoffForFailures(int failureCount) {
    if (failureCount <= 0) return Duration.zero;
    const scheduleSeconds = [30, 60, 120, 300, 900];
    final idx = min(failureCount - 1, scheduleSeconds.length - 1);
    return Duration(seconds: scheduleSeconds[idx]);
  }

  /// Flushes all unsent points in chronological chunks until the queue is empty
  /// or an error occurs. Set [ignoreBackoff] to `true` on manual/reconnect triggers.
  Future<SyncResult> syncNow({bool ignoreBackoff = false}) async {
    if (_isSyncing) {
      return const SyncResult(success: true, uploadedCount: 0);
    }

    final nowUtc = _clock();
    if (!ignoreBackoff &&
        _nextAllowedAttemptUtc != null &&
        nowUtc.isBefore(_nextAllowedAttemptUtc!)) {
      return const SyncResult(success: false, uploadedCount: 0, error: 'backoff');
    }

    if (baseUrl.trim().isEmpty) {
      return const SyncResult(
        success: false,
        uploadedCount: 0,
        error: 'missing_api_url',
      );
    }

    _isSyncing = true;
    var totalUploaded = 0;

    try {
      while (true) {
        final batch = await database.getUnsentBatch(limit: batchSize);
        if (batch.isEmpty) {
          _consecutiveFailures = 0;
          _nextAllowedAttemptUtc = null;
          if (totalUploaded > 0) {
            await database.recordSyncSuccess(_clock().millisecondsSinceEpoch);
          }
          return SyncResult(success: true, uploadedCount: totalUploaded);
        }

        final uri = Uri.parse(
          '${baseUrl.replaceAll(RegExp(r'/+$'), '')}/points',
        );
        final payload = {
          'points': [
            for (final pt in batch)
              {
                'id': pt.id,
                'recorded_at': DateTime.fromMillisecondsSinceEpoch(
                  pt.recordedAtMs,
                  isUtc: true,
                ).toIso8601String(),
                'latitude': pt.latitude,
                'longitude': pt.longitude,
                'accuracy_m': pt.accuracyM,
                if (pt.speedMps != null) 'speed_mps': pt.speedMps,
              },
          ],
        };

        final headers = <String, String>{
          'Content-Type': 'application/json',
          if (apiKey.isNotEmpty) 'X-API-Key': apiKey,
        };

        final response = await _http
            .post(uri, headers: headers, body: jsonEncode(payload))
            .timeout(requestTimeout);

        if (response.statusCode != 200) {
          return await _handleFailure('HTTP ${response.statusCode}');
        }

        await database.markPointsSynced(batch.map((p) => p.id).toList());
        totalUploaded += batch.length;
        await database.recordSyncSuccess(_clock().millisecondsSinceEpoch);
      }
    } on TimeoutException {
      return await _handleFailure('Timeout');
    } catch (e) {
      return await _handleFailure(e.toString());
    } finally {
      _isSyncing = false;
    }
  }

  Future<SyncResult> _handleFailure(String message) async {
    _consecutiveFailures++;
    _nextAllowedAttemptUtc = _clock().add(
      backoffForFailures(_consecutiveFailures),
    );
    await database.recordSyncFailure(message);
    return SyncResult(success: false, uploadedCount: 0, error: message);
  }
}
