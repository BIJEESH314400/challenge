import 'package:flutter/material.dart';

import '../../../../Widgets/marine_inspect_logo.dart';
import '../../../../core/config/config.dart';
import '../../../../core/utils/appColor/appColor.dart';

/// Logo + app name + "Sign in to access vessel digital twins".
class LoginHeader extends StatelessWidget {
  const LoginHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const MarineInspectLogo(
          size: 56,
          borderRadius: 12,
          backgroundColor: AppColors.marinePrimary,
        ),
        const SizedBox(height: 16),
        Text(
          Config.appName,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
            letterSpacing: -0.2,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Sign in to access vessel digital twins',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}
