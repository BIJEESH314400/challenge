import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/results.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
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
  })  : _bridge = bridge,
        _partsRepository = partsRepository ?? getIt<PartsRepository>(),
        super(const InspectorState()) {
    on<InspectorStarted>(_onStarted);
    on<ViewerMessageReceived>(_onViewerMessage);
    on<PartSelected>((e, emit) => _select(e.part, emit));
    on<NodeSelected>(_onNodeSelected);
    on<SelectionCleared>(_onCleared);
    on<ResetViewRequested>(_onReset);
    on<ViewerReloadRequested>(_onReload);
  }

  final ViewerBridge _bridge;
  final PartsRepository _partsRepository;

  Future<void> _onStarted(
      InspectorStarted event, Emitter<InspectorState> emit) async {
    final APIResult<PartCatalog> result = await _partsRepository.getCatalog();
    if (result case Success(:final model)) {
      emit(state.copyWith(catalog: model));
    }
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
      case ViewerError(:final message):
        emit(state.copyWith(status: InspectorStatus.error, errorMessage: message));
      case ViewerPartTapped(:final node):
        final PartCatalog? catalog = state.catalog;
        if (catalog != null && node.isNotEmpty) {
          // Group-aware: a crane bolt resolves to the whole crane.
          await _select(catalog.resolve(node), emit);
        }
      case ViewerEmptyTapped():
        if (state.selected != null) await _onCleared(const SelectionCleared(), emit);
      case ViewerEngineRoomTapped():
        emit(state.copyWith(engineRoomRequests: state.engineRoomRequests + 1));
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

  Future<void> _select(PartInfo part, Emitter<InspectorState> emit) async {
    emit(state.copyWith(selected: part));
    await _bridge.select(part.members, part.name, category: part.category);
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

  void _onReload(ViewerReloadRequested event, Emitter<InspectorState> emit) {
    emit(InspectorState(catalog: state.catalog));
  }
}
