import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../widgets/app_card.dart';
import '../../../../core/services/photo_service.dart';
import '../../../../core/utils/appColor/appColor.dart';

/// "Evidence Photo": thumbnail + Take photo / Choose from gallery.
class EvidencePhotoCard extends StatelessWidget {
  const EvidencePhotoCard({
    super.key,
    required this.photoPath,
    required this.busy,
    required this.onPick,
    required this.onRemove,
  });

  final String? photoPath;
  final bool busy;
  final ValueChanged<PhotoSource> onPick;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'Evidence Photo',
                style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
              ),
              const Spacer(),
              Text(
                photoPath == null ? 'Optional' : '1 attached',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Thumbnail(path: photoPath, busy: busy, onRemove: onRemove),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 44,
                      child: FilledButton.tonalIcon(
                        key: const Key('take_photo_button'),
                        onPressed: busy ? null : () => onPick(PhotoSource.camera),
                        style: FilledButton.styleFrom(
                          backgroundColor: isDark
                              ? AppColors.marinePrimary
                              : AppColors.roleChipLight,
                          foregroundColor:
                              isDark ? Colors.white : AppColors.marinePrimary,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6)),
                        ),
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: const Text('Take photo'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        key: const Key('gallery_button'),
                        onPressed: busy ? null : () => onPick(PhotoSource.gallery),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.onSurface,
                          side: BorderSide(color: scheme.outline),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(6)),
                        ),
                        icon: const Icon(Icons.photo_library_outlined, size: 18),
                        label: const Text('Choose from gallery'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.path, required this.busy, required this.onRemove});

  final String? path;
  final bool busy;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    const double size = 96;

    Widget content;
    if (busy) {
      content = const Center(child: CircularProgressIndicator(strokeWidth: 2));
    } else if (path != null) {
      content = Image.file(
        File(path!),
        fit: BoxFit.cover,
        cacheWidth: 300, // decode small: saves memory on low-end phones
        errorBuilder: (_, _, _) =>
            Icon(Icons.broken_image_outlined, color: scheme.onSurfaceVariant),
      );
    } else {
      content = Icon(Icons.add_a_photo_outlined, color: scheme.onSurfaceVariant);
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none, // let the remove button overhang the corner
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: ColoredBox(
                color: scheme.outline.withValues(alpha: 0.3),
                child: content,
              ),
            ),
          ),
          if (path != null && !busy)
            Positioned(
              top: -6,
              right: -6,
              child: IconButton(
                tooltip: 'Remove photo',
                onPressed: onRemove,
                icon: const CircleAvatar(
                  radius: 11,
                  backgroundColor: Colors.black54,
                  child: Icon(Icons.close_rounded, size: 14, color: Colors.white),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
