import 'dart:math';

enum TrackingMode { moving, still, paused }

/// A raw GPS fix fed into [TrackingStateMachine].
class LocationFix {
  const LocationFix({
    required this.latitude,
    required this.longitude,
    required this.accuracyM,
    required this.timestampUtc,
    this.speedMps,
  });

  final double latitude;
  final double longitude;
  final double accuracyM;
  final DateTime timestampUtc;
  final double? speedMps;
}

/// Output of processing a single [LocationFix].
class FixDecision {
  const FixDecision({
    required this.shouldRecord,
    required this.mode,
    required this.modeChanged,
    this.discardReason,
  });

  final bool shouldRecord;
  final TrackingMode mode;
  final bool modeChanged;
  final String? discardReason;
}

/// Pure-Dart GPS-only Moving / Still battery-saving state machine.
///
/// Rules (from PRD):
/// - Fixes with accuracy worse than [maxAccuracyM] (50 m) are discarded and do
///   NOT reset the stationary anchor.
/// - **Moving:** records every [movingInterval] (10 s).
/// - **Still:** entered when valid fixes stay within [stillRadiusM] (30 m) of
///   the anchor for at least [stillDwellDuration] (3 min); records every
///   [stillInterval] (5 min).
/// - A valid fix beyond [stillRadiusM] (30 m) from the anchor switches back to
///   **Moving** immediately.
/// - **Paused:** discards all fixes; resuming returns to **Moving** with a
///   fresh anchor.
class TrackingStateMachine {
  TrackingStateMachine({
    TrackingMode initialMode = TrackingMode.moving,
    this.maxAccuracyM = 50.0,
    this.stillRadiusM = 30.0,
    this.stillDwellDuration = const Duration(minutes: 3),
  }) : _mode = initialMode;

  static const Duration movingInterval = Duration(seconds: 10);
  static const Duration stillInterval = Duration(minutes: 5);

  final double maxAccuracyM;
  final double stillRadiusM;
  final Duration stillDwellDuration;

  TrackingMode _mode;
  double? _anchorLat;
  double? _anchorLng;
  DateTime? _anchorSinceUtc;

  TrackingMode get mode => _mode;

  Duration? get activePollInterval {
    switch (_mode) {
      case TrackingMode.moving:
        return movingInterval;
      case TrackingMode.still:
        return stillInterval;
      case TrackingMode.paused:
        return null;
    }
  }

  void pause() {
    _mode = TrackingMode.paused;
    _clearAnchor();
  }

  void resume() {
    if (_mode == TrackingMode.paused) {
      _mode = TrackingMode.moving;
      _clearAnchor();
    }
  }

  void _clearAnchor() {
    _anchorLat = null;
    _anchorLng = null;
    _anchorSinceUtc = null;
  }

  void _setAnchor(LocationFix fix) {
    _anchorLat = fix.latitude;
    _anchorLng = fix.longitude;
    _anchorSinceUtc = fix.timestampUtc;
  }

  FixDecision processFix(LocationFix fix) {
    if (_mode == TrackingMode.paused) {
      return const FixDecision(
        shouldRecord: false,
        mode: TrackingMode.paused,
        modeChanged: false,
        discardReason: 'paused',
      );
    }

    if (fix.accuracyM > maxAccuracyM) {
      return FixDecision(
        shouldRecord: false,
        mode: _mode,
        modeChanged: false,
        discardReason: 'accuracy_too_low',
      );
    }

    // First valid fix establishes the anchor.
    if (_anchorLat == null || _anchorLng == null || _anchorSinceUtc == null) {
      _setAnchor(fix);
      return FixDecision(
        shouldRecord: true,
        mode: _mode,
        modeChanged: false,
      );
    }

    final distanceM = haversineMeters(
      _anchorLat!,
      _anchorLng!,
      fix.latitude,
      fix.longitude,
    );

    if (_mode == TrackingMode.moving) {
      if (distanceM > stillRadiusM) {
        _setAnchor(fix);
        return const FixDecision(
          shouldRecord: true,
          mode: TrackingMode.moving,
          modeChanged: false,
        );
      }

      final dwell = fix.timestampUtc.difference(_anchorSinceUtc!);
      if (dwell >= stillDwellDuration) {
        _mode = TrackingMode.still;
        return const FixDecision(
          shouldRecord: true,
          mode: TrackingMode.still,
          modeChanged: true,
        );
      }

      return const FixDecision(
        shouldRecord: true,
        mode: TrackingMode.moving,
        modeChanged: false,
      );
    }

    // Currently in Still mode.
    if (distanceM > stillRadiusM) {
      _mode = TrackingMode.moving;
      _setAnchor(fix);
      return const FixDecision(
        shouldRecord: true,
        mode: TrackingMode.moving,
        modeChanged: true,
      );
    }

    return const FixDecision(
      shouldRecord: true,
      mode: TrackingMode.still,
      modeChanged: false,
    );
  }

  /// Great-circle distance in meters between two WGS84 coordinates.
  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusM = 6371000.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a =
        sin(dLat / 2) * sin(dLat / 2) +
        cos(_degToRad(lat1)) *
            cos(_degToRad(lat2)) *
            sin(dLon / 2) *
            sin(dLon / 2);
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return earthRadiusM * c;
  }

  static double _degToRad(double deg) => deg * (pi / 180.0);
}
