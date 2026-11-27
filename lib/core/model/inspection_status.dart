import 'package:flutter/material.dart';

import '../utils/appColor/appColor.dart';

/// Inspection result from the brief: Pass, Fail or Needs Attention.
/// Colour + icon live here so every screen shows a status the same way
/// (brief: "consistent status colors with icons").
enum InspectionStatus {
  pass,
  fail,
  needsAttention;

  String get label => switch (this) {
        InspectionStatus.pass => 'Pass',
        InspectionStatus.fail => 'Fail',
        InspectionStatus.needsAttention => 'Needs Attention',
      };

  Color get color => switch (this) {
        InspectionStatus.pass => AppColors.pass,
        InspectionStatus.fail => AppColors.fail,
        InspectionStatus.needsAttention => AppColors.attention,
      };

  IconData get icon => switch (this) {
        InspectionStatus.pass => Icons.check_circle_rounded,
        InspectionStatus.fail => Icons.cancel_rounded,
        InspectionStatus.needsAttention => Icons.warning_rounded,
      };

  /// JSON value <-> enum ("pass", "fail", "needs_attention").
  String get apiValue =>
      this == InspectionStatus.needsAttention ? 'needs_attention' : name;

  static InspectionStatus fromApi(String? value) => switch (value) {
        'pass' => InspectionStatus.pass,
        'fail' => InspectionStatus.fail,
        _ => InspectionStatus.needsAttention,
      };
}
