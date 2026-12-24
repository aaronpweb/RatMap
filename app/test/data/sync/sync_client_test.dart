import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ratmap/data/db/app_database.dart';
import 'package:ratmap/data/sync/sync_client.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  Future<void> seedPoints(int count) async {
    for (var i = 0; i < count; i++) {
      await db.insertPoint(
        LocationPointsCompanion.insert(
          id: 'pt-$i',
          recordedAtMs: 1700000000000 + (i * 10000),
          latitude: 13.4967,
          longitude: 39.4753,
          accuracyM: 8.5,
          speedMps: const Value(1.1),
        ),
      );
    }
  }

  test('uploads unsent points in chunks and marks synced on HTTP 200', () async {
    await seedPoints(5);
    final receivedBatches = <List<dynamic>>[];
    String? sentApiKey;

    final mockHttp = MockClient((request) async {
      sentApiKey = request.headers['X-API-Key'];
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      receivedBatches.add(body['points'] as List<dynamic>);
      return http.Response('{"received": 2, "inserted": 2, "duplicates": 0}', 200);
    });

    final client = SyncClient(
      database: db,
      baseUrl: 'https://ratmap.onrender.com',
      apiKey: 'secret-key',
      httpClient: mockHttp,
      batchSize: 2,
    );

    final result = await client.syncNow();
    expect(result.success, isTrue);
    expect(result.uploadedCount, 5);
    expect(sentApiKey, 'secret-key');
    expect(receivedBatches.map((b) => b.length).toList(), [2, 2, 1]);
    expect(await db.countUnsentPoints(), 0);

    final state = await db.getAppState();
    expect(state.lastSyncAtMs, isNotNull);
    expect(state.lastSyncError, isNull);
  });

  test('keeps points unsent and triggers exponential backoff on HTTP 503', () async {
    await seedPoints(2);
    var now = DateTime.utc(2026, 12, 24, 10, 0, 0);
    var calls = 0;

    final mockHttp = MockClient((request) async {
      calls++;
      return http.Response('Service Unavailable', 503);
    });

    final client = SyncClient(
      database: db,
      baseUrl: 'https://ratmap.onrender.com',
      apiKey: 'secret-key',
      httpClient: mockHttp,
      clock: () => now,
    );

    final fail1 = await client.syncNow();
    expect(fail1.success, isFalse);
    expect(fail1.error, 'HTTP 503');
    expect(await db.countUnsentPoints(), 2);
    expect(client.consecutiveFailures, 1);

    final state = await db.getAppState();
    expect(state.lastSyncError, 'HTTP 503');

    // Immediate retry should be blocked by 30s backoff
    final blocked = await client.syncNow();
    expect(blocked.success, isFalse);
    expect(blocked.error, 'backoff');
    expect(calls, 1);

    // After 30s, retry is allowed
    now = now.add(const Duration(seconds: 31));
    await client.syncNow();
    expect(calls, 2);
    expect(client.consecutiveFailures, 2);
  });

  test('handles Render cold-start timeout without marking points synced', () async {
    await seedPoints(1);

    final mockHttp = MockClient((request) async {
      throw TimeoutException('cold start');
    });

    final client = SyncClient(
      database: db,
      baseUrl: 'https://ratmap.onrender.com',
      apiKey: 'secret-key',
      httpClient: mockHttp,
    );

    final result = await client.syncNow();
    expect(result.success, isFalse);
    expect(result.error, 'Timeout');
    expect(await db.countUnsentPoints(), 1);
  });

  test('backoff schedule caps at 15 minutes', () {
    expect(SyncClient.backoffForFailures(1), const Duration(seconds: 30));
    expect(SyncClient.backoffForFailures(2), const Duration(seconds: 60));
    expect(SyncClient.backoffForFailures(3), const Duration(seconds: 120));
    expect(SyncClient.backoffForFailures(4), const Duration(seconds: 300));
    expect(SyncClient.backoffForFailures(5), const Duration(seconds: 900));
    expect(SyncClient.backoffForFailures(10), const Duration(seconds: 900));
  });
}
