import 'package:flutter/material.dart';

import '../../../../core/config/config.dart';
import '../../../../core/utils/appColor/appColor.dart';

/// Version label (left) and "3D TWIN READY" pill (right).
class SplashTopBar extends StatelessWidget {
  const SplashTopBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const Text(
          Config.appVersion,
          style: TextStyle(
            fontFamily: 'monospace',
            fontFamilyFallback: ['RobotoMono', 'Courier'],
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.cyanBright,
            letterSpacing: 0.6,
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: AppColors.pillFill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.pillBorder),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.view_in_ar_outlined,
                size: 14,
                color: AppColors.cyanBright,
              ),
              SizedBox(width: 6),
              Text(
                '3D TWIN READY',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
