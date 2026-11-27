import 'package:flutter/material.dart';

import '../../../../core/model/inspection_status.dart';

/// Pass / Fail / Needs Attention cards (icon + colour, never colour alone).
class StatusSelector extends StatelessWidget {
  const StatusSelector({
    super.key,
    required this.selected,
    required this.onSelected,
    this.errorText,
  });

  final InspectionStatus? selected;
  final ValueChanged<InspectionStatus> onSelected;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (final InspectionStatus s in InspectionStatus.values) ...[
              if (s != InspectionStatus.values.first) const SizedBox(width: 10),
              Expanded(child: _StatusCard(
                status: s,
                selected: s == selected,
                onTap: () => onSelected(s),
              )),
            ],
          ],
        ),
        if (errorText != null) ...[
          const SizedBox(height: 6),
          Text(errorText!, style: TextStyle(fontSize: 12, color: scheme.error)),
        ],
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final InspectionStatus status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final BorderRadius radius = BorderRadius.circular(10);
    return Semantics(
      button: true,
      selected: selected,
      label: status.label,
      child: Material(
        color: selected ? status.color.withValues(alpha: 0.12) : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: selected ? status.color : scheme.outline,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: InkWell(
          key: Key('status_${status.apiValue}'),
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(status.icon, color: status.color, size: 24),
                  const SizedBox(height: 6),
                  Text(
                    status.label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: scheme.onSurface,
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
