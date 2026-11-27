import 'package:flutter/material.dart';

import '../../../../Widgets/app_card.dart';
import '../../../../core/utils/date_format.dart';
import '../../model/dashboard_model.dart';

/// One row of "Recent inspections": status icon, part, location + time.
class RecentInspectionTile extends StatelessWidget {
  const RecentInspectionTile({
    super.key,
    required this.inspection,
    required this.onTap,
  });

  final RecentInspection inspection;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final status = inspection.status;
    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          // Icon + colour together, never colour alone (accessibility).
          Icon(status.icon, color: status.color, size: 22,
              semanticLabel: status.label),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  inspection.partName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${inspection.location} • '
                  '${AppDateFormat.dayTime(inspection.inspectedAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}
