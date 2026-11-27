import 'package:flutter/material.dart';

/// Placeholder - inspection history is built with the Part record module.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.history_rounded, size: 56, color: scheme.primary),
            const SizedBox(height: 12),
            const Text('Inspection history - coming soon'),
          ],
        ),
      ),
    );
  }
}
