import 'dart:convert';

import 'package:flutter/services.dart';

import '../apiService.dart';

/// Server-side logic for GET demo/dashboard.
/// Data comes from `assets/data/mock_dashboard.json`.
class MockDashboardBackend {
  MockDashboardBackend(this._bundle);

  static const String dashboardAsset = 'assets/data/mock_dashboard.json';

  final AssetBundle _bundle;

  /// GET demo/dashboard
  /// -> { StatusCode: 0, EXMessage: "", Data: { vessel, stats, recentInspections } }
  Future<ApiResponse> dashboard(Map<String, dynamic> query) async {
    final Map<String, dynamic> data =
        jsonDecode(await _bundle.loadString(dashboardAsset))
            as Map<String, dynamic>;
    return {'StatusCode': 0, 'EXMessage': '', 'Data': data};
  }
}
