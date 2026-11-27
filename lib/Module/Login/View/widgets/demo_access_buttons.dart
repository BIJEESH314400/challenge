import 'package:flutter/material.dart';

/// "Quick Demo Access" divider + Inspector / Supervisor buttons.
class DemoAccessButtons extends StatelessWidget {
  const DemoAccessButtons({
    super.key,
    required this.onInspector,
    required this.onSupervisor,
    this.enabled = true,
  });

  final VoidCallback onInspector;
  final VoidCallback onSupervisor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: Divider(color: scheme.outline)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Quick Demo Access',
                style: TextStyle(
                  fontSize: 12,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Expanded(child: Divider(color: scheme.outline)),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _DemoButton(
                key: const Key('inspector_demo_button'),
                icon: Icons.badge_outlined,
                label: 'Inspector Demo',
                onPressed: enabled ? onInspector : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DemoButton(
                key: const Key('supervisor_demo_button'),
                icon: Icons.supervisor_account_outlined,
                label: 'Supervisor Demo',
                onPressed: enabled ? onSupervisor : null,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _DemoButton extends StatelessWidget {
  const _DemoButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48), // 48 dp touch target
        foregroundColor: scheme.primary,
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label, overflow: TextOverflow.ellipsis),
    );
  }
}
