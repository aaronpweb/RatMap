import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

part 'app_database.g.dart';

/// Recorded GPS points saved locally before and after syncing to the server.
class LocationPoints extends Table {
  /// Client-generated UUID v4 used as idempotency key on `POST /points`.
  TextColumn get id => text()();

  /// UTC epoch milliseconds when the GPS fix was recorded.
  IntColumn get recordedAtMs => integer()();

  RealColumn get latitude => real()();
  RealColumn get longitude => real()();
  RealColumn get accuracyM => real()();
  RealColumn get speedMps => real().nullable()();

  /// Marked true only after the server confirms the batch upload.
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Single-row persisted app state shared across UI & foreground isolates.
class AppStates extends Table {
  IntColumn get id => integer()();
  BoolColumn get isPaused => boolean().withDefault(const Constant(false))();
  IntColumn get lastSyncAtMs => integer().nullable()();
  TextColumn get lastSyncError => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [LocationPoints, AppStates])
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _openConnection());

  static const int _singletonStateId = 1;

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _ensureSingletonStateRow();
    },
    beforeOpen: (OpeningDetails details) async {
      await customStatement('PRAGMA journal_mode = WAL;');
      await customStatement('PRAGMA busy_timeout = 5000;');
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_location_points_synced_time '
        'ON location_points (synced, recorded_at_ms);',
      );
      await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_location_points_time '
        'ON location_points (recorded_at_ms);',
      );
      await _ensureSingletonStateRow();
    },
  );

  Future<void> _ensureSingletonStateRow() async {
    await into(appStates).insert(
      const AppStatesCompanion(id: Value(_singletonStateId)),
      mode: InsertMode.insertOrIgnore,
    );
  }

  /// Computes UTC epoch milliseconds for the start (00:00:00.000) of [localNow]'s
  /// local calendar day.
  static int startOfLocalDayUtcMs(DateTime localNow) {
    final localMidnight = DateTime(localNow.year, localNow.month, localNow.day);
    return localMidnight.toUtc().millisecondsSinceEpoch;
  }

  /// Inserts a location point; ignores duplicates by primary key [id].
  Future<void> insertPoint(LocationPointsCompanion point) async {
    await into(locationPoints).insert(point, mode: InsertMode.insertOrIgnore);
  }

  /// Returns up to [limit] unsent points ordered oldest-first for batch sync.
  Future<List<LocationPoint>> getUnsentBatch({int limit = 200}) {
    return (select(locationPoints)
          ..where((t) => t.synced.equals(false))
          ..orderBy([(t) => OrderingTerm.asc(t.recordedAtMs)])
          ..limit(limit))
        .get();
  }

  /// Returns the count of unsent points waiting to upload.
  Future<int> countUnsentPoints() async {
    final countExp = locationPoints.id.count();
    final query = selectOnly(locationPoints)
      ..addColumns([countExp])
      ..where(locationPoints.synced.equals(false));
    final row = await query.getSingle();
    return row.read(countExp) ?? 0;
  }

  /// Streams the live count of unsent points waiting to upload.
  Stream<int> watchUnsentCount() {
    final countExp = locationPoints.id.count();
    final query = selectOnly(locationPoints)
      ..addColumns([countExp])
      ..where(locationPoints.synced.equals(false));
    return query.watchSingle().map((row) => row.read(countExp) ?? 0);
  }

  /// Marks the given point [ids] as synced after server confirmation.
  Future<int> markPointsSynced(List<String> ids) async {
    if (ids.isEmpty) return 0;
    return (update(locationPoints)..where((t) => t.id.isIn(ids))).write(
      const LocationPointsCompanion(synced: Value(true)),
    );
  }

  /// Fetches points recorded at or after [startUtcMs], ordered chronologically.
  Future<List<LocationPoint>> getPointsSince(int startUtcMs) {
    return (select(locationPoints)
          ..where((t) => t.recordedAtMs.isBiggerOrEqualValue(startUtcMs))
          ..orderBy([(t) => OrderingTerm.asc(t.recordedAtMs)]))
        .get();
  }

  /// Streams points recorded at or after [startUtcMs] for today's map path.
  Stream<List<LocationPoint>> watchPointsSince(int startUtcMs) {
    return (select(locationPoints)
          ..where((t) => t.recordedAtMs.isBiggerOrEqualValue(startUtcMs))
          ..orderBy([(t) => OrderingTerm.asc(t.recordedAtMs)]))
        .watch();
  }

  /// Deletes ONLY synced points recorded strictly before [cutoffUtcMs].
  /// Unsynced points are never removed.
  Future<int> deleteSyncedBefore(int cutoffUtcMs) {
    return (delete(locationPoints)
          ..where(
            (t) =>
                t.synced.equals(true) &
                t.recordedAtMs.isSmallerThanValue(cutoffUtcMs),
          ))
        .go();
  }

  /// Fetches the persisted app state row.
  Future<AppState> getAppState() async {
    await _ensureSingletonStateRow();
    return (select(
      appStates,
    )..where((t) => t.id.equals(_singletonStateId))).getSingle();
  }

  /// Streams the persisted app state row.
  Stream<AppState> watchAppState() {
    return (select(
      appStates,
    )..where((t) => t.id.equals(_singletonStateId))).watchSingle();
  }

  Future<void> setPaused(bool paused) async {
    await (update(appStates)..where((t) => t.id.equals(_singletonStateId)))
        .write(AppStatesCompanion(isPaused: Value(paused)));
  }

  Future<void> recordSyncSuccess(int atUtcMs) async {
    await (update(
      appStates,
    )..where((t) => t.id.equals(_singletonStateId))).write(
      AppStatesCompanion(
        lastSyncAtMs: Value(atUtcMs),
        lastSyncError: const Value(null),
      ),
    );
  }

  Future<void> recordSyncFailure(String errorMessage) async {
    await (update(appStates)..where((t) => t.id.equals(_singletonStateId)))
        .write(AppStatesCompanion(lastSyncError: Value(errorMessage)));
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationSupportDirectory();
    final file = File(p.join(dir.path, 'ratmap.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
