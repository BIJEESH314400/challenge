import 'package:equatable/equatable.dart';

import '../model/part_catalog.dart';

enum InspectorStatus { loading, ready, error }

/// Which 3D scene the viewer is showing.
enum InspectorScene { ship, engineRoom }

class InspectorState extends Equatable {
  final InspectorStatus status;

  /// 0-1 model download progress.
  final double progress;

  /// Download finished, mesh is being decoded (progress bar indeterminate).
  final bool preparing;

  final PartCatalog? catalog;
  final PartInfo? selected;
  final String? errorMessage;

  /// Frames per second reported by the viewer (debug display).
  final int? fps;

  /// Ship or engine room.
  final InspectorScene scene;

  /// Increases each time the Engine Room hotspot is tapped (kept for
  /// backwards compatibility with older callers/tests).
  final int engineRoomRequests;

  /// Open finding counts keyed by catalog part ID (e.g. "crane-1" -> 2).
  final Map<String, int> openFindingsByPart;

  /// The 3D ship <-> engine-room transition is running.
  final bool switchingScene;

  /// Part to select once the scene switch finishes (e.g. "show main engine"
  /// said while looking at the ship).
  final PartInfo? pendingSelection;

  /// Why the last scene switch failed (shown once as a snackbar).
  final String? sceneError;

  /// Increases every time a part is selected (tap, part list, voice, a
  /// floating tag), including the part that is ALREADY selected. The screen
  /// opens the info sheet whenever it changes, so tapping the highlighted
  /// part again reopens its sheet.
  final int sheetRequests;

  const InspectorState({
    this.status = InspectorStatus.loading,
    this.progress = 0,
    this.preparing = false,
    this.catalog,
    this.selected,
    this.errorMessage,
    this.fps,
    this.scene = InspectorScene.ship,
    this.engineRoomRequests = 0,
    this.openFindingsByPart = const {},
    this.switchingScene = false,
    this.pendingSelection,
    this.sceneError,
    this.sheetRequests = 0,
  });

  bool get isReady => status == InspectorStatus.ready;

  bool get isEngineRoom => scene == InspectorScene.engineRoom;

  int openFindingsFor(String partId) => openFindingsByPart[partId] ?? 0;

  int get totalOpenFindings =>
      openFindingsByPart.values.fold(0, (int a, int b) => a + b);

  InspectorState copyWith({
    InspectorStatus? status,
    double? progress,
    bool? preparing,
    PartCatalog? catalog,
    PartInfo? selected,
    bool clearSelected = false,
    String? errorMessage,
    bool clearError = false,
    int? fps,
    InspectorScene? scene,
    int? engineRoomRequests,
    Map<String, int>? openFindingsByPart,
    bool? switchingScene,
    PartInfo? pendingSelection,
    bool clearPending = false,
    String? sceneError,
    bool clearSceneError = false,
    int? sheetRequests,
  }) {
    return InspectorState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      preparing: preparing ?? this.preparing,
      catalog: catalog ?? this.catalog,
      selected: clearSelected ? null : (selected ?? this.selected),
      errorMessage:
          clearError ? null : (errorMessage ?? this.errorMessage),
      fps: fps ?? this.fps,
      scene: scene ?? this.scene,
      engineRoomRequests: engineRoomRequests ?? this.engineRoomRequests,
      openFindingsByPart: openFindingsByPart ?? this.openFindingsByPart,
      switchingScene: switchingScene ?? this.switchingScene,
      pendingSelection:
          clearPending ? null : (pendingSelection ?? this.pendingSelection),
      sceneError: clearSceneError ? null : (sceneError ?? this.sceneError),
      sheetRequests: sheetRequests ?? this.sheetRequests,
    );
  }

  @override
  List<Object?> get props => [
        status,
        progress,
        preparing,
        catalog,
        selected,
        errorMessage,
        fps,
        scene,
        engineRoomRequests,
        openFindingsByPart,
        switchingScene,
        pendingSelection,
        sceneError,
        sheetRequests,
      ];
}
