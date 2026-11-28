import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:challenge/widgets/state_views.dart';

import '../bloc/history_cubit.dart';
import '../bloc/history_state.dart';
import 'widgets/history_tile.dart';

/// Inspection history tab (Requirement 9): displays saved inspections
/// from local SQLite newest-first, with loading, empty, error, and
/// pull-to-refresh states.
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

class _HistoryView extends StatelessWidget {
  const _HistoryView();

  @override
  Widget build(BuildContext context) {
    final HistoryCubit cubit = context.read<HistoryCubit>();

    return Scaffold(
      appBar: AppBar(title: const Text('History')),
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
            HistoryStatus.loaded => RefreshIndicator(
                onRefresh: cubit.refresh,
                child: ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                  itemCount: state.records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) =>
                      HistoryTile(record: state.records[index]),
                ),
              ),
          };
        },
      ),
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
