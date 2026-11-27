import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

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
}

/// Real implementation: calls `window.viewer.*` inside the WebView.
class WebViewViewerBridge implements ViewerBridge {
  WebViewViewerBridge(this._controller);

  final WebViewController _controller;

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
}
