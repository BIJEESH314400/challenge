import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../Widgets/state_views.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../View/widgets/finding_tile.dart';
import '../bloc/findings_cubit.dart';
import '../bloc/findings_state.dart';
import '../model/finding_record.dart';

/// Supervisor-facing inbox of all findings with filters and resolve/reopen.
class FindingsReviewScreen extends StatelessWidget {
  const FindingsReviewScreen({super.key, this.cubit});

  final FindingsCubit? cubit;

  @override
  Widget build(BuildContext context) {
    if (cubit != null) {
      return BlocProvider.value(
        value: cubit!,
        child: const _FindingsReviewView(),
      );
    }
    final FindingsCubit? existing = _tryRead(context);
    if (existing != null) {
      return const _FindingsReviewView();
    }
    return BlocProvider<FindingsCubit>(
      create: (_) => FindingsCubit()..load(),
      child: const _FindingsReviewView(),
    );
  }

  FindingsCubit? _tryRead(BuildContext context) {
    try {
      return BlocProvider.of<FindingsCubit>(context);
    } on Object {
      return null;
    }
  }
}

class _FindingsReviewView extends StatelessWidget {
  const _FindingsReviewView();

  @override
  Widget build(BuildContext context) {
    final FindingsCubit cubit = context.read<FindingsCubit>();
    return Scaffold(
      appBar: AppBar(title: const Text('Findings Review')),
      body: BlocConsumer<FindingsCubit, FindingsState>(
        listenWhen: (p, c) =>
            c.errorMessage != null && c.errorMessage != p.errorMessage,
        listener: (context, state) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                action: SnackBarAction(label: 'Retry', onPressed: cubit.refresh),
              ),
            );
          cubit..clearError();
        },
        builder: (context, state) {
          if (state.status == FindingsStatus.loading ||
              state.status == FindingsStatus.initial) {
            return const _Loading();
          }
          if (state.status == FindingsStatus.error && state.findings.isEmpty) {
            return ErrorStateView(
              message: state.errorMessage ?? "Couldn't load findings.",
              onRetry: cubit.load,
            );
          }
          final List<FindingRecord> items = state.filtered;
          return RefreshIndicator(
            onRefresh: cubit.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                _Summary(state: state),
                const SizedBox(height: 12),
                _FilterRow(state: state, cubit: cubit),
                const SizedBox(height: 12),
                if (items.isEmpty)
                  const EmptyStateView(
                    icon: Icons.fact_check_outlined,
                    title: 'No findings match',
                    message: 'Adjust the filters or report a new finding.',
                  )
                else
                  for (final FindingRecord f in items) ...[
                    FindingTile(
                      finding: f,
                      showPartName: true,
                      toggling: state.toggling.contains(f.id),
                      onToggleStatus: () => cubit.toggle(f.id),
                    ),
                    const SizedBox(height: 10),
                  ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.state});
  final FindingsState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: _Stat(label: 'Open', value: state.openCount),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Stat(label: 'Critical open', value: state.criticalOpenCount),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Stat(label: 'Total', value: state.findings.length),
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final int value;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          const SizedBox(height: 4),
          Text('$value', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.state, required this.cubit});
  final FindingsState state;
  final FindingsCubit cubit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: state.statusFilter == null,
              onSelected: (_) => cubit.setStatusFilter(null),
            ),
            ChoiceChip(
              label: const Text('Open'),
              selected: state.statusFilter == FindingStatus.open,
              onSelected: (_) => cubit.setStatusFilter(FindingStatus.open),
            ),
            ChoiceChip(
              label: const Text('Resolved'),
              selected: state.statusFilter == FindingStatus.resolved,
              onSelected: (_) => cubit.setStatusFilter(FindingStatus.resolved),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All severities'),
              selected: state.severityFilter == null,
              onSelected: (_) => cubit.setSeverityFilter(null),
            ),
            for (final FindingSeverity s in FindingSeverity.values)
              ChoiceChip(
                label: Text(s.label),
                selected: state.severityFilter == s,
                onSelected: (_) => cubit.setSeverityFilter(s),
              ),
          ],
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const Center(child: CircularProgressIndicator());
  }
}
