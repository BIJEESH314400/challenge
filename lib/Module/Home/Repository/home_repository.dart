import '../../../core/network/apiService.dart';
import '../../../core/network/apiServiceHandle.dart';
import '../../../core/network/apiUrls.dart';
import '../../../core/network/results.dart';
import '../model/dashboard_model.dart';

/// Home data: GET demo/dashboard -> DashboardModel.
class HomeRepository {
  final BaseAPIService _apiService;
  final APIServiceHandlerImpl _apiHandler;

  HomeRepository(this._apiService, this._apiHandler);

  Future<APIResult<DashboardModel>> getDashboard() async {
    try {
      final APIResult<ApiResponse> response =
          await _apiService.getAPICall(APIURLS.dashboard);
      return _apiHandler.getSuccessErrorHandler<DashboardModel>(
        response,
        modelKey: 'Data',
        fromJson: DashboardModel.fromJson,
      );
    } catch (_) {
      return const Failure(
        errorMessage: "Couldn't load the dashboard",
        errorCode: '-500',
      );
    }
  }
}
