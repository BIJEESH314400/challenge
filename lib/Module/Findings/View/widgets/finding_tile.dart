import 'dart:io';

import 'package:flutter/material.dart';

import 'package:challenge/widgets/app_card.dart';
import 'package:challenge/core/utils/date_format.dart';
import 'package:challenge/core/utils/appColor/appColor.dart';
import 'package:challenge/Module/Findings/model/finding_record.dart';

/// Card displaying a single [FindingRecord] with severity, status, photo,
/// inspector metadata, timestamp, and an optional Resolve/Reopen action.
class FindingTile extends StatelessWidget {
  const FindingTile({
    super.key,
    required this.finding,
    this.showPartName = false,
    this.toggling = false,
    this.onToggleStatus,
  });

  final FindingRecord finding;
  final bool showPartName;
  final bool toggling;
  final VoidCallback? onToggleStatus;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String? trimmedPhoto = finding.photoPath?.trim();
    final bool hasPhoto = trimmedPhoto != null && trimmedPhoto.isNotEmpty;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _BadgeChip(
                icon: finding.severity.icon,
                label: finding.severity.label,
                color: finding.severity.color,
              ),
              _BadgeChip(
                icon: finding.status.icon,
                label: finding.status.label,
                color: finding.status.color,
              ),
            ],
          ),
          if (showPartName) ...[
            const SizedBox(height: 8),
            Text(
              finding.partName,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            finding.description,
            style: TextStyle(
              fontSize: 13.5,
              color: scheme.onSurface,
            ),
          ),
          if (hasPhoto) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                height: 120,
                width: double.infinity,
                color: scheme.outline.withValues(alpha: 0.25),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(
                      File(trimmedPhoto),
                      fit: BoxFit.cover,
                      cacheWidth: 400,
                      errorBuilder: (_, _, _) {
                        return Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.broken_image_outlined,
                                color: scheme.onSurfaceVariant,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Photo unavailable',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    if (!File(trimmedPhoto).existsSync())
                      Center(
                        child: Icon(
                          Icons.broken_image_outlined,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Divider(height: 1, color: scheme.outline.withValues(alpha: 0.5)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.person_outline_rounded,
                    size: 15,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      finding.inspectorName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                AppDateFormat.dateTime(finding.createdAt),
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (onToggleStatus != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                height: 44,
                child: OutlinedButton.icon(
                  key: Key('toggle_finding_${finding.id}'),
                  onPressed: toggling ? null : onToggleStatus,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: finding.isOpen
                        ? FindingStatus.resolved.color
                        : scheme.primary,
                    side: BorderSide(
                      color: finding.isOpen
                          ? FindingStatus.resolved.color.withValues(alpha: 0.6)
                          : scheme.outline,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  icon: toggling
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          finding.isOpen
                              ? Icons.check_circle_outline_rounded
                              : Icons.replay_rounded,
                          size: 17,
                        ),
                  label: Text(finding.isOpen ? 'Resolve' : 'Reopen'),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BadgeChip extends StatelessWidget {
  const _BadgeChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? color : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}