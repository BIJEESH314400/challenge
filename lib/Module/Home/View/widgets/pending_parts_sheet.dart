import 'package:flutter/material.dart';

import '../../../../core/model/inspection_status.dart';
import '../../../../core/network/results.dart';
import '../../../../core/utils/date_format.dart';
import '../../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../../../widgets/state_views.dart';
import '../../../PartRecord/Repository/inspection_repository.dart';
import '../../../PartRecord/model/inspection_record_model.dart';

/// "Pending" on Home: parts whose latest inspection is Fail or Needs
/// Attention (same rule as the Home count). Returns true when the user
/// taps "View in History".
class PendingPartsSheet extends StatefulWidget {
  const PendingPartsSheet({super.key, this.repository});

  final InspectionRepository? repository;

  static Future<bool?> show(BuildContext context) {
    return showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => const PendingPartsSheet(),
    );
  }

  @override
  State<PendingPartsSheet> createState() => _PendingPartsSheetState();
}

class _PendingPartsSheetState extends State<PendingPartsSheet> {
  late Future<List<InspectionRecord>> _future = _load();

  Future<List<InspectionRecord>> _load() async {
    final InspectionRepository? repo = widget.repository ??
        (getIt.isRegistered<InspectionRepository>()
            ? getIt<InspectionRepository>()
            : null);
    if (repo == null) return const <InspectionRecord>[];
    final APIResult<List<InspectionRecord>> result = await repo.history();
    final List<InspectionRecord> records = switch (result) {
      Success<List<InspectionRecord>>(:final model) => model,
      Failure<List<InspectionRecord>>() => throw Exception('load failed'),
    };
    final Map<String, InspectionRecord> latest = <String, InspectionRecord>{};
    for (final InspectionRecord r in records) {
      final InspectionRecord? seen = latest[r.partId];
      if (seen == null || r.createdAt.isAfter(seen.createdAt)) {
        latest[r.partId] = r;
      }
    }
    return latest.values
        .where((r) => r.status != InspectionStatus.pass)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: FutureBuilder<List<InspectionRecord>>(
        future: _future,
        builder: (context, snapshot) {
          final List<Widget> body;
          if (snapshot.connectionState != ConnectionState.done) {
            body = const [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ];
          } else if (snapshot.hasError) {
            body = [
              ErrorStateView(
                message: "Couldn't load the pending parts.",
                onRetry: () => setState(() => _future = _load()),
              ),
            ];
          } else if (snapshot.data!.isEmpty) {
            body = const [
              EmptyStateView(
                icon: Icons.task_alt_rounded,
                title: 'Nothing pending',
                message: 'Every inspected part passed its latest inspection.',
              ),
            ];
          } else {
            body = [
              for (final InspectionRecord r in snapshot.data!)
                _PendingTile(record: r),
            ];
          }

          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              16 + MediaQuery.viewPaddingOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pending parts',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Latest inspection was Fail or Needs Attention. '
                  'Re-inspect these parts.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(shrinkWrap: true, children: body),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    key: const Key('pending_view_history_button'),
                    onPressed: () => Navigator.of(context).pop(true),
                    style: OutlinedButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text('View in History'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _PendingTile extends StatelessWidget {
  const _PendingTile({required this.record});

  final InspectionRecord record;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final InspectionStatus status = record.status;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          Icon(status.icon, color: status.color, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.partName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${status.label} • ${record.partAssembly}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: status.color),
                ),
                const SizedBox(height: 2),
                Text(
                  '${record.inspectorName} • ${AppDateFormat.dayTime(record.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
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
}
