import 'package:flutter/material.dart';

import '../../../../core/config/config.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../model/part_catalog.dart';
import 'part_category_icon.dart';

/// Bottom of the 3D view: vessel / selection card + mic button.
class InspectorBottomBar extends StatelessWidget {
  const InspectorBottomBar({
    super.key,
    required this.selected,
    required this.onClearSelection,
    required this.onMic,
    this.title,
    this.emptyHint,
    this.onOpenDetails,
    this.openFindingsCount = 0,
    this.totalOpenFindings = 0,
  });

  final PartInfo? selected;
  final VoidCallback onClearSelection;
  final VoidCallback onMic;

  /// Vessel / scene title shown at the top of the card.
  final String? title;

  /// Subtitle when no part is selected.
  final String? emptyHint;

  /// Tap on the card when a part is selected: reopen its info sheet.
  final VoidCallback? onOpenDetails;

  /// Open findings on [selected].
  final int openFindingsCount;

  /// Open findings across all parts when no part is selected.
  final int totalOpenFindings;

  String get _title => title ?? Config.vesselName;

  String get _emptyHint => emptyHint ?? 'Tap a part to inspect it';

  String get _subtitle {
    final PartInfo? part = selected;
    if (part != null) {
      if (openFindingsCount > 0) {
        final String noun = openFindingsCount == 1 ? 'Finding' : 'Findings';
        return '$openFindingsCount Open $noun • ${part.name} selected';
      }
      return '${part.name} selected';
    }
    if (totalOpenFindings > 0) {
      final String noun = totalOpenFindings == 1 ? 'Finding' : 'Findings';
      return '$totalOpenFindings Open $noun • Tap a part to inspect';
    }
    return _emptyHint;
  }

  @override
  Widget build(BuildContext context) {
    final PartInfo? part = selected;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          // Tap the card to reopen the selected part's info sheet.
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenDetails,
            child: AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.bottomCenter,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
              decoration: BoxDecoration(
                color: AppColors.darkSurface.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: part != null ? AppColors.cyanBright : AppColors.darkBorder,
                ),
              ),
              child: Row(
                children: [
                  if (part != null) ...[
                    Icon(partCategoryIcon(part.category),
                        color: AppColors.cyanBright, size: 22),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _subtitle,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11.5,
                            color: AppColors.cyanBright,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (part != null)
                    const Icon(Icons.expand_less_rounded,
                        color: AppColors.cyanBright, semanticLabel: 'Details'),
                  if (part != null)
                    IconButton(
                      tooltip: 'Clear selection',
                      onPressed: onClearSelection,
                      icon: const Icon(Icons.close_rounded,
                          color: AppColors.darkTextMuted),
                    ),
                ],
              ),
            ),
          ),
          ),
        ),
        const SizedBox(width: 12),
        FloatingActionButton(
          heroTag: 'inspector_mic',
          tooltip: 'Voice commands',
          backgroundColor: AppColors.cyanBright,
          foregroundColor: AppColors.darkBackground,
          onPressed: onMic,
          child: const Icon(Icons.mic_rounded),
        ),
      ],
    );
  }
}
