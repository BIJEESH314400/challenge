import 'dart:io';

import 'package:flutter/material.dart';

import 'package:challenge/widgets/app_card.dart';
import 'package:challenge/core/utils/date_format.dart';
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
          // Severity + status pills, date on the right.
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _SeverityPill(severity: finding.severity),
                    _StatusPill(status: finding.status),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                AppDateFormat.dayTime(finding.createdAt),
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['RobotoMono', 'Courier'],
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          if (showPartName) ...[
            const SizedBox(height: 10),
            Text(
              finding.partName,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ],
          SizedBox(height: showPartName ? 4 : 10),
          Text(
            finding.description,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: scheme.onSurfaceVariant,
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
          const SizedBox(height: 12),
          Divider(height: 1, color: scheme.outline.withValues(alpha: 0.6)),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.person_outline_rounded,
                size: 15,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  finding.inspectorName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              if (onToggleStatus != null) ...[
                const SizedBox(width: 8),
                SizedBox(
                  height: 44,
                  child: OutlinedButton.icon(
                    key: Key('toggle_finding_${finding.id}'),
                    onPressed: toggling ? null : onToggleStatus,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: finding.isOpen
                          ? FindingStatus.resolved.color
                          : scheme.primary,
                      backgroundColor: finding.isOpen
                          ? FindingStatus.resolved.color.withValues(alpha: 0.06)
                          : null,
                      side: BorderSide(
                        color: finding.isOpen
                            ? FindingStatus.resolved.color.withValues(alpha: 0.7)
                            : scheme.outline,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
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
                            size: 18,
                          ),
                    label: Text(finding.isOpen ? 'Resolve' : 'Reopen'),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// Severity pill: tinted for Low / Medium / High, solid red for Critical.
class _SeverityPill extends StatelessWidget {
  const _SeverityPill({required this.severity});

  final FindingSeverity severity;

  @override
  Widget build(BuildContext context) {
    final bool solid = severity == FindingSeverity.critical;
    final Color c = severity.color;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: solid
            ? c
            : Color.alphaBlend(
                c.withValues(alpha: isDark ? 0.22 : 0.14),
                isDark ? const Color(0xFFFFF7E6) : Colors.white,
              ),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.withValues(alpha: solid ? 1 : 0.7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(severity.icon, size: 13, color: solid ? Colors.white : c),
          const SizedBox(width: 4),
          Text(
            severity.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: solid ? Colors.white : Color.lerp(c, Colors.black, 0.25),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status pill: outlined, red flag "Open" / green "Closed".
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final FindingStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: status.color.withValues(alpha: 0.8)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 13, color: scheme.onSurface),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
