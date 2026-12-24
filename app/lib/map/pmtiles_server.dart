import 'dart:convert';
import 'dart:io';

import 'package:pmtiles/pmtiles.dart';

/// Lightweight local loopback HTTP server (`127.0.0.1`) that serves vector
/// tiles directly from an on-device `.pmtiles` archive so `maplibre_gl` works
/// 100% offline with zero network calls.
class PmtilesServer {
  PmtilesServer._(this._server, this._archive);

  final HttpServer _server;
  final PmTilesArchive _archive;

  int get port => _server.port;

  /// URL to pass as `MapLibreMap.styleString`.
  String get styleUrl => 'http://127.0.0.1:$port/style.json';

  static Future<PmtilesServer> start(File pmtilesFile) async {
    final archive = await PmTilesArchive.fromFile(pmtilesFile);
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final instance = PmtilesServer._(server, archive);
    server.listen(instance._handleRequest);
    return instance;
  }

  /// Minimal offline MapLibre v8 style for Protomaps OSM vector tiles,
  /// using RatMap's light neutral palette (`#F7F7F3` / `#E6E7DF` / `#FFFFFF`).
  static Map<String, dynamic> buildStyleJson(int port) {
    return {
      'version': 8,
      'name': 'RatMap Mekelle Offline',
      'sources': {
        'protomaps': {
          'type': 'vector',
          'tiles': ['http://127.0.0.1:$port/tiles/{z}/{x}/{y}.mvt'],
          'maxzoom': 15,
        },
      },
      'layers': [
        {
          'id': 'background',
          'type': 'background',
          'paint': {'background-color': '#F7F7F3'},
        },
        {
          'id': 'landuse',
          'type': 'fill',
          'source': 'protomaps',
          'source-layer': 'landuse',
          'paint': {'fill-color': '#EFEFE8'},
        },
        {
          'id': 'water',
          'type': 'fill',
          'source': 'protomaps',
          'source-layer': 'water',
          'paint': {'fill-color': '#DDE4DC'},
        },
        {
          'id': 'buildings',
          'type': 'fill',
          'source': 'protomaps',
          'source-layer': 'buildings',
          'paint': {'fill-color': '#E6E7DF'},
        },
        {
          'id': 'roads-casing',
          'type': 'line',
          'source': 'protomaps',
          'source-layer': 'roads',
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {'line-color': '#D0D2C6', 'line-width': 3.5},
        },
        {
          'id': 'roads',
          'type': 'line',
          'source': 'protomaps',
          'source-layer': 'roads',
          'layout': {'line-cap': 'round', 'line-join': 'round'},
          'paint': {'line-color': '#FFFFFF', 'line-width': 2.5},
        },
      ],
    };
  }

  Future<void> _handleRequest(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (path == '/style.json') {
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(buildStyleJson(port)));
        await request.response.close();
        return;
      }

      final match = RegExp(r'^/tiles/(\d+)/(\d+)/(\d+)\.mvt$').firstMatch(path);
      if (match != null) {
        final z = int.parse(match.group(1)!);
        final x = int.parse(match.group(2)!);
        final y = int.parse(match.group(3)!);
        final tileId = ZXY(z, x, y).toTileId();
        final tile = await _archive.tile(tileId);

        try {
          final bytes = tile.bytes();
          request.response
            ..statusCode = HttpStatus.ok
            ..headers.set('Content-Type', 'application/x-protobuf')
            ..add(bytes);
          await request.response.close();
        } on TileNotFoundException {
          request.response.statusCode = HttpStatus.noContent;
          await request.response.close();
        }
        return;
      }

      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } catch (_) {
      request.response.statusCode = HttpStatus.internalServerError;
      await request.response.close();
    }
  }

  Future<void> close() async {
    await _server.close(force: true);
  }
}
