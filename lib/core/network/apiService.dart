import 'results.dart';

/// Raw API response body (the JSON map the server sends back).
typedef ApiResponse = Map<String, dynamic>;

/// Contract for calling the backend. Repositories depend on this
/// abstract class, not on a concrete implementation, so the mock can be
/// swapped for a real HTTP service by changing one GetIt registration.
abstract class BaseAPIService {
  Future<APIResult<ApiResponse>> postAPICall(
    String urlPath,
    Map<String, dynamic> body,
  );

  Future<APIResult<ApiResponse>> getAPICall(
    String urlPath, [
    Map<String, dynamic>? query,
  ]);
}

/// Contract for turning a raw response into a typed model.
abstract class APIServiceHandler {
  APIResult<T> getSuccessErrorHandler<T>(
    APIResult<ApiResponse> result, {
    required T Function(Map<String, dynamic>) fromJson,
    String modelKey = '',
    int successCode = 0,
  });
}
