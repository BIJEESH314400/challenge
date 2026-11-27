import 'package:flutter/material.dart';

import '../../../../Widgets/app_card.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../../../core/utils/date_format.dart';
import '../../model/dashboard_model.dart';

/// Vessel summary + "Open 3D Inspector" button.
class VesselCard extends StatelessWidget {
  const VesselCard({super.key, required this.vessel, required this.onOpen});

  final VesselModel vessel;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const _VesselThumbnail(),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      vessel.name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      vessel.type,
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                    if (vessel.lastInspection != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Last: ${AppDateFormat.date(vessel.lastInspection!)}',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              key: const Key('open_inspector_button'),
              onPressed: onOpen,
              style: FilledButton.styleFrom(
                backgroundColor: scheme.primary,
                foregroundColor: scheme.onPrimary,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(4),
                ),
                textStyle:
                    const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
              ),
              icon: const Icon(Icons.threed_rotation, size: 20),
              label: const Text('Open 3D Inspector'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ship picture. Placeholder art for now; can be swapped for a render
/// of the 3D model once the viewer exists.
class _VesselThumbnail extends StatelessWidget {
  const _VesselThumbnail();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 76,
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.splashTop, AppColors.splashBottom],
        ),
      ),
      child: const Icon(
        Icons.directions_boat_filled_rounded,
        color: Colors.white,
        size: 34,
      ),
    );
  }
}
