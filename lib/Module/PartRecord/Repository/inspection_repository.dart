import '../../../core/network/results.dart';
import '../model/inspection_record_model.dart';
import 'inspection_local_data_source.dart';

/// Inspection records, stored locally on the phone (brief req. 7).
/// Same APIResult contract as the API repositories, so cubits handle
/// local and remote data the same way.
class InspectionRepository {
  InspectionRepository(this._local);

  final InspectionLocalDataSource _local;

  Future<APIResult<InspectionRecord>> save(InspectionRecord record) async {
    try {
      await _local.insert(record);
      return Success(record);
    } catch (_) {
      return const Failure(
        errorMessage: "Couldn't save the record. Please try again.",
        errorCode: 'db-insert',
      );
    }
  }

  /// All records, newest first (History screen).
  Future<APIResult<List<InspectionRecord>>> history() async {
    try {
      return Success(await _local.all());
    } catch (_) {
      return const Failure(
        errorMessage: "Couldn't load the inspection history.",
        errorCode: 'db-read',
      );
    }
  }

  /// Records for one part, newest first.
  Future<APIResult<List<InspectionRecord>>> forPart(String partId) async {
    try {
      return Success(await _local.forPart(partId));
    } catch (_) {
      return const Failure(
        errorMessage: "Couldn't load this part's records.",
        errorCode: 'db-read',
      );
    }
  }
}
