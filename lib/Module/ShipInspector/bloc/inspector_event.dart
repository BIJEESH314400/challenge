import '../model/part_catalog.dart';
import '../model/viewer_message.dart';

/// Events for [InspectorBloc]. Using a Bloc (events) instead of a Cubit here
/// because the input is a stream of events from two sources: the 3D viewer
/// (taps, progress, errors) and the Flutter UI (part list, buttons).
sealed class InspectorEvent {
  const InspectorEvent();
}

/// Screen opened: load the part catalogue.
class InspectorStarted extends InspectorEvent {
  const InspectorStarted();
}

/// Anything the JavaScript viewer sent through FlutterBridge.
class ViewerMessageReceived extends InspectorEvent {
  final ViewerMessage message;
  const ViewerMessageReceived(this.message);
}

/// Picked from the searchable part list (zooms like a tap).
class PartSelected extends InspectorEvent {
  final PartInfo part;
  const PartSelected(this.part);
}

/// Picked by node name (used later by voice commands / findings).
class NodeSelected extends InspectorEvent {
  final String node;
  const NodeSelected(this.node);
}

class SelectionCleared extends InspectorEvent {
  const SelectionCleared();
}

class ResetViewRequested extends InspectorEvent {
  const ResetViewRequested();
}

/// Leave the engine-room scene and return to the ship.
class ExitEngineRoomRequested extends InspectorEvent {
  const ExitEngineRoomRequested();
}

/// Enter the engine-room scene via voice or UI.
class EnterEngineRoomRequested extends InspectorEvent {
  const EnterEngineRoomRequested();
}

/// After an error: the screen reloads the WebView.
class ViewerReloadRequested extends InspectorEvent {
  const ViewerReloadRequested();
}

/// Reloads open finding counts from SQLite and syncs 3D badges.
class FindingsRefreshRequested extends InspectorEvent {
  const FindingsRefreshRequested();
}
