import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/config.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../widgets/state_views.dart';
import '../View/widgets/finding_tile.dart';
import '../bloc/findings_cubit.dart';
import '../bloc/findings_state.dart';
import '../model/finding_record.dart';

/// Supervisor-facing inbox of all findings with filters and resolve/reopen.
class FindingsReviewScreen extends StatelessWidget {
  const FindingsReviewScreen({
    super.key,
    this.cubit,
    this.title = 'Findings Review',
  });

  final FindingsCubit? cubit;

  /// App bar title ("Open Findings" when opened from the Home stats).
  final String title;

  @override
  Widget build(BuildContext context) {
    if (cubit != null) {
      return BlocProvider.value(
        value: cubit!,
        child: _FindingsReviewView(title: title),
      );
    }
    final FindingsCubit? existing = _tryRead(context);
    if (existing != null) {
      return _FindingsReviewView(title: title);
    }
    return BlocProvider<FindingsCubit>(
      create: (_) => FindingsCubit()..load(),
      child: _FindingsReviewView(title: title),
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
  const _FindingsReviewView({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final FindingsCubit cubit = context.read<FindingsCubit>();
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: _VersionPill(),
          ),
        ],
      ),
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
                const SizedBox(height: 14),
                _FilterRow(state: state, cubit: cubit),
                const SizedBox(height: 14),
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

/// Small "v1.0.0" pill in the app bar.
class _VersionPill extends StatelessWidget {
  const _VersionPill();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.outline.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        Config.appVersion,
        style: TextStyle(
          fontFamily: 'monospace',
          fontFamilyFallback: const ['RobotoMono', 'Courier'],
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// One card: Open | Critical | Total.
class _Summary extends StatelessWidget {
  const _Summary({required this.state});
  final FindingsState state;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    Widget divider() => Container(width: 1, height: 36, color: scheme.outline);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          Expanded(child: _Stat(label: 'Open', value: state.openCount)),
          divider(),
          Expanded(
            child: _Stat(
              label: 'Critical',
              value: state.criticalOpenCount,
              valueColor:
                  isDark ? AppColors.cyanBright : AppColors.marinePrimary,
            ),
          ),
          divider(),
          Expanded(child: _Stat(label: 'Total', value: state.findings.length)),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.valueColor});
  final String label;
  final int value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            '$value',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: valueColor ?? scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

/// Status segmented switch (All / Open / Closed, with counts) and the
/// severity pills.
class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.state, required this.cubit});
  final FindingsState state;
  final FindingsCubit cubit;

  @override
  Widget build(BuildContext context) {
    final int total = state.findings.length;
    final int open = state.openCount;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Segmented(
          segments: [
            ('All ($total)', state.statusFilter == null,
                () => cubit.setStatusFilter(null)),
            ('Open ($open)', state.statusFilter == FindingStatus.open,
                () => cubit.setStatusFilter(FindingStatus.open)),
            ('Closed (${total - open})',
                state.statusFilter == FindingStatus.resolved,
                () => cubit.setStatusFilter(FindingStatus.resolved)),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterPill(
                label: 'All severities',
                selected: state.severityFilter == null,
                onTap: () => cubit.setSeverityFilter(null),
              ),
              for (final FindingSeverity s in FindingSeverity.values) ...[
                const SizedBox(width: 8),
                _FilterPill(
                  label: s.label,
                  selected: state.severityFilter == s,
                  onTap: () => cubit.setSeverityFilter(s),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.segments});

  final List<(String, bool, VoidCallback)> segments;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color selBg = isDark ? AppColors.cyanBright : AppColors.marinePrimary;
    final Color selFg = isDark ? AppColors.darkBackground : Colors.white;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: scheme.outline),
      ),
      child: Row(
        children: [
          for (final (String label, bool selected, VoidCallback onTap)
              in segments)
            Expanded(
              child: Semantics(
                button: true,
                selected: selected,
                child: Material(
                  color: selected ? selBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    onTap: onTap,
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (selected) ...[
                            Icon(Icons.check_rounded, size: 16, color: selFg),
                            const SizedBox(width: 4),
                          ],
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: selected ? selFg : scheme.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Rounded severity filter pill (40 dp visible, 48 dp touch area).
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color selBg =
        isDark ? const Color(0xFF0E4A6A) : AppColors.marinePrimary;
    final Color selBorder = isDark ? AppColors.cyanBright : AppColors.marinePrimary;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: ShapeDecoration(
              color: selected ? selBg : scheme.surface,
              shape: StadiumBorder(
                side: BorderSide(color: selected ? selBorder : scheme.outline),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : scheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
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
