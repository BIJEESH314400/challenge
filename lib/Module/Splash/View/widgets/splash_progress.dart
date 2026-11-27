import 'package:flutter/material.dart';

import '../../../../core/utils/appColor/appColor.dart';

/// Thin cyan progress bar with a caption underneath.
class SplashProgress extends StatelessWidget {
  const SplashProgress({
    super.key,
    required this.progress,
    this.message = 'Loading vessel & 3D models...',
  });

  final double progress;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress),
            duration: const Duration(milliseconds: 120),
            builder: (context, value, _) => LinearProgressIndicator(
              key: const Key('splash_progress_bar'),
              value: value,
              minHeight: 4,
              backgroundColor: AppColors.splashTrack,
              valueColor:
                  const AlwaysStoppedAnimation<Color>(AppColors.cyanAccent),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          message,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            color: Colors.white.withValues(alpha: 0.88),
          ),
        ),
      ],
    );
  }
}
