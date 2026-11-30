import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/model/user_model.dart';
import '../../../core/services/session_service.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../../widgets/exit_app_sheet.dart';
import '../../Findings/View/FindingsReviewScreen.dart';
import '../../Findings/bloc/findings_cubit.dart';
import '../../History/View/HistoryScreen.dart';
import '../../History/bloc/history_cubit.dart';
import '../../Home/View/HomeScreen.dart';
import '../../Profile/View/ProfileScreen.dart';
import '../../ShipInspector/View/ShipInspectorScreen.dart';
import '../bloc/main_shell_cubit.dart';

/// App frame after login: bottom NavigationBar + tabs.
class MainShellScreen extends StatelessWidget {
  const MainShellScreen({super.key});

  bool get _isSupervisor {
    if (!getIt.isRegistered<SessionService>()) return false;
    return getIt<SessionService>().currentUser?.role == UserRole.supervisor;
  }

  @override
  Widget build(BuildContext context) {
    final bool isSupervisor = _isSupervisor;
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => MainShellCubit()),
        BlocProvider(create: (_) => HistoryCubit()),
        if (isSupervisor) BlocProvider(create: (_) => FindingsCubit()..load()),
      ],
      child: BlocListener<MainShellCubit, MainTab>(
        listenWhen: (previous, current) =>
            previous != current &&
            (current == MainTab.history || current == MainTab.review),
        listener: (context, tab) {
          if (tab == MainTab.history) {
            context.read<HistoryCubit>().load();
          } else if (tab == MainTab.review && isSupervisor) {
            context.read<FindingsCubit>().load();
          }
        },
        child: _ShellView(isSupervisor: isSupervisor),
      ),
    );
  }
}

class _ShellView extends StatefulWidget {
  const _ShellView({required this.isSupervisor});

  final bool isSupervisor;

  @override
  State<_ShellView> createState() => _ShellViewState();
}

class _ShellViewState extends State<_ShellView> {
  /// Tabs are built the first time they are opened, then kept alive.
  final Set<MainTab> _opened = {MainTab.home};

  List<MainTab> get _tabs => <MainTab>[
        MainTab.home,
        MainTab.inspector,
        MainTab.history,
        if (widget.isSupervisor) MainTab.review,
        MainTab.profile,
      ];

  Widget _tab(MainTab tab) {
    if (!_opened.contains(tab)) return const SizedBox.shrink();
    return switch (tab) {
      MainTab.home => const HomeScreen(),
      MainTab.inspector => const ShipInspectorScreen(),
      MainTab.history => const HistoryScreen(),
      MainTab.review => const FindingsReviewScreen(),
      MainTab.profile => const ProfileScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MainShellCubit, MainTab>(
      builder: (context, tab) {
        final List<MainTab> tabs = _tabs;
        if (!tabs.contains(tab)) {
          // Fallback if a stale tab value is selected.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            context.read<MainShellCubit>().select(MainTab.home);
          });
        }
        final MainTab active = tabs.contains(tab) ? tab : MainTab.home;
        _opened.add(active);
        final bool fullScreen = active == MainTab.inspector;

        return PopScope(
          // Back: other tabs go to Home; on Home it asks before exiting.
          canPop: false,
          onPopInvokedWithResult: (didPop, _) async {
            if (didPop) return;
            if (active != MainTab.home) {
              context.read<MainShellCubit>().select(MainTab.home);
              return;
            }
            final bool? exit = await ExitAppSheet.show(context);
            if (exit == true) await SystemNavigator.pop();
          },
          child: Scaffold(
            body: IndexedStack(
              index: tabs.indexOf(active),
              children: [for (final MainTab t in tabs) _tab(t)],
            ),
            bottomNavigationBar: fullScreen
                ? null
                // Thin line separating the bar from the screen content.
                : DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
                    child: NavigationBar(
                    selectedIndex: tabs.indexOf(active),
                    onDestinationSelected: (i) =>
                        context.read<MainShellCubit>().select(tabs[i]),
                    destinations: [
                      const NavigationDestination(
                        icon: Icon(Icons.home_outlined),
                        selectedIcon: Icon(Icons.home_rounded),
                        label: 'Home',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.threed_rotation_outlined),
                        selectedIcon: Icon(Icons.threed_rotation),
                        label: 'Inspector',
                      ),
                      const NavigationDestination(
                        icon: Icon(Icons.history_outlined),
                        selectedIcon: Icon(Icons.history_rounded),
                        label: 'History',
                      ),
                      if (widget.isSupervisor)
                        const NavigationDestination(
                          icon: Icon(Icons.fact_check_outlined),
                          selectedIcon: Icon(Icons.fact_check),
                          label: 'Review',
                        ),
                      const NavigationDestination(
                        icon: Icon(Icons.person_outline_rounded),
                        selectedIcon: Icon(Icons.person_rounded),
                        label: 'Profile',
                      ),
                    ],
                  ),
                  ),
          ),
        );
      },
    );
  }
}
