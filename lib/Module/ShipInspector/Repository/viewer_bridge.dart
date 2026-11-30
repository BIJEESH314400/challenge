import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/config/config.dart';
import '../../../core/services/local_asset_server.dart';
import '../model/part_catalog.dart';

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

  /// Friendly names shown on the badges ("Gantry Crane 1 · 1 open"):
  /// node name -> part name. Call before [setBadges]. Default no-op for
  /// simple test doubles.
  Future<void> setBadgeNames(Map<String, String> namesByNode) async {}

  /// Floating name tags over [parts] (the engine room's 12 machines).
  /// An empty list removes them. Default no-op for simple test doubles.
  Future<void> setLabels(List<PartInfo> parts) async {}

  /// 3D transition into the separate engine-room scene (12 EngineRoom_*
  /// machines). The viewer answers with a `sceneChanged` message.
  /// Default no-op so simple test doubles don't have to implement navigation.
  Future<void> enterEngineRoom() async {}

  /// 3D transition back to the ship, restoring the ship camera.
  Future<void> exitEngineRoom() async {}

  /// Reloads the whole viewer page on [engineRoom] or the ship (Retry after
  /// an error).
  Future<void> reload({required bool engineRoom}) async {}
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

  /// Opens the viewer page. Both scenes live in the same page: the ship and
  /// the engine room (loaded on demand); `scene` picks the one shown first.
  Future<void> _openViewer({required bool engineRoom}) async {
    try {
      await _server.start();
      await _controller.loadRequest(
        _server.url('/web/viewer.html', viewerQuery(engineRoom: engineRoom)),
      );
    } catch (e) {
      debugPrint('ViewerBridge scene load failed: $e');
    }
  }

  /// Page query for viewer.html.
  static Map<String, String> viewerQuery({bool engineRoom = false}) => {
        'model': Config.shipModelPath,
        'modelLow': Config.shipModelLowPath,
        'engineRoom': Config.engineRoomModelPath,
        if (engineRoom) 'scene': 'engineRoom',
      };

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
  Future<void> setBadgeNames(Map<String, String> namesByNode) =>
      _call('setBadgeNames', [namesByNode]);

  @override
  Future<void> setLabels(List<PartInfo> parts) => _call('setLabels', [
        [
          for (final PartInfo p in parts)
            {'members': p.members, 'label': p.tagLabel, 'category': p.category},
        ],
      ]);

  @override
  Future<void> enterEngineRoom() =>
      _call('enterEngineRoom', [Config.engineRoomModelPath]);

  @override
  Future<void> exitEngineRoom() => _call('exitEngineRoom');

  @override
  Future<void> reload({required bool engineRoom}) =>
      _openViewer(engineRoom: engineRoom);
}
