import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:maplibre_gl/maplibre_gl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ratmap/config/app_config.dart';
import 'package:ratmap/data/db/app_database.dart';
import 'package:ratmap/data/sync/sync_coordinator.dart';
import 'package:ratmap/map/map_downloader.dart';
import 'package:ratmap/map/pmtiles_server.dart';
import 'package:ratmap/theme/tokens.dart';
import 'package:ratmap/tracking/foreground_service.dart';
import 'package:ratmap/tracking/permissions.dart';
import 'package:ratmap/widgets/pause_button.dart';
import 'package:ratmap/widgets/status_chip.dart';

/// Full-screen map screen (the only main screen in RatMap v1).
///
/// Displays today's recorded path, current position dot + accuracy halo,
/// top-center [StatusChip], and bottom-center [PauseButton].
class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.database,
    this.styleString,
    this.enableTracking = true,
    this.mapBuilder,
  });

  final AppDatabase database;

  /// Optional MapLibre style JSON/URL (defaults to an offline light canvas
  /// until the local Mekelle PMTiles server is wired in Phase 2).
  final String? styleString;

  /// Set to `false` in widget tests to skip Android permission/service calls.
  final bool enableTracking;

  /// Optional override for widget tests where native MapLibre views aren't used.
  final WidgetBuilder? mapBuilder;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  static const String _pathSourceId = 'ratmap-today-path';
  static const String _pathCasingLayerId = 'ratmap-today-path-casing';
  static const String _pathLineLayerId = 'ratmap-today-path-line';

  static const String _posSourceId = 'ratmap-current-pos';
  static const String _posAccuracyLayerId = 'ratmap-current-pos-accuracy';
  static const String _posDotLayerId = 'ratmap-current-pos-dot';

  /// Minimal offline-safe MapLibre v8 style matching `RatMapColors.bgSurface`.
  static final String _defaultOfflineStyleJson = jsonEncode({
    'version': 8,
    'name': 'RatMap Light Offline',
    'sources': <String, dynamic>{},
    'layers': [
      {
        'id': 'background',
        'type': 'background',
        'paint': {'background-color': '#F7F7F3'},
      },
    ],
  });

  MapLibreMapController? _mapController;
  PmtilesServer? _tileServer;
  SyncCoordinator? _syncCoordinator;
  final MapDownloader _mapDownloader = MapDownloader();
  String? _activeStyleString;
  bool _mapDownloaded = false;
  bool _isDownloadingMap = false;
  double? _downloadProgress;
  String? _downloadError;
  bool _styleLoaded = false;
  bool _centeredOnFirstFix = false;
  int _subscribedDayUtcMs = 0;
  StreamSubscription<List<LocationPoint>>? _pointsSub;
  List<LocationPoint> _todayPoints = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeStyleString = widget.styleString;
    _subscribeTodayPoints();

    if (widget.enableTracking) {
      FlutterForegroundTask.addTaskDataCallback(_onTaskData);
      _syncCoordinator = SyncCoordinator(database: widget.database)..start();
      _initOfflineMap();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _bootstrapTracking();
      });
    }
  }

  void _subscribeTodayPoints() {
    final startOfTodayUtcMs = AppDatabase.startOfLocalDayUtcMs(DateTime.now());
    if (_subscribedDayUtcMs == startOfTodayUtcMs && _pointsSub != null) return;
    _subscribedDayUtcMs = startOfTodayUtcMs;
    _pointsSub?.cancel();
    _pointsSub = widget.database
        .watchPointsSince(startOfTodayUtcMs)
        .listen(_onPointsUpdated);
  }

  void _onTaskData(Object data) {
    if (data == 'db_updated' && mounted) {
      _notifyDriftTablesUpdated();
    }
  }

  void _notifyDriftTablesUpdated() {
    widget.database.markTablesUpdated({
      widget.database.locationPoints,
      widget.database.appStates,
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _subscribeTodayPoints();
      _notifyDriftTablesUpdated();
      _syncCoordinator?.triggerIfOnline();
    }
  }

  Future<void> _initOfflineMap() async {
    try {
      if (await _mapDownloader.isDownloaded()) {
        final file = await _mapDownloader.getMapFile();
        final server = await PmtilesServer.start(file);
        if (!mounted) {
          await server.close();
          return;
        }
        setState(() {
          _tileServer = server;
          _mapDownloaded = true;
          _styleLoaded = false;
          _mapController = null;
          _activeStyleString = server.styleUrl;
        });
      }
    } catch (_) {
      // Fall back cleanly to offline light canvas if archive cannot open.
    }
  }

  Future<void> _downloadMekelleMap() async {
    if (_isDownloadingMap || AppConfig.mekelleMapUrl.isEmpty) return;
    setState(() {
      _isDownloadingMap = true;
      _downloadProgress = 0;
      _downloadError = null;
    });
    try {
      final file = await _mapDownloader.download(
        AppConfig.mekelleMapUrl,
        onProgress: (p) {
          if (mounted) setState(() => _downloadProgress = p);
        },
      );
      await _tileServer?.close();
      final server = await PmtilesServer.start(file);
      if (!mounted) {
        await server.close();
        return;
      }
      setState(() {
        _tileServer = server;
        _mapDownloaded = true;
        _isDownloadingMap = false;
        _styleLoaded = false;
        _mapController = null;
        _activeStyleString = server.styleUrl;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _isDownloadingMap = false;
          _downloadError = 'Map download failed';
        });
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (widget.enableTracking) {
      FlutterForegroundTask.removeTaskDataCallback(_onTaskData);
    }
    _pointsSub?.cancel();
    _syncCoordinator?.dispose();
    _tileServer?.close();
    super.dispose();
  }

  Future<void> _bootstrapTracking() async {
    if (!mounted) return;
    final granted = await TrackingPermissions.ensureReady(context);
    if (!granted || !mounted) return;

    final state = await widget.database.getAppState();
    await RatMapTrackingService.syncWithPauseState(state.isPaused);
  }

  Future<void> _togglePause(bool currentlyPaused) async {
    final nextPaused = !currentlyPaused;
    await widget.database.setPaused(nextPaused);
    if (widget.enableTracking) {
      await RatMapTrackingService.syncWithPauseState(nextPaused);
      // Even when paused, flush any queued unsent points when online.
      await _syncCoordinator?.triggerIfOnline(ignoreBackoff: true);
    }
  }

  void _onPointsUpdated(List<LocationPoint> points) {
    _todayPoints = points;
    if (_styleLoaded) {
      _syncMapSources();
    }
  }

  Future<void> _onStyleLoaded() async {
    final controller = _mapController;
    if (controller == null) return;

    await controller.addGeoJsonSource(_pathSourceId, _buildPathGeoJson());
    await controller.addLineLayer(
      _pathSourceId,
      _pathCasingLayerId,
      const LineLayerProperties(
        lineColor: '#FFFFFF',
        lineWidth: RatMapSizes.pathCasingWidth,
        lineCap: 'round',
        lineJoin: 'round',
      ),
    );
    await controller.addLineLayer(
      _pathSourceId,
      _pathLineLayerId,
      const LineLayerProperties(
        lineColor: '#56662A',
        lineWidth: RatMapSizes.pathWidth,
        lineCap: 'round',
        lineJoin: 'round',
      ),
    );

    await controller.addGeoJsonSource(_posSourceId, _buildPositionGeoJson());
    await controller.addCircleLayer(
      _posSourceId,
      _posAccuracyLayerId,
      const CircleLayerProperties(
        circleColor: '#A3B565',
        circleOpacity: 0.2,
        circleRadius: 32,
      ),
    );
    await controller.addCircleLayer(
      _posSourceId,
      _posDotLayerId,
      const CircleLayerProperties(
        circleColor: '#A3B565',
        circleRadius: RatMapSizes.dotSize / 2,
        circleStrokeColor: '#1F2416',
        circleStrokeWidth: 1.5,
      ),
    );

    _styleLoaded = true;
    await _syncMapSources();
  }

  Future<void> _syncMapSources() async {
    final controller = _mapController;
    if (controller == null || !_styleLoaded) return;

    await controller.setGeoJsonSource(_pathSourceId, _buildPathGeoJson());
    await controller.setGeoJsonSource(_posSourceId, _buildPositionGeoJson());

    if (!_centeredOnFirstFix && _todayPoints.isNotEmpty) {
      _centeredOnFirstFix = true;
      final latest = _todayPoints.last;
      await controller.animateCamera(
        CameraUpdate.newLatLng(LatLng(latest.latitude, latest.longitude)),
      );
    }
  }

  Map<String, dynamic> _buildPathGeoJson() {
    if (_todayPoints.length < 2) {
      return {'type': 'FeatureCollection', 'features': <dynamic>[]};
    }
    return {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              for (final p in _todayPoints) [p.longitude, p.latitude],
            ],
          },
          'properties': <String, dynamic>{},
        },
      ],
    };
  }

  Map<String, dynamic> _buildPositionGeoJson() {
    if (_todayPoints.isEmpty) {
      return {'type': 'FeatureCollection', 'features': <dynamic>[]};
    }
    final latest = _todayPoints.last;
    return {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'geometry': {
            'type': 'Point',
            'coordinates': [latest.longitude, latest.latitude],
          },
          'properties': <String, dynamic>{},
        },
      ],
    };
  }

  Widget _buildMap() {
    if (widget.mapBuilder != null) {
      return widget.mapBuilder!(context);
    }
    return MapLibreMap(
      key: ValueKey(_activeStyleString ?? 'default-offline'),
      styleString: _activeStyleString ?? _defaultOfflineStyleJson,
      initialCameraPosition: const CameraPosition(
        target: LatLng(AppConfig.defaultLatitude, AppConfig.defaultLongitude),
        zoom: AppConfig.defaultZoom,
      ),
      compassEnabled: false,
      rotateGesturesEnabled: false,
      tiltGesturesEnabled: false,
      attributionButtonMargins: const Point(-1000, -1000),
      onMapCreated: (controller) => _mapController = controller,
      onStyleLoadedCallback: _onStyleLoaded,
    );
  }

  Widget _buildMapDownloadChip() {
    final String label;
    if (_isDownloadingMap) {
      final pct = _downloadProgress != null
          ? ' ${(_downloadProgress! * 100).round()}%'
          : '';
      label = 'Downloading Mekelle map$pct';
    } else if (_downloadError != null) {
      label = 'Retry Mekelle map download';
    } else {
      label = 'Download Mekelle map';
    }

    return GestureDetector(
      onTap: _isDownloadingMap ? null : _downloadMekelleMap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: RatMapSpacing.md,
          vertical: RatMapSpacing.xs + 2,
        ),
        decoration: BoxDecoration(
          color: RatMapColors.bgElevated,
          border: Border.all(
            color: _downloadError != null
                ? RatMapColors.borderDanger
                : RatMapColors.borderStrong,
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: RatMapTypography.captionStatus.copyWith(
            color: _downloadError != null
                ? RatMapColors.textDanger
                : RatMapColors.textPrimary,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RatMapColors.bgSurface,
      body: Stack(
        fit: StackFit.expand,
        children: [
          _buildMap(),
          SafeArea(
            child: StreamBuilder<AppState>(
              stream: widget.database.watchAppState(),
              builder: (context, stateSnap) {
                final appState = stateSnap.data;
                final isPaused = appState?.isPaused ?? false;
                final lastSyncAt = appState?.lastSyncAtMs != null
                    ? DateTime.fromMillisecondsSinceEpoch(
                        appState!.lastSyncAtMs!,
                        isUtc: true,
                      ).toLocal()
                    : null;
                final lastSyncError = appState?.lastSyncError;

                return StreamBuilder<int>(
                  stream: widget.database.watchUnsentCount(),
                  builder: (context, countSnap) {
                    final unsentCount = countSnap.data ?? 0;
                    final chipData = StatusChipData.fromState(
                      isPaused: isPaused,
                      unsentCount: unsentCount,
                      lastSyncAt: lastSyncAt,
                      lastSyncError: lastSyncError,
                    );

                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        Align(
                          alignment: Alignment.topCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(
                              top: RatMapSpacing.lg,
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                StatusChip(data: chipData),
                                if (widget.enableTracking &&
                                    !_mapDownloaded &&
                                    AppConfig.mekelleMapUrl.isNotEmpty) ...[
                                  const SizedBox(height: RatMapSpacing.sm),
                                  _buildMapDownloadChip(),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Padding(
                            padding: const EdgeInsets.only(bottom: 36),
                            child: PauseButton(
                              isPaused: isPaused,
                              onPressed: () => _togglePause(isPaused),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
