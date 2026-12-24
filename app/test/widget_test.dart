import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ratmap/data/db/app_database.dart';
import 'package:ratmap/main.dart';
import 'package:ratmap/theme/tokens.dart';
import 'package:ratmap/widgets/pause_button.dart';
import 'package:ratmap/widgets/status_chip.dart';

void main() {
  late AppDatabase db;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  testWidgets('Splash transitions to MapScreen and Pause toggles state', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      RatMapApp(
        database: db,
        splashStepDuration: const Duration(milliseconds: 25),
        enableTracking: false,
        mapBuilder: (_) => const SizedBox.expand(),
      ),
    );

    // Splash renders wordmark and tagline
    expect(find.text('RatMap'), findsOneWidget);
    expect(find.text('your every scurry.'), findsOneWidget);

    // Advance through all sequential splash stages -> MapScreen appears
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 40));
    }
    await tester.pumpAndSettle();

    expect(find.text('Synced just now'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    // Tap Pause -> switches to Paused chip + Resume button
    await tester.tap(find.text('Pause'));
    await tester.pumpAndSettle();

    expect(find.text('Paused · Not recording'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);

    // Tap Resume -> returns to Synced just now + Pause button
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();

    expect(find.text('Synced just now'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);

    // Unmount widget tree and advance fake async clock so Drift's zero-duration
    // stream cleanup timer finishes before testWidgets exits.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 10));
    await tester.runAsync(() => db.close());
  });

  test('StatusChipData maps all 4 states to exact Figma copy and tones', () {
    final now = DateTime.utc(2026, 12, 24, 12, 0);

    final recording = StatusChipData.fromState(
      isPaused: false,
      unsentCount: 0,
      lastSyncAt: now.subtract(const Duration(seconds: 20)),
      lastSyncError: null,
      now: now,
    );
    expect(recording.tone, StatusChipTone.recording);
    expect(recording.label, 'Synced just now');

    final offline = StatusChipData.fromState(
      isPaused: false,
      unsentCount: 12,
      lastSyncAt: null,
      lastSyncError: null,
      now: now,
    );
    expect(offline.tone, StatusChipTone.stillOffline);
    expect(offline.label, '12 points waiting');

    final paused = StatusChipData.fromState(
      isPaused: true,
      unsentCount: 12,
      lastSyncAt: null,
      lastSyncError: 'Timeout',
      now: now,
    );
    expect(paused.tone, StatusChipTone.paused);
    expect(paused.label, 'Paused · Not recording');

    final failed = StatusChipData.fromState(
      isPaused: false,
      unsentCount: 12,
      lastSyncAt: null,
      lastSyncError: '503',
      now: now,
    );
    expect(failed.tone, StatusChipTone.syncFailed);
    expect(failed.label, 'Sync failed · 12 waiting');
  });

  testWidgets('PauseButton uses exact token colors for Pause and Resume', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PauseButton(isPaused: false, onPressed: () {})),
      ),
    );

    final pauseMaterial = tester.widget<Material>(
      find.descendant(
        of: find.byType(PauseButton),
        matching: find.byType(Material),
      ),
    );
    expect(pauseMaterial.color, RatMapColors.brandOlive);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PauseButton(isPaused: true, onPressed: () {})),
      ),
    );

    final resumeMaterial = tester.widget<Material>(
      find.descendant(
        of: find.byType(PauseButton),
        matching: find.byType(Material),
      ),
    );
    expect(resumeMaterial.color, RatMapColors.textPrimary);
  });
}
