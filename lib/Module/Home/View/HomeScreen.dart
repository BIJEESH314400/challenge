import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../widgets/state_views.dart';
import '../../../core/commonApiBloc/commonStateBloc.dart';
import '../../Findings/View/FindingsReviewScreen.dart';
import '../../Findings/bloc/findings_cubit.dart';
import '../../Findings/model/finding_record.dart';
import '../../MainShell/bloc/main_shell_cubit.dart';
import '../bloc/home_cubit.dart';
import '../model/dashboard_model.dart';
import 'widgets/home_header.dart';
import 'widgets/pending_parts_sheet.dart';
import 'widgets/recent_inspection_tile.dart';
import 'widgets/stats_row.dart';
import 'widgets/vessel_card.dart';

/// Home tab: header, vessel card, stats, recent inspections.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, this.cubit});

  /// Optional injected cubit (tests). Normally created here.
  final HomeCubit? cubit;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<HomeCubit>(
      create: (_) => (cubit ?? HomeCubit())..loadDashboard(),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  void _openInspector(BuildContext context) {
    context.read<MainShellCubit>().select(MainTab.inspector);
  }

  @override
  Widget build(BuildContext context) {
    final HomeCubit cubit = context.read<HomeCubit>();

    return BlocListener<MainShellCubit, MainTab>(
      listenWhen: (p, c) => p != c && c == MainTab.home,
      listener: (context, _) => cubit.refresh(),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: HomeHeader(user: cubit.user),
              ),
              Divider(height: 1, color: Theme.of(context).colorScheme.outline),
              Expanded(
                child: BlocBuilder<HomeCubit, APIState>(
                  builder: (context, state) {
                    return switch (state) {
                      ApiSuccess<DashboardModel>(:final data) => RefreshIndicator(
                          onRefresh: cubit.refresh,
                          child: _DashboardContent(
                            dashboard: data,
                            onOpenInspector: () => _openInspector(context),
                          ),
                        ),
                      ApiFailure(:final error) => ErrorStateView(
                          message: error,
                          onRetry: cubit.loadDashboard,
                        ),
                      _ => const _HomeLoading(),
                    };
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent({
    required this.dashboard,
    required this.onOpenInspector,
  });

  final DashboardModel dashboard;
  final VoidCallback onOpenInspector;

  /// "Open findings": every open finding, with resolve / reopen. Home's
  /// numbers are refreshed on return (a finding may have been resolved).
  static Future<void> _openFindings(BuildContext context) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider<FindingsCubit>(
          create: (_) => FindingsCubit()
            ..setStatusFilter(FindingStatus.open)
            ..load(),
          child: const FindingsReviewScreen(title: 'Open Findings'),
        ),
      ),
    );
    if (context.mounted) context.read<HomeCubit>().refresh();
  }

  /// "Pending": parts whose latest inspection is Fail / Needs Attention.
  static Future<void> _openPending(BuildContext context) async {
    final bool? toHistory = await PendingPartsSheet.show(context);
    if (toHistory == true && context.mounted) {
      context.read<MainShellCubit>().select(MainTab.history);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final List<RecentInspection> recent = dashboard.recentInspections;

    return ListView(
      // always scrollable so pull-to-refresh works even with little content
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        VesselCard(vessel: dashboard.vessel, onOpen: onOpenInspector),
        const SizedBox(height: 12),
        StatsRow(
          stats: dashboard.stats,
          onPartsInspected: () =>
              context.read<MainShellCubit>().select(MainTab.history),
          onOpenFindings: () => _openFindings(context),
          onPending: () => _openPending(context),
        ),
        const SizedBox(height: 24),
        Text(
          'Recent inspections',
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 12),
        if (recent.isEmpty)
          const EmptyStateView(
            icon: Icons.fact_check_outlined,
            title: 'No inspections yet',
            message: 'Open the 3D Inspector and tap a part to start.',
          )
        else
          for (final RecentInspection item in recent) ...[
            RecentInspectionTile(
              inspection: item,
              // Opens the part record once that module exists.
              onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('${item.partName}: ${item.status.label}')),
              ),
            ),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

/// Skeleton shaped like the real content (feels faster than a spinner).
class _HomeLoading extends StatelessWidget {
  const _HomeLoading();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading dashboard',
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: const [
          SkeletonBox(height: 150),
          SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: SkeletonBox(height: 76)),
              SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 76)),
              SizedBox(width: 10),
              Expanded(child: SkeletonBox(height: 76)),
            ],
          ),
          SizedBox(height: 28),
          SkeletonBox(height: 18, width: 160),
          SizedBox(height: 12),
          SkeletonBox(height: 60),
          SizedBox(height: 10),
          SkeletonBox(height: 60),
          SizedBox(height: 10),
          SkeletonBox(height: 60),
        ],
      ),
    );
  }
}
