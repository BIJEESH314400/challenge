import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:challenge/widgets/state_views.dart';

import '../../../core/config/config.dart';
import '../../../core/model/inspection_status.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../core/utils/date_format.dart';
import '../../PartRecord/model/inspection_record_model.dart';
import '../bloc/history_cubit.dart';
import '../bloc/history_state.dart';
import 'widgets/history_tile.dart';

/// Inspection history tab (Requirement 9): saved inspections from local
/// SQLite, newest first and grouped by day, with search, status filters,
/// loading / empty / error states and pull-to-refresh.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, this.cubit});

  /// Optional injected cubit (e.g. widget tests). Not closed by this widget.
  final HistoryCubit? cubit;

  HistoryCubit? _maybeReadCubit(BuildContext context) {
    try {
      return BlocProvider.of<HistoryCubit>(context);
    } on Object {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (cubit != null) {
      return BlocProvider<HistoryCubit>.value(
        value: cubit!,
        child: const _HistoryView(),
      );
    }
    if (_maybeReadCubit(context) != null) {
      return const _HistoryView();
    }
    return BlocProvider<HistoryCubit>(
      create: (_) => HistoryCubit()..load(),
      child: const _HistoryView(),
    );
  }
}

class _HistoryView extends StatefulWidget {
  const _HistoryView();

  @override
  State<_HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<_HistoryView> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  /// null = All.
  InspectionStatus? _filter;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(InspectionRecord r) {
    if (_filter != null && r.status != _filter) return false;
    final String q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return r.partName.toLowerCase().contains(q) ||
        r.note.toLowerCase().contains(q) ||
        r.inspectorName.toLowerCase().contains(q) ||
        r.partAssembly.toLowerCase().contains(q) ||
        r.partCategory.toLowerCase().contains(q);
  }

  void _clearFilters() {
    _search.clear();
    setState(() {
      _query = '';
      _filter = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final HistoryCubit cubit = context.read<HistoryCubit>();

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        toolbarHeight: 64,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Inspection History',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
            Text(
              '${Config.vesselName} • All Records',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w400,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: BlocConsumer<HistoryCubit, HistoryState>(
        listenWhen: (previous, current) =>
            current.status == HistoryStatus.loaded &&
            current.errorMessage != null &&
            current.errorMessage != previous.errorMessage,
        listener: (context, state) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(state.errorMessage!),
                action: SnackBarAction(
                  label: 'Retry',
                  onPressed: cubit.refresh,
                ),
              ),
            );
          cubit.clearError();
        },
        builder: (context, state) {
          return switch (state.status) {
            HistoryStatus.initial || HistoryStatus.loading =>
              const _HistoryLoading(),
            HistoryStatus.error => ErrorStateView(
                message:
                    state.errorMessage ?? "Couldn't load the inspection history.",
                onRetry: cubit.load,
              ),
            HistoryStatus.loaded when state.records.isEmpty => RefreshIndicator(
                onRefresh: cubit.refresh,
                child: LayoutBuilder(
                  builder: (context, constraints) => ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (constraints.maxHeight - 32)
                              .clamp(0.0, double.infinity),
                        ),
                        child: const Center(
                          child: EmptyStateView(
                            icon: Icons.history_rounded,
                            title: 'No inspections yet',
                            message:
                                'Open the 3D Inspector and save an inspection to see it here.',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            HistoryStatus.loaded => Column(
                children: [
                  _SearchAndFilters(
                    controller: _search,
                    filter: _filter,
                    onQuery: (q) => setState(() => _query = q),
                    onFilter: (f) => setState(() => _filter = f),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: cubit.refresh,
                      child: _GroupedList(
                        records: state.records.where(_matches).toList(),
                        onClearFilters: _clearFilters,
                      ),
                    ),
                  ),
                ],
              ),
          };
        },
      ),
    );
  }
}

/// Search field + All / Pass / Fail / Needs Attention filter pills.
class _SearchAndFilters extends StatelessWidget {
  const _SearchAndFilters({
    required this.controller,
    required this.filter,
    required this.onQuery,
    required this.onFilter,
  });

  final TextEditingController controller;
  final InspectionStatus? filter;
  final ValueChanged<String> onQuery;
  final ValueChanged<InspectionStatus?> onFilter;

  // Outline variants of the status icons, so the pills and the cards'
  // status icons stay distinct (cards use the filled rounded ones).
  static IconData _pillIcon(InspectionStatus s) => switch (s) {
        InspectionStatus.pass => Icons.check_circle,
        InspectionStatus.fail => Icons.cancel,
        InspectionStatus.needsAttention => Icons.warning,
      };

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const Key('history_search_field'),
            controller: controller,
            onChanged: onQuery,
            textInputAction: TextInputAction.search,
            style: const TextStyle(fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Search history...',
              hintStyle: TextStyle(fontSize: 13.5, color: scheme.onSurfaceVariant),
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: scheme.outline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: scheme.outline),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide(color: scheme.primary, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _FilterPill(
                  label: 'All',
                  selected: filter == null,
                  onTap: () => onFilter(null),
                ),
                for (final InspectionStatus s in InspectionStatus.values) ...[
                  const SizedBox(width: 8),
                  _FilterPill(
                    key: Key('history_filter_${s.name}'),
                    label: s.label,
                    icon: _pillIcon(s),
                    iconColor: s.color,
                    selected: filter == s,
                    onTap: () => onFilter(filter == s ? null : s),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Rounded filter pill: 40 dp visible, 48 dp touch area.
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.iconColor,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color selectedBg = isDark ? AppColors.cyanBright : AppColors.marinePrimary;
    final Color selectedFg = isDark ? AppColors.darkBackground : Colors.white;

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
              color: selected ? selectedBg : scheme.surface,
              shape: StadiumBorder(
                side: BorderSide(
                  color: selected ? selectedBg : scheme.outline,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 16, color: iconColor),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: selected ? selectedFg : scheme.onSurface,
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

/// Records grouped under "TODAY • 27 NOV 2026", "YESTERDAY • ...", dates.
class _GroupedList extends StatelessWidget {
  const _GroupedList({required this.records, required this.onClearFilters});

  /// Already filtered, newest first.
  final List<InspectionRecord> records;
  final VoidCallback onClearFilters;

  static String _dayLabel(DateTime d) {
    final DateTime now = DateTime.now();
    final DateTime today = DateTime(now.year, now.month, now.day);
    final DateTime day = DateTime(d.year, d.month, d.day);
    final int diff = today.difference(day).inDays;
    final String date = AppDateFormat.date(d).toUpperCase();
    if (diff == 0) return 'TODAY • $date';
    if (diff == 1) return 'YESTERDAY • $date';
    return date;
  }

  @override
  Widget build(BuildContext context) {
    if (records.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'No matching inspections',
            message: 'Try another search or filter.',
          ),
          Center(
            child: TextButton(
              onPressed: onClearFilters,
              child: const Text('Clear filters'),
            ),
          ),
        ],
      );
    }

    // Header strings and records, in display order.
    final List<Object> rows = <Object>[];
    String? lastHeader;
    for (final InspectionRecord r in records) {
      final String header = _dayLabel(r.createdAt);
      if (header != lastHeader) {
        rows.add(header);
        lastHeader = header;
      }
      rows.add(r);
    }

    final ColorScheme scheme = Theme.of(context).colorScheme;
    return ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: rows.length,
      itemBuilder: (context, index) {
        final Object row = rows[index];
        if (row is String) {
          return Padding(
            padding: EdgeInsets.fromLTRB(2, index == 0 ? 8 : 16, 0, 8),
            child: Text(
              row,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: scheme.onSurfaceVariant,
              ),
            ),
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: HistoryTile(record: row as InspectionRecord),
        );
      },
    );
  }
}

class _HistoryLoading extends StatelessWidget {
  const _HistoryLoading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading inspection history',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          SkeletonBox(height: 112),
          SizedBox(height: 12),
          SkeletonBox(height: 112),
          SizedBox(height: 12),
          SkeletonBox(height: 112),
        ],
      ),
    );
  }
}
