import 'package:flutter/material.dart';

import '../../../../core/config/config.dart';
import '../../../../core/utils/appColor/appColor.dart';

/// "Loading 3D model... 64%" card over a dimmed background (from the design).
class InspectorLoadingOverlay extends StatelessWidget {
  const InspectorLoadingOverlay({
    super.key,
    required this.progress,
    required this.preparing,
  });

  final double progress;
  final bool preparing;

  @override
  Widget build(BuildContext context) {
    final int percent = (progress * 100).round();
    final String title =
        preparing ? 'Preparing 3D model…' : 'Loading 3D model… $percent%';
    final String subtitle = preparing
        ? 'Decompressing geometry & textures'
        : percent == 0
            ? 'Starting 3D engine'
            : 'Streaming ${Config.vesselName} hull & deck mesh';

    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.darkBackground.withValues(alpha: 0.72),
        child: Center(
          child: Semantics(
            liveRegion: true,
            label: title,
            child: Container(
              width: 300,
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
              decoration: BoxDecoration(
                color: AppColors.darkSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.darkBorder),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppColors.marinePrimary,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.logoBorder),
                    ),
                    child: const Icon(Icons.view_in_ar_outlined,
                        color: AppColors.cyanBright),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.cyanBright,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      // indeterminate while decoding (no % available)
                      value: preparing ? null : progress,
                      minHeight: 5,
                      backgroundColor: AppColors.darkBorder,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.cyanAccent),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
