import '../../../core/network/apiService.dart';
import '../../../core/network/apiServiceHandle.dart';
import '../../../core/network/apiUrls.dart';
import '../../../core/network/results.dart';
import '../model/part_catalog.dart';

/// Loads the part catalog (GET demo/parts) once and caches it:
/// the 3D inspector, part list, findings and voice commands all use it.
class PartsRepository {
  final BaseAPIService _apiService;
  final APIServiceHandlerImpl _apiHandler;

  PartsRepository(this._apiService, this._apiHandler);

  PartCatalog? _cache;

  Future<APIResult<PartCatalog>> getCatalog({bool forceRefresh = false}) async {
    if (_cache != null && !forceRefresh) return Success(_cache!);
    try {
      final APIResult<ApiResponse> response =
          await _apiService.getAPICall(APIURLS.parts);
      final APIResult<PartCatalog> result =
          _apiHandler.getSuccessErrorHandler<PartCatalog>(
        response,
        modelKey: 'Data',
        fromJson: PartCatalog.fromJson,
      );
      if (result case Success(:final model)) _cache = model;
      return result;
    } catch (_) {
      return const Failure(
        errorMessage: "Couldn't load the part catalogue",
        errorCode: '-500',
      );
    }
  }
}
