import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Manages on-demand download & storage of `mekelle.pmtiles` inside app
/// support storage so the APK stays small while the map works 100% offline.
class MapDownloader {
  MapDownloader({http.Client? client, Future<Directory> Function()? dirProvider})
    : _client = client ?? http.Client(),
      _dirProvider = dirProvider ?? getApplicationSupportDirectory;

  static const String fileName = 'mekelle.pmtiles';

  final http.Client _client;
  final Future<Directory> Function() _dirProvider;

  Future<File> getMapFile() async {
    // Check app-specific external storage first (writable via `adb push` on
    // Android without root and readable with zero storage permissions).
    if (Platform.isAndroid) {
      final extDir = await getExternalStorageDirectory();
      if (extDir != null) {
        final extFile = File(p.join(extDir.path, fileName));
        if (extFile.existsSync() && extFile.lengthSync() > 0) {
          return extFile;
        }
      }
    }
    final dir = await _dirProvider();
    return File(p.join(dir.path, fileName));
  }

  Future<bool> isDownloaded() async {
    final file = await getMapFile();
    return file.existsSync() && file.lengthSync() > 0;
  }

  /// Streams [url] to a `.tmp` file with [onProgress] (`0.0..1.0`, or `null`
  /// when content-length is unknown) and atomically renames on success.
  Future<File> download(
    String url, {
    void Function(double? progress)? onProgress,
  }) async {
    final uri = Uri.parse(url);
    final target = await getMapFile();
    final tmp = File('${target.path}.tmp');

    final request = http.Request('GET', uri);
    final response = await _client.send(request);
    if (response.statusCode != 200) {
      throw HttpException(
        'Map download failed (HTTP ${response.statusCode})',
        uri: uri,
      );
    }

    final totalBytes = response.contentLength ?? 0;
    var receivedBytes = 0;
    final sink = tmp.openWrite();

    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        receivedBytes += chunk.length;
        if (onProgress != null) {
          onProgress(totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0, 1) : null);
        }
      }
      await sink.flush();
      await sink.close();
      if (target.existsSync()) {
        await target.delete();
      }
      return await tmp.rename(target.path);
    } catch (e) {
      await sink.close();
      if (tmp.existsSync()) {
        await tmp.delete();
      }
      rethrow;
    }
  }
}
