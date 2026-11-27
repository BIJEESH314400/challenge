import 'package:equatable/equatable.dart';

import '../../../core/model/inspection_status.dart';
import '../model/inspection_record_model.dart';

class RecordInspectionState extends Equatable {
  final InspectionStatus? status;
  final String note;
  final String? photoPath;

  final bool isPickingPhoto;
  final bool isSaving;

  /// Set after a successful save (the screen shows "saved" and closes).
  final InspectionRecord? saved;

  /// Show field errors only after the first Save attempt.
  final bool showValidation;

  /// One-off message (photo permission denied, save failed...).
  final String? message;

  const RecordInspectionState({
    this.status,
    this.note = '',
    this.photoPath,
    this.isPickingPhoto = false,
    this.isSaving = false,
    this.saved,
    this.showValidation = false,
    this.message,
  });

  /// Rules: a result is required; Fail / Needs Attention need a note
  /// explaining the problem. A photo is optional.
  String? get statusError =>
      showValidation && status == null ? 'Choose an inspection result' : null;

  String? get noteError => showValidation &&
          status != null &&
          status != InspectionStatus.pass &&
          note.trim().isEmpty
      ? 'Describe the problem for ${status!.label}'
      : null;

  bool get isValid =>
      status != null &&
      (status == InspectionStatus.pass || note.trim().isNotEmpty);

  RecordInspectionState copyWith({
    InspectionStatus? status,
    String? note,
    String? photoPath,
    bool clearPhoto = false,
    bool? isPickingPhoto,
    bool? isSaving,
    InspectionRecord? saved,
    bool? showValidation,
    String? message,
    bool clearMessage = false,
  }) {
    return RecordInspectionState(
      status: status ?? this.status,
      note: note ?? this.note,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      isPickingPhoto: isPickingPhoto ?? this.isPickingPhoto,
      isSaving: isSaving ?? this.isSaving,
      saved: saved ?? this.saved,
      showValidation: showValidation ?? this.showValidation,
      message: clearMessage ? null : (message ?? this.message),
    );
  }

  @override
  List<Object?> get props => [
        status, note, photoPath, isPickingPhoto, isSaving, saved,
        showValidation, message,
      ];
}
