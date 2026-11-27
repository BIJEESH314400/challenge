import 'package:flutter/material.dart';

import '../../../../core/utils/appColor/appColor.dart';

/// Dark translucent pill/circle button drawn over the 3D view
/// ("Reset view", "Part list", back). The visible pill is 36 px high but the
/// touch area is 48 px (brief: 48 dp touch targets).
class InspectorOverlayButton extends StatelessWidget {
  const InspectorOverlayButton({
    super.key,
    required this.icon,
    this.label,
    required this.onPressed,
    this.tooltip,
  });

  final IconData icon;
  final String? label;
  final VoidCallback? onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null;
    final Widget pill = Container(
      height: 36,
      constraints: const BoxConstraints(minWidth: 36),
      padding: EdgeInsets.symmetric(horizontal: label == null ? 0 : 12),
      decoration: BoxDecoration(
        color: AppColors.darkBackground.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.darkBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon,
              size: 17,
              color: enabled ? AppColors.cyanBright : AppColors.darkTextMuted),
          if (label != null) ...[
            const SizedBox(width: 6),
            Text(
              label!,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: enabled ? Colors.white : AppColors.darkTextMuted,
              ),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label ?? tooltip,
      child: Tooltip(
        message: tooltip ?? label ?? '',
        child: InkWell(
          onTap: onPressed,
          customBorder: const StadiumBorder(),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
            // widthFactor/heightFactor 1: shrink-wrap the pill. A plain
            // Center expands to all available height, which pushed the top
            // bar into the middle of the screen.
            child: Center(widthFactor: 1, heightFactor: 1, child: pill),
          ),
        ),
      ),
    );
  }
}
