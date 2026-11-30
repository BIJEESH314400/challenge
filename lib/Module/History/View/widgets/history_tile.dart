import 'dart:io';

import 'package:flutter/material.dart';

import 'package:challenge/widgets/app_card.dart';

import '../../../../core/model/inspection_status.dart';
import '../../../../core/utils/appColor/appColor.dart';
import '../../../../core/utils/date_format.dart';
import '../../../PartRecord/model/inspection_record_model.dart';
import '../../../ShipInspector/View/widgets/part_category_icon.dart';

/// Card for one saved [InspectionRecord] in the History list:
/// photo (or part icon), part name + status icon, note, inspector and time.
/// Tapping opens a read-only detail sheet with the full note, photo and
/// checklist.
class HistoryTile extends StatelessWidget {
  const HistoryTile({super.key, required this.record});

  final InspectionRecord record;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String trimmedNote = record.note.trim();
    final String? trimmedPhotoPath = record.photoPath?.trim();
    final bool hasPhoto =
        trimmedPhotoPath != null && trimmedPhotoPath.isNotEmpty;

    return AppCard(
      onTap: () => _showDetailSheet(context),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hasPhoto)
            _PhotoThumbnail(path: trimmedPhotoPath)
          else
            _ThumbnailPlaceholder(category: record.partCategory),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        record.partName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StatusIcon(status: record.status),
                  ],
                ),
                if (trimmedNote.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    trimmedNote,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 5),
                Text(
                  '${record.inspectorName} • ${AppDateFormat.time(record.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontFamilyFallback: const ['RobotoMono', 'Courier'],
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showDetailSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _HistoryDetailSheet(record: record),
    );
  }
}

/// Status as a coloured icon (label for screen readers).
class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});

  final InspectionStatus status;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: status.label,
      child: Icon(
        status.icon,
        key: Key('history_status_${status.name}'),
        size: 20,
        color: status.color,
      ),
    );
  }
}

/// Shown instead of a photo: the part's category icon.
class _ThumbnailPlaceholder extends StatelessWidget {
  const _ThumbnailPlaceholder({required this.category});

  final String category;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: scheme.outline.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        partCategoryIcon(category),
        size: 24,
        color: scheme.onSurfaceVariant,
      ),
    );
  }
}

class _TileHeader extends StatelessWidget {
  const _TileHeader({
    required this.record,
    this.titleFontSize = 15,
    this.subtitleFontSize = 12.5,
    this.singleLine = true,
  });

  final InspectionRecord record;
  final double titleFontSize;
  final double subtitleFontSize;
  final bool singleLine;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final double textScale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.5);
    final Widget titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          record.partName,
          maxLines: singleLine ? 1 : null,
          overflow: singleLine ? TextOverflow.ellipsis : null,
          style: TextStyle(
            fontSize: titleFontSize,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          '${record.partAssembly} • ${record.partCategory}',
          maxLines: singleLine ? 1 : null,
          overflow: singleLine ? TextOverflow.ellipsis : null,
          style: TextStyle(
            fontSize: subtitleFontSize,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool stackHeader = constraints.maxWidth < 270 * textScale;
        if (stackHeader) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              titleBlock,
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                child: _StatusChip(status: record.status),
              ),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: titleBlock),
            const SizedBox(width: 8),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: constraints.maxWidth * 0.72,
              ),
              child: _StatusChip(status: record.status),
            ),
          ],
        );
      },
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final InspectionStatus status;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: status.color),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: status.color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              status.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? status.color : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PhotoThumbnail extends StatelessWidget {
  const _PhotoThumbnail({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 52,
        height: 52,
        color: scheme.outline.withValues(alpha: 0.25),
        child: Image.file(
          File(path),
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          cacheWidth: 300,
          errorBuilder: (_, _, _) => Icon(
            Icons.broken_image_outlined,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _HistoryDetailSheet extends StatelessWidget {
  const _HistoryDetailSheet({required this.record});

  final InspectionRecord record;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final String trimmedNote = record.note.trim();
    final String? trimmedPhotoPath = record.photoPath?.trim();
    final bool hasPhoto =
        trimmedPhotoPath != null && trimmedPhotoPath.isNotEmpty;

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _TileHeader(
                record: record,
                titleFontSize: 20,
                subtitleFontSize: 13,
                singleLine: false,
              ),
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: scheme.outline.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.badge_outlined,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${record.inspectorName} • ${AppDateFormat.dateTime(record.createdAt)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (trimmedNote.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Inspection Note',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  trimmedNote,
                  style: TextStyle(fontSize: 14, color: scheme.onSurface),
                ),
              ],
              if (hasPhoto) ...[
                const SizedBox(height: 16),
                Text(
                  'Evidence Photo',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    height: 200,
                    color: scheme.outline.withValues(alpha: 0.25),
                    child: Image.file(
                      File(trimmedPhotoPath),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.broken_image_outlined,
                              size: 36,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Photo unavailable',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
              if (record.checklist.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Checklist (${record.checkedCount}/${record.checklist.length})',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                for (final MapEntry<String, bool> entry
                    in record.checklist.entries) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          entry.value
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: entry.value
                              ? AppColors.pass
                              : scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.key,
                            style: TextStyle(
                              fontSize: 13.5,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
