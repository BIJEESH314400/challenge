import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'apiService.dart';
import 'apiUrls.dart';
import 'mock/mock_auth_backend.dart';
import 'mock/mock_dashboard_backend.dart';
import 'mock/mock_parts_backend.dart';
import 'results.dart';

typedef MockRoute = Future<ApiResponse> Function(Map<String, dynamic> data);

/// Fake backend that implements [BaseAPIService].
/// Each URL from [APIURLS] is mapped to a local handler (a "route table"),
/// with a network-like delay and request/response logs, so the rest of the
/// app behaves exactly as with a real server.
class MockApiService implements BaseAPIService {
  MockApiService({
    AssetBundle? bundle,
    this.latency = const Duration(milliseconds: 800),
  }) {
    final AssetBundle assets = bundle ?? rootBundle;
    final MockAuthBackend auth = MockAuthBackend(assets);
    final MockDashboardBackend dashboard = MockDashboardBackend(assets);
    final MockPartsBackend parts = MockPartsBackend(assets);

    _postRoutes = {
      APIURLS.login: auth.login,
      APIURLS.logout: auth.logout,
    };
    _getRoutes = {
      APIURLS.dashboard: dashboard.dashboard,
      APIURLS.parts: parts.parts,
    };
  }

  final Duration latency;
  late final Map<String, MockRoute> _postRoutes;
  late final Map<String, MockRoute> _getRoutes;

  @override
  Future<APIResult<ApiResponse>> postAPICall(
    String urlPath,
    Map<String, dynamic> body,
  ) =>
      _call('POST', urlPath, body, _postRoutes);

  @override
  Future<APIResult<ApiResponse>> getAPICall(
    String urlPath, [
    Map<String, dynamic>? query,
  ]) =>
      _call('GET', urlPath, query ?? const {}, _getRoutes);

  Future<APIResult<ApiResponse>> _call(
    String method,
    String urlPath,
    Map<String, dynamic> data,
    Map<String, MockRoute> routes,
  ) async {
    final String url = '${APIURLS.baseUrl}$urlPath';
    _log('--- REQUEST ---\n$method $url\nBody: ${_hidePassword(data)}');

    await Future<void>.delayed(latency);

    final MockRoute? route = routes[urlPath];
    if (route == null) {
      _log('--- RESPONSE ---\n404 Not Found: $url');
      return Failure(errorMessage: 'Not found: $url', errorCode: '404');
    }

    try {
      final ApiResponse response = await route(data);
      _log('--- RESPONSE ---\n200 $url\n$response');
      return Success(response, statusCode: 200);
    } catch (e) {
      _log('--- RESPONSE ---\n500 $url\n$e');
      return const Failure(errorMessage: 'Server error', errorCode: '500');
    }
  }

  Map<String, dynamic> _hidePassword(Map<String, dynamic> data) =>
      data.containsKey('password') ? {...data, 'password': '***'} : data;

  void _log(String message) {
    if (kDebugMode) debugPrint(message);
  }
}
