import 'package:equatable/equatable.dart';

import '../model/part_catalog.dart';

enum InspectorStatus { loading, ready, error }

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

  /// Increases each time the Engine Room hotspot is tapped; the screen
  /// listens for changes (a one-shot "navigate" signal).
  final int engineRoomRequests;

  const InspectorState({
    this.status = InspectorStatus.loading,
    this.progress = 0,
    this.preparing = false,
    this.catalog,
    this.selected,
    this.errorMessage,
    this.fps,
    this.engineRoomRequests = 0,
  });

  bool get isReady => status == InspectorStatus.ready;

  InspectorState copyWith({
    InspectorStatus? status,
    double? progress,
    bool? preparing,
    PartCatalog? catalog,
    PartInfo? selected,
    bool clearSelected = false,
    String? errorMessage,
    int? fps,
    int? engineRoomRequests,
  }) {
    return InspectorState(
      status: status ?? this.status,
      progress: progress ?? this.progress,
      preparing: preparing ?? this.preparing,
      catalog: catalog ?? this.catalog,
      selected: clearSelected ? null : (selected ?? this.selected),
      errorMessage: errorMessage ?? this.errorMessage,
      fps: fps ?? this.fps,
      engineRoomRequests: engineRoomRequests ?? this.engineRoomRequests,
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
        engineRoomRequests,
      ];
}
