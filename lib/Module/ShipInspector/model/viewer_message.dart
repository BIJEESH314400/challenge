import 'dart:convert';

/// A message sent by the JavaScript 3D viewer through the `FlutterBridge`
/// channel. JSON like {"type":"partTapped","node":"Crane_Glass"} is parsed
/// into one of these typed classes, so the Bloc never handles raw strings.
sealed class ViewerMessage {
  const ViewerMessage();

  static ViewerMessage parse(String raw) {
    try {
      final Map<String, dynamic> m = jsonDecode(raw) as Map<String, dynamic>;
      double numberOf(String k) => (m[k] as num?)?.toDouble() ?? 0;
      return switch (m['type']) {
        'bridgeReady' => const ViewerBridgeReady(),
        'progress' => ViewerProgress(
            value: numberOf('value').clamp(0.0, 1.0).toDouble(),
            preparing: m['phase'] == 'preparing',
          ),
        'loaded' => ViewerLoaded(
            nodes: numberOf('nodes').toInt(),
            triangles: numberOf('triangles').toInt(),
          ),
        'partTapped' => ViewerPartTapped(m['node']?.toString() ?? ''),
        'emptyTapped' => const ViewerEmptyTapped(),
        'engineRoomTapped' => const ViewerEngineRoomTapped(),
        'sceneChanged' => ViewerSceneChanged(
            engineRoom: m['scene'] == 'engineRoom',
          ),
        'sceneError' =>
          ViewerSceneError(m['message']?.toString() ?? 'Scene change failed'),
        'fps' => ViewerFps(numberOf('value').toInt()),
        'error' => ViewerError(m['message']?.toString() ?? 'Unknown 3D error'),
        _ => ViewerUnknown(raw),
      };
    } catch (_) {
      return ViewerUnknown(raw);
    }
  }
}

class ViewerBridgeReady extends ViewerMessage {
  const ViewerBridgeReady();
}

/// Download progress (0-1). [preparing] = download done, decoding the mesh.
class ViewerProgress extends ViewerMessage {
  final double value;
  final bool preparing;
  const ViewerProgress({required this.value, this.preparing = false});
}

class ViewerLoaded extends ViewerMessage {
  final int nodes;
  final int triangles;
  const ViewerLoaded({required this.nodes, required this.triangles});
}

class ViewerPartTapped extends ViewerMessage {
  final String node;
  const ViewerPartTapped(this.node);
}

class ViewerEmptyTapped extends ViewerMessage {
  const ViewerEmptyTapped();
}

class ViewerEngineRoomTapped extends ViewerMessage {
  const ViewerEngineRoomTapped();
}

/// The ship <-> engine-room 3D transition finished; [engineRoom] says which
/// scene is now on screen.
class ViewerSceneChanged extends ViewerMessage {
  const ViewerSceneChanged({required this.engineRoom});
  final bool engineRoom;
}

/// The other scene couldn't be opened; the viewer stayed where it was.
class ViewerSceneError extends ViewerMessage {
  const ViewerSceneError(this.message);
  final String message;
}

class ViewerFps extends ViewerMessage {
  final int value;
  const ViewerFps(this.value);
}

class ViewerError extends ViewerMessage {
  final String message;
  const ViewerError(this.message);
}

class ViewerUnknown extends ViewerMessage {
  final String raw;
  const ViewerUnknown(this.raw);
}
