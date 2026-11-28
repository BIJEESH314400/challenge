import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/config/config.dart';
import '../../../core/services/local_asset_server.dart';

/// Commands Flutter sends to the 3D viewer.
/// The Bloc depends on this abstract class, not on the WebView, so it can be
/// unit-tested with a fake bridge (no WebView, no 3D).
abstract class ViewerBridge {
  /// Highlight [members] (node names), dim everything else, fly the camera
  /// to them and show [label] above them. [category] picks the label icon.
  Future<void> select(List<String> members, String label, {String category = ''});

  Future<void> clearSelection();

  /// Clear selection and fly back to the starting camera view.
  Future<void> resetView();

  /// Red counters over parts: node name -> count (0 hides it).
  Future<void> setBadges(Map<String, int> countsByNode);

  /// Loads the separate engine-room scene (12 EngineRoom_* machines).
  /// Default no-op so simple test doubles don't have to implement navigation.
  Future<void> enterEngineRoom() async {}

  /// Reloads the ship scene after the engine room.
  Future<void> exitEngineRoom() async {}
}

/// Real implementation: calls `window.viewer.*` inside the WebView.
class WebViewViewerBridge implements ViewerBridge {
  WebViewViewerBridge(this._controller, this._server);

  final WebViewController _controller;
  final LocalAssetServer _server;

  /// Arguments go through jsonEncode, so names can never break the JS
  /// (no string concatenation of raw values).
  Future<void> _call(String function, [List<Object?> args = const []]) async {
    final String params = args.map(jsonEncode).join(', ');
    try {
      await _controller.runJavaScript(
        'window.viewer && window.viewer.$function($params);',
      );
    } catch (e) {
      debugPrint('ViewerBridge.$function failed: $e');
    }
  }

  /// The engine room is a separate GLB scene: the same viewer page is
  /// reloaded with a different `model` query (and `hotspot=0` so the ship's
  /// engine-room hotspot is hidden).
  Future<void> _openViewer({
    required String model,
    String? modelLow,
    bool hotspot = true,
  }) async {
    try {
      await _server.start();
      await _controller.loadRequest(
        _server.url('/web/viewer.html', {
          'model': model,
          if (modelLow != null) 'modelLow': modelLow,
          if (!hotspot) 'hotspot': '0',
        }),
      );
    } catch (e) {
      debugPrint('ViewerBridge scene load failed: $e');
    }
  }

  @override
  Future<void> select(List<String> members, String label,
          {String category = ''}) =>
      _call('select', [members, label, category]);

  @override
  Future<void> clearSelection() => _call('clearSelection');

  @override
  Future<void> resetView() => _call('resetView');

  @override
  Future<void> setBadges(Map<String, int> countsByNode) => _call('setBadges', [
        [
          for (final MapEntry<String, int> e in countsByNode.entries)
            {'node': e.key, 'count': e.value},
        ],
      ]);

  @override
  Future<void> enterEngineRoom() => _openViewer(
        model: Config.engineRoomModelPath,
        hotspot: false,
      );

  @override
  Future<void> exitEngineRoom() => _openViewer(
        model: Config.shipModelPath,
        modelLow: Config.shipModelLowPath,
      );
}
