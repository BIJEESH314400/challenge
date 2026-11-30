import 'package:flutter/material.dart';

import '../../../../core/config/config.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../model/part_catalog.dart';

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

  /// Muted steel-blue for the monospace status line.
  static const Color _subtitleColor = Color(0xFF7F9DB5);

  String get _title => title ?? Config.vesselName;

  String get _emptyHint => emptyHint ?? 'Tap a part to inspect it';

  String get _subtitle {
    final PartInfo? part = selected;
    if (part != null) {
      if (openFindingsCount > 0) {
        final String noun = openFindingsCount == 1 ? 'Finding' : 'Findings';
        return '$openFindingsCount Open $noun • ${part.name} Selected';
      }
      return '${part.name} Selected';
    }
    if (totalOpenFindings > 0) {
      final String noun = totalOpenFindings == 1 ? 'Finding' : 'Findings';
      return '$totalOpenFindings Open $noun • Tap a part to inspect';
    }
    return _emptyHint;
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          // Tap the card to reopen the selected part's info sheet.
          child: Semantics(
            button: onOpenDetails != null,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onOpenDetails,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: AppColors.darkSurface.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.darkBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontFamilyFallback: ['RobotoMono', 'Courier'],
                        fontSize: 11.5,
                        letterSpacing: 0.2,
                        color: _subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 14),
        // Round mic button.
        SizedBox(
          width: 56,
          height: 56,
          child: FloatingActionButton(
            heroTag: 'inspector_mic',
            tooltip: 'Voice commands',
            shape: const CircleBorder(),
            elevation: 2,
            backgroundColor: AppColors.cyanAccent,
            foregroundColor: AppColors.darkBackground,
            onPressed: onMic,
            child: const Icon(Icons.mic_rounded, size: 26),
          ),
        ),
      ],
    );
  }
}
