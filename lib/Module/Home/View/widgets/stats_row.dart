import 'package:flutter/material.dart';

import '../../../../widgets/app_card.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../model/dashboard_model.dart';

/// Three stat cards: Parts inspected / Open findings / Pending.
class StatsRow extends StatelessWidget {
  const StatsRow({
    super.key,
    required this.stats,
    this.onPartsInspected,
    this.onOpenFindings,
    this.onPending,
  });

  final DashboardStats stats;

  /// Tap handlers: each card opens the list behind its number.
  final VoidCallback? onPartsInspected;
  final VoidCallback? onOpenFindings;
  final VoidCallback? onPending;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _StatCard(
              key: const Key('stat_parts_inspected'),
              label: 'Parts inspected',
              value: stats.partsInspected,
              onTap: onPartsInspected,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              key: const Key('stat_open_findings'),
              label: 'Open findings',
              value: stats.openFindings,
              showOpenPill: stats.openFindings > 0,
              onTap: onOpenFindings,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _StatCard(
              key: const Key('stat_pending'),
              label: 'Pending',
              value: stats.pending,
              onTap: onPending,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    super.key,
    required this.label,
    required this.value,
    this.showOpenPill = false,
    this.onTap,
  });

  final String label;
  final int value;
  final bool showOpenPill;

  /// Opens the list behind the number; null = not tappable.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label: $value',
      button: onTap != null,
      excludeSemantics: true,
      child: AppCard(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  '$value',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                if (showOpenPill) ...[
                  const Spacer(),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.fail,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Text(
                      'Open',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
