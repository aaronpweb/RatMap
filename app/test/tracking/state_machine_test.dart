import 'package:flutter_test/flutter_test.dart';
import 'package:ratmap/tracking/state_machine.dart';

void main() {
  final t0 = DateTime.utc(2026, 12, 24, 8, 0, 0);

  // Mekelle reference point
  const baseLat = 13.49670;
  const baseLng = 39.47530;
  // ~10 meters north (1 deg lat ~= 111,111 m -> 0.00009 deg ~= 10 m)
  const nearLat = 13.49679;
  // ~55 meters north (0.0005 deg ~= 55.5 m)
  const farLat = 13.49720;

  test('discards fixes with accuracy worse than 50 m without resetting anchor', () {
    final fsm = TrackingStateMachine();

    // First valid fix sets anchor at t0
    final d0 = fsm.processFix(
      LocationFix(
        latitude: baseLat,
        longitude: baseLng,
        accuracyM: 12.0,
        timestampUtc: t0,
      ),
    );
    expect(d0.shouldRecord, isTrue);
    expect(d0.mode, TrackingMode.moving);

    // Poor accuracy fix far away (> 50 m accuracy) must be discarded and NOT reset anchor
    final bad = fsm.processFix(
      LocationFix(
        latitude: farLat,
        longitude: baseLng,
        accuracyM: 50.1,
        timestampUtc: t0.add(const Duration(minutes: 2)),
      ),
    );
    expect(bad.shouldRecord, isFalse);
    expect(bad.discardReason, 'accuracy_too_low');
    expect(bad.mode, TrackingMode.moving);

    // Valid fix within 30 m at t0 + 3m transitions to Still because anchor wasn't reset
    final dStill = fsm.processFix(
      LocationFix(
        latitude: nearLat,
        longitude: baseLng,
        accuracyM: 10.0,
        timestampUtc: t0.add(const Duration(minutes: 3)),
      ),
    );
    expect(dStill.shouldRecord, isTrue);
    expect(dStill.mode, TrackingMode.still);
    expect(dStill.modeChanged, isTrue);
    expect(fsm.activePollInterval, TrackingStateMachine.stillInterval);
  });

  test('stays Moving when moving beyond 30 m before 3 minutes elapse', () {
    final fsm = TrackingStateMachine();

    fsm.processFix(
      LocationFix(
        latitude: baseLat,
        longitude: baseLng,
        accuracyM: 8.0,
        timestampUtc: t0,
      ),
    );

    // At 2m50s, still within 30m -> remains Moving
    final d1 = fsm.processFix(
      LocationFix(
        latitude: nearLat,
        longitude: baseLng,
        accuracyM: 8.0,
        timestampUtc: t0.add(const Duration(minutes: 2, seconds: 50)),
      ),
    );
    expect(d1.mode, TrackingMode.moving);
    expect(d1.modeChanged, isFalse);

    // At 2m55s, moves > 30m -> resets anchor and stays Moving
    final d2 = fsm.processFix(
      LocationFix(
        latitude: farLat,
        longitude: baseLng,
        accuracyM: 8.0,
        timestampUtc: t0.add(const Duration(minutes: 2, seconds: 55)),
      ),
    );
    expect(d2.mode, TrackingMode.moving);
    expect(d2.modeChanged, isFalse);

    // At 3m10s (only 15s since new anchor), stays Moving
    final d3 = fsm.processFix(
      LocationFix(
        latitude: farLat,
        longitude: baseLng,
        accuracyM: 8.0,
        timestampUtc: t0.add(const Duration(minutes: 3, seconds: 10)),
      ),
    );
    expect(d3.mode, TrackingMode.moving);
    expect(d3.modeChanged, isFalse);
  });

  test('Still records 5-minute points and wakes immediately on > 30 m move', () {
    final fsm = TrackingStateMachine();

    fsm.processFix(
      LocationFix(
        latitude: baseLat,
        longitude: baseLng,
        accuracyM: 10.0,
        timestampUtc: t0,
      ),
    );
    fsm.processFix(
      LocationFix(
        latitude: nearLat,
        longitude: baseLng,
        accuracyM: 10.0,
        timestampUtc: t0.add(const Duration(minutes: 3)),
      ),
    );
    expect(fsm.mode, TrackingMode.still);

    // 5 minutes later, still within 30 m -> records point, remains Still
    final stillPoint = fsm.processFix(
      LocationFix(
        latitude: nearLat,
        longitude: baseLng,
        accuracyM: 12.0,
        timestampUtc: t0.add(const Duration(minutes: 8)),
      ),
    );
    expect(stillPoint.shouldRecord, isTrue);
    expect(stillPoint.mode, TrackingMode.still);
    expect(stillPoint.modeChanged, isFalse);

    // 5 minutes later, moved > 30 m -> wakes immediately back to Moving
    final wake = fsm.processFix(
      LocationFix(
        latitude: farLat,
        longitude: baseLng,
        accuracyM: 9.0,
        timestampUtc: t0.add(const Duration(minutes: 13)),
      ),
    );
    expect(wake.shouldRecord, isTrue);
    expect(wake.mode, TrackingMode.moving);
    expect(wake.modeChanged, isTrue);
    expect(fsm.activePollInterval, TrackingStateMachine.movingInterval);
  });

  test('pause discards fixes and resume returns to Moving with fresh anchor', () {
    final fsm = TrackingStateMachine();

    fsm.processFix(
      LocationFix(
        latitude: baseLat,
        longitude: baseLng,
        accuracyM: 10.0,
        timestampUtc: t0,
      ),
    );
    fsm.pause();
    expect(fsm.mode, TrackingMode.paused);
    expect(fsm.activePollInterval, isNull);

    final whilePaused = fsm.processFix(
      LocationFix(
        latitude: baseLat,
        longitude: baseLng,
        accuracyM: 5.0,
        timestampUtc: t0.add(const Duration(minutes: 1)),
      ),
    );
    expect(whilePaused.shouldRecord, isFalse);
    expect(whilePaused.discardReason, 'paused');

    fsm.resume();
    expect(fsm.mode, TrackingMode.moving);

    // Even at t0 + 10m, anchor was cleared on pause so first fix after resume
    // stays Moving rather than immediately jumping to Still.
    final afterResume = fsm.processFix(
      LocationFix(
        latitude: baseLat,
        longitude: baseLng,
        accuracyM: 5.0,
        timestampUtc: t0.add(const Duration(minutes: 10)),
      ),
    );
    expect(afterResume.shouldRecord, isTrue);
    expect(afterResume.mode, TrackingMode.moving);
    expect(afterResume.modeChanged, isFalse);
  });
}
