import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Tiny HTTP server that serves bundled assets to the 3D WebView.
///
/// Why: a WebView can't reliably fetch a 17 MB .glb from `file://` URLs
/// (browsers block that for security). Serving the app's own assets over
/// http://127.0.0.1 makes the viewer work like a normal web page, fully
/// offline.
///
/// Safety: bound to the loopback address only (not reachable from the
/// network), random free port, GET only, and only the whitelisted asset
/// folders below can be read.
class LocalAssetServer {
  LocalAssetServer({AssetBundle? bundle}) : _bundle = bundle ?? rootBundle;

  final AssetBundle _bundle;
  HttpServer? _server;

  /// URL path prefix -> asset folder.
  static const Map<String, String> _routes = {
    '/web/': 'assets/web/',
    '/models/': 'assets/models/',
  };

  static const Map<String, String> _contentTypes = {
    'html': 'text/html; charset=utf-8',
    'js': 'application/javascript; charset=utf-8',
    'glb': 'model/gltf-binary',
    'json': 'application/json',
    'png': 'image/png',
  };

  bool get isRunning => _server != null;

  /// Starts once; later calls return the same base URL.
  Future<Uri> start() async {
    if (_server == null) {
      // Port 0 = let the OS pick any free port.
      final HttpServer server =
          await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen(_handle);
      _server = server;
    }
    return baseUri;
  }

  Uri get baseUri => Uri.parse('http://127.0.0.1:${_server!.port}');

  /// e.g. url('/web/viewer.html', {'model': '/models/container-ship.glb'})
  Uri url(String path, [Map<String, String>? query]) =>
      baseUri.replace(path: path, queryParameters: query);

  Future<void> _handle(HttpRequest request) async {
    final HttpResponse response = request.response;
    try {
      final String? asset = _assetFor(request.method, request.uri.path);
      if (asset == null) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final ByteData data = await _bundle.load(asset);
      final Uint8List bytes =
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final String ext = asset.split('.').last.toLowerCase();
      response.headers
        ..set(HttpHeaders.contentTypeHeader,
            _contentTypes[ext] ?? 'application/octet-stream')
        // Content-Length lets the viewer show real download progress (%).
        ..contentLength = bytes.length
        ..set(HttpHeaders.cacheControlHeader, 'no-cache');
      response.add(bytes);
    } catch (e) {
      debugPrint('LocalAssetServer: ${request.uri.path} -> $e');
      response.statusCode = HttpStatus.notFound;
    } finally {
      await response.close();
    }
  }

  /// Maps a URL path to an asset key, or null if it isn't allowed.
  @visibleForTesting
  static String? assetPathFor(String method, String path) =>
      _assetFor(method, path);

  static String? _assetFor(String method, String path) {
    if (method != 'GET' || path.contains('..')) return null;
    for (final MapEntry<String, String> r in _routes.entries) {
      if (path.startsWith(r.key) && path.length > r.key.length) {
        return r.value + path.substring(r.key.length);
      }
    }
    return null;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
  }
}
