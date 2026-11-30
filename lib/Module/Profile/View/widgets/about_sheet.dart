import 'package:flutter/material.dart';

import '../../../../core/config/config.dart';
import '../../../../widgets/marine_inspect_logo.dart';
import '../LicensesScreen.dart';

/// "About" bottom sheet: logo, name, version, app details and a link to the
/// open-source licenses page.
class AboutSheet extends StatelessWidget {
  const AboutSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const AboutSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      // Bottom: clear of Android's navigation bar.
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The real app icon (same as on the phone's home screen).
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.asset(
                'assets/branding/app_icon.png',
                width: 72,
                height: 72,
                fit: BoxFit.cover,
                filterQuality: FilterQuality.medium,
                errorBuilder: (_, _, _) =>
                    const MarineInspectLogo(size: 72, borderRadius: 18),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            Config.appName,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Vessel Digital Twin',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                Config.appVersion,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontFamilyFallback: const ['RobotoMono', 'Courier'],
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(
              color: scheme.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outline),
            ),
            child: Column(
              children: [
                _InfoRow(
                  icon: Icons.directions_boat_outlined,
                  label: 'Vessel',
                  value: Config.vesselName,
                ),
                Divider(height: 1, color: scheme.outline),
                const _InfoRow(
                  icon: Icons.view_in_ar_outlined,
                  label: 'Purpose',
                  value: Config.appSubtitle,
                ),
                Divider(height: 1, color: scheme.outline),
                const _InfoRow(
                  icon: Icons.code_rounded,
                  label: 'Built with',
                  value: 'Flutter • three.js',
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              key: const Key('open_licenses_button'),
              onPressed: () {
                final NavigatorState nav = Navigator.of(context);
                nav.pop();
                nav.push(
                  MaterialPageRoute<void>(builder: (_) => const LicensesScreen()),
                );
              },
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.description_outlined, size: 18),
              label: const Text('Open-source licenses'),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '© 2026 ${Config.appName}',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 19, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Text(
            label,
            style: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
