import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/results.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../Findings/Repository/findings_repository.dart';
import '../Repository/parts_repository.dart';
import '../Repository/viewer_bridge.dart';
import '../model/part_catalog.dart';
import '../model/viewer_message.dart';
import 'inspector_event.dart';
import 'inspector_state.dart';

/// ViewModel of the 3D inspector.
///
///   3D viewer (JS) --ViewerMessage--> InspectorBloc --ViewerBridge--> 3D viewer
///   Flutter UI     --events--------->      |
///                                          v
///                                   InspectorState -> overlays, cards, sheet
class InspectorBloc extends Bloc<InspectorEvent, InspectorState> {
  InspectorBloc({
    required ViewerBridge bridge,
    PartsRepository? partsRepository,
    FindingsRepository? findingsRepository,
  })  : _bridge = bridge,
        _partsRepository = partsRepository ?? getIt<PartsRepository>(),
        _findingsRepository = findingsRepository ??
            (getIt.isRegistered<FindingsRepository>()
                ? getIt<FindingsRepository>()
                : null),
        super(const InspectorState()) {
    on<InspectorStarted>(_onStarted);
    on<ViewerMessageReceived>(_onViewerMessage);
    on<PartSelected>((e, emit) => _select(e.part, emit));
    on<NodeSelected>(_onNodeSelected);
    on<SelectionCleared>(_onCleared);
    on<ResetViewRequested>(_onReset);
    on<ExitEngineRoomRequested>(
        (e, emit) => _switchScene(InspectorScene.ship, emit));
    on<EnterEngineRoomRequested>(
        (e, emit) => _switchScene(InspectorScene.engineRoom, emit));
    on<ViewerReloadRequested>(_onReload);
    on<FindingsRefreshRequested>(_onFindingsRefresh);
  }

  final ViewerBridge _bridge;
  final PartsRepository _partsRepository;
  final FindingsRepository? _findingsRepository;

  Future<void> _onStarted(
      InspectorStarted event, Emitter<InspectorState> emit) async {
    final APIResult<PartCatalog> result = await _partsRepository.getCatalog();
    if (result case Success(:final model)) {
      emit(state.copyWith(catalog: model));
    }

    final FindingsRepository? findingsRepo = _findingsRepository;
    if (findingsRepo != null) {
      await findingsRepo.seedIfNeeded();
      final APIResult<Map<String, int>> countsResult =
          await findingsRepo.openCountsByPart();
      if (countsResult case Success(:final model)) {
        emit(state.copyWith(openFindingsByPart: model));
      }
    }

    await _syncSceneOverlays();
    // If the catalogue fails the 3D view still works; taps fall back to
    // nothing selected and the part list button stays disabled.
  }

  Future<void> _onViewerMessage(
      ViewerMessageReceived event, Emitter<InspectorState> emit) async {
    switch (event.message) {
      case ViewerProgress(:final value, :final preparing):
        if (state.status == InspectorStatus.loading) {
          emit(state.copyWith(progress: value, preparing: preparing));
        }
      case ViewerLoaded():
        emit(state.copyWith(
          status: InspectorStatus.ready,
          progress: 1,
          preparing: false,
        ));
        await _syncSceneOverlays();
      case ViewerError(:final message):
        emit(state.copyWith(
          status: InspectorStatus.error,
          errorMessage: message,
          switchingScene: false,
          clearPending: true,
        ));
      case ViewerPartTapped(:final node):
        // Engine-room geometry (floor, walls, pipes) is not a part.
        if (node.startsWith('Room_')) {
          if (state.selected != null) {
            await _onCleared(const SelectionCleared(), emit);
          }
          break;
        }
        final PartCatalog? catalog = state.catalog;
        if (catalog != null && node.isNotEmpty) {
          // Group-aware: a crane bolt resolves to the whole crane.
          await _select(catalog.resolve(node), emit);
        }
      case ViewerEmptyTapped():
        if (state.selected != null) await _onCleared(const SelectionCleared(), emit);
      case ViewerEngineRoomTapped():
        emit(state.copyWith(engineRoomRequests: state.engineRoomRequests + 1));
        await _switchScene(InspectorScene.engineRoom, emit);
      case ViewerSceneChanged(:final engineRoom):
        await _onSceneChanged(engineRoom, emit);
      case ViewerSceneError(:final message):
        emit(state.copyWith(sceneError: message, clearPending: true));
      case ViewerFps(:final value):
        emit(state.copyWith(fps: value));
      case ViewerBridgeReady() || ViewerUnknown():
        break;
    }
  }

  Future<void> _onNodeSelected(
      NodeSelected event, Emitter<InspectorState> emit) async {
    final PartCatalog? catalog = state.catalog;
    if (catalog != null) await _select(catalog.resolve(event.node), emit);
  }

  /// Selects [part]. A part in the other scene (e.g. the main engine while
  /// the ship is on screen) first switches scene, then is selected when the
  /// viewer reports `sceneChanged`.
  Future<void> _select(PartInfo part, Emitter<InspectorState> emit) async {
    if (part.isEngineRoom != state.isEngineRoom) {
      if (!state.isReady || state.switchingScene) return;
      emit(state.copyWith(pendingSelection: part));
      await _switchScene(
        part.isEngineRoom ? InspectorScene.engineRoom : InspectorScene.ship,
        emit,
      );
      return;
    }
    // Selecting the part that is already selected still counts: its info
    // sheet opens again (and the camera re-frames it).
    emit(state.copyWith(selected: part, sheetRequests: state.sheetRequests + 1));
    await _bridge.select(part.members, part.name, category: part.category);
  }

  Future<void> _onSceneChanged(
      bool engineRoom, Emitter<InspectorState> emit) async {
    final PartInfo? pending = state.pendingSelection;
    emit(state.copyWith(
      scene: engineRoom ? InspectorScene.engineRoom : InspectorScene.ship,
      switchingScene: false,
      clearPending: true,
      clearSelected: true,
    ));
    await _syncSceneOverlays();
    if (pending != null && pending.isEngineRoom == engineRoom) {
      await _select(pending, emit);
    }
  }

  Future<void> _onCleared(
      SelectionCleared event, Emitter<InspectorState> emit) async {
    emit(state.copyWith(clearSelected: true));
    await _bridge.clearSelection();
  }

  Future<void> _onReset(
      ResetViewRequested event, Emitter<InspectorState> emit) async {
    emit(state.copyWith(clearSelected: true));
    await _bridge.resetView();
  }

  Future<void> _onReload(
      ViewerReloadRequested event, Emitter<InspectorState> emit) async {
    final InspectorScene scene = state.scene;
    emit(InspectorState(
      catalog: state.catalog,
      openFindingsByPart: state.openFindingsByPart,
      scene: scene,
    ));
    await _bridge.reload(engineRoom: scene == InspectorScene.engineRoom);
  }

  /// Switches between the ship and the engine-room GLB scene with a 3D
  /// transition inside the viewer (no page reload). The 3D view stays
  /// visible; [InspectorState.switchingScene] is true until the viewer
  /// reports `sceneChanged`.
  Future<void> _switchScene(
      InspectorScene scene, Emitter<InspectorState> emit) async {
    if (state.scene == scene || !state.isReady || state.switchingScene) return;
    emit(state.copyWith(
      switchingScene: true,
      clearSelected: true,
      clearSceneError: true,
    ));
    if (scene == InspectorScene.engineRoom) {
      await _bridge.enterEngineRoom();
    } else {
      await _bridge.exitEngineRoom();
    }
  }

  Future<void> _onFindingsRefresh(
      FindingsRefreshRequested event, Emitter<InspectorState> emit) async {
    final FindingsRepository? findingsRepo = _findingsRepository;
    if (findingsRepo == null) return;
    final APIResult<Map<String, int>> countsResult =
        await findingsRepo.openCountsByPart();
    if (countsResult case Success(:final model)) {
      emit(state.copyWith(openFindingsByPart: model));
      await _syncBadgesIfReady(state.catalog, model);
    }
  }

  /// Badges and floating name tags for the scene on screen.
  Future<void> _syncSceneOverlays() async {
    await _syncBadgesIfReady(state.catalog, state.openFindingsByPart);
    final PartCatalog? catalog = state.catalog;
    if (!state.isReady || catalog == null) return;
    await _bridge.setLabels(state.isEngineRoom
        ? catalog.allParts.where((PartInfo p) => p.isEngineRoom).toList()
        : const <PartInfo>[]);
  }

  Future<void> _syncBadgesIfReady(
      PartCatalog? catalog, Map<String, int> counts) async {
    if (!state.isReady || catalog == null) return;
    final Map<String, String> rawById = {
      for (final PartInfo p in catalog.allParts)
        if (p.isEngineRoom == state.isEngineRoom) p.id: p.rawName,
    };
    final Map<String, String> nameById = {
      for (final PartInfo p in catalog.allParts) p.id: p.name,
    };
    final Map<String, int> countsByNode = {};
    final Map<String, String> namesByNode = {};
    for (final MapEntry<String, int> entry in counts.entries) {
      final String? raw = rawById[entry.key];
      if (raw != null && entry.value > 0) {
        countsByNode[raw] = entry.value;
        namesByNode[raw] = nameById[entry.key] ?? raw;
      }
    }
    // Names first, so each badge reads "Gantry Crane 1 · 1 open".
    await _bridge.setBadgeNames(namesByNode);
    await _bridge.setBadges(countsByNode);
  }
}
