import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ratmap/data/db/app_database.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  LocationPointsCompanion makePoint({
    required String id,
    required int recordedAtMs,
    double lat = 13.4967,
    double lng = 39.4753,
    double accuracyM = 8.0,
    double? speedMps = 1.2,
    bool synced = false,
  }) {
    return LocationPointsCompanion.insert(
      id: id,
      recordedAtMs: recordedAtMs,
      latitude: lat,
      longitude: lng,
      accuracyM: accuracyM,
      speedMps: Value(speedMps),
      synced: Value(synced),
    );
  }

  test('inserts points idempotently and fetches unsent batch in order', () async {
    await db.insertPoint(makePoint(id: 'p2', recordedAtMs: 2000));
    await db.insertPoint(makePoint(id: 'p1', recordedAtMs: 1000));
    await db.insertPoint(makePoint(id: 'p3', recordedAtMs: 3000));
    // Duplicate ID should be ignored without error.
    await db.insertPoint(makePoint(id: 'p1', recordedAtMs: 9999));

    expect(await db.countUnsentPoints(), 3);

    final batch = await db.getUnsentBatch(limit: 2);
    expect(batch.map((p) => p.id).toList(), ['p1', 'p2']);
    expect(batch.first.recordedAtMs, 1000);
  });

  test('marks only confirmed IDs as synced', () async {
    await db.insertPoint(makePoint(id: 'p1', recordedAtMs: 1000));
    await db.insertPoint(makePoint(id: 'p2', recordedAtMs: 2000));
    await db.insertPoint(makePoint(id: 'p3', recordedAtMs: 3000));

    final updated = await db.markPointsSynced(['p1', 'p2']);
    expect(updated, 2);
    expect(await db.countUnsentPoints(), 1);

    final remaining = await db.getUnsentBatch();
    expect(remaining.map((p) => p.id).toList(), ['p3']);
  });

  test('retention cleanup deletes only synced points before local midnight', () async {
    final localToday = DateTime(2026, 12, 24, 10, 30);
    final startOfTodayUtcMs = AppDatabase.startOfLocalDayUtcMs(localToday);

    // Yesterday synced -> MUST be deleted
    await db.insertPoint(
      makePoint(
        id: 'yesterday-synced',
        recordedAtMs: startOfTodayUtcMs - 1000,
        synced: true,
      ),
    );
    // Yesterday unsynced -> MUST NOT be deleted
    await db.insertPoint(
      makePoint(
        id: 'yesterday-unsynced',
        recordedAtMs: startOfTodayUtcMs - 2000,
        synced: false,
      ),
    );
    // Today synced -> MUST NOT be deleted (needed for today's path)
    await db.insertPoint(
      makePoint(
        id: 'today-synced',
        recordedAtMs: startOfTodayUtcMs,
        synced: true,
      ),
    );
    // Today unsynced -> MUST NOT be deleted
    await db.insertPoint(
      makePoint(
        id: 'today-unsynced',
        recordedAtMs: startOfTodayUtcMs + 60000,
        synced: false,
      ),
    );

    final deleted = await db.deleteSyncedBefore(startOfTodayUtcMs);
    expect(deleted, 1);

    final todayPoints = await db.getPointsSince(startOfTodayUtcMs);
    expect(
      todayPoints.map((p) => p.id).toList(),
      ['today-synced', 'today-unsynced'],
    );

    final unsent = await db.getUnsentBatch();
    expect(
      unsent.map((p) => p.id).toList(),
      ['yesterday-unsynced', 'today-unsynced'],
    );
  });

  test('persists pause state and sync status in AppStates', () async {
    final initial = await db.getAppState();
    expect(initial.isPaused, isFalse);
    expect(initial.lastSyncAtMs, isNull);
    expect(initial.lastSyncError, isNull);

    await db.setPaused(true);
    await db.recordSyncFailure('Timeout');
    var state = await db.getAppState();
    expect(state.isPaused, isTrue);
    expect(state.lastSyncError, 'Timeout');

    await db.recordSyncSuccess(123456789);
    state = await db.getAppState();
    expect(state.lastSyncAtMs, 123456789);
    expect(state.lastSyncError, isNull);
  });
}
