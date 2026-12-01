import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/model/inspection_status.dart';
import '../../../core/model/user_model.dart';
import '../../../core/network/results.dart';
import '../../../core/services/photo_service.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../../core/utils/id_generator.dart';
import '../../ShipInspector/model/part_catalog.dart';
import '../Repository/inspection_repository.dart';
import '../model/inspection_record_model.dart';
import 'record_inspection_state.dart';

/// ViewModel for the Record Inspection form.
class RecordInspectionCubit extends Cubit<RecordInspectionState> {
  RecordInspectionCubit({
    required this.part,
    required this.checklist,
    InspectionRepository? repository,
    PhotoService? photoService,
    SessionService? session,
    DateTime Function()? clock,
  })  : _repository = repository ?? getIt<InspectionRepository>(),
        _photos = photoService ?? getIt<PhotoService>(),
        _session = session ?? getIt<SessionService>(),
        _clock = clock ?? DateTime.now,
        super(RecordInspectionState(checklist: {
          for (final String item in part.checklist) item: checklist[item] ?? false,
        }));

  final PartInfo part;

  /// Checklist ticks from the info sheet (item text -> ticked). The form's
  /// live ticks are in [RecordInspectionState.checklist].
  final Map<String, bool> checklist;

  final InspectionRepository _repository;
  final PhotoService _photos;
  final SessionService _session;
  final DateTime Function() _clock;

  UserModel? get inspector => _session.currentUser;

  /// "now" for the inspector/time line (injectable for tests).
  DateTime get now => _clock();

  void selectStatus(InspectionStatus status) =>
      emit(state.copyWith(status: status));

  void updateNote(String note) => emit(state.copyWith(note: note));

  /// Tick / untick a checklist item (not after saving).
  void toggleCheck(String item) {
    if (state.isSaving || state.saved != null) return;
    if (!state.checklist.containsKey(item)) return;
    emit(state.copyWith(checklist: {
      ...state.checklist,
      item: !(state.checklist[item] ?? false),
    }));
  }

  Future<void> pickPhoto(PhotoSource source) async {
    if (state.isPickingPhoto) return;
    emit(state.copyWith(isPickingPhoto: true, clearMessage: true));
    final APIResult<String?> result = await _photos.pick(source);
    if (isClosed) return;
    switch (result) {
      case Success(:final model):
        emit(model == null // null = user cancelled: keep the old photo
            ? state.copyWith(isPickingPhoto: false)
            : state.copyWith(isPickingPhoto: false, photoPath: model));
      case Failure(:final errorMessage):
        emit(state.copyWith(isPickingPhoto: false, message: errorMessage));
    }
  }

  void removePhoto() => emit(state.copyWith(clearPhoto: true));

  void messageShown() => emit(state.copyWith(clearMessage: true));

  Future<void> save() async {
    if (state.isSaving || state.saved != null) return; // no double save
    if (!state.isValid) {
      emit(state.copyWith(showValidation: true));
      return;
    }
    emit(state.copyWith(isSaving: true, clearMessage: true));

    final UserModel? user = inspector;
    final InspectionRecord record = InspectionRecord(
      id: IdGenerator.newId('INS'),
      partId: part.id,
      partName: part.name,
      partCategory: part.category,
      partAssembly: part.assembly,
      rawNode: part.rawName,
      status: state.status!,
      note: state.note.trim(),
      photoPath: state.photoPath,
      checklist: Map<String, bool>.of(state.checklist),
      inspectorId: user?.id ?? '',
      inspectorName: user?.name ?? 'Unknown inspector',
      createdAt: now,
    );

    final APIResult<InspectionRecord> result = await _repository.save(record);
    if (isClosed) return;
    switch (result) {
      case Success(:final model):
        emit(state.copyWith(isSaving: false, saved: model));
      case Failure(:final errorMessage):
        emit(state.copyWith(isSaving: false, message: errorMessage));
    }
  }
}
