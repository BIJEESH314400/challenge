import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../History/View/HistoryScreen.dart';
import '../../Home/View/HomeScreen.dart';
import '../../Profile/View/ProfileScreen.dart';
import '../../ShipInspector/View/ShipInspectorScreen.dart';
import '../bloc/main_shell_cubit.dart';

/// App frame after login: bottom NavigationBar + the four tabs.
class MainShellScreen extends StatelessWidget {
  const MainShellScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => MainShellCubit(),
      child: const _ShellView(),
    );
  }
}

class _ShellView extends StatefulWidget {
  const _ShellView();

  @override
  State<_ShellView> createState() => _ShellViewState();
}

class _ShellViewState extends State<_ShellView> {
  /// Tabs are built the first time they are opened, then kept alive.
  /// So the heavy 3D model only loads when the Inspector tab is opened.
  final Set<MainTab> _opened = {MainTab.home};

  Widget _tab(MainTab tab) {
    if (!_opened.contains(tab)) return const SizedBox.shrink();
    return switch (tab) {
      MainTab.home => const HomeScreen(),
      MainTab.inspector => const ShipInspectorScreen(),
      MainTab.history => const HistoryScreen(),
      MainTab.profile => const ProfileScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MainShellCubit, MainTab>(
      builder: (context, tab) {
        _opened.add(tab); // remember: this tab has been opened at least once
        // The 3D Inspector is full-screen (design): no bottom bar.
        final bool fullScreen = tab == MainTab.inspector;

        // Android Back: from any tab go to Home first; only Home exits.
        return PopScope(
          canPop: tab == MainTab.home,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) context.read<MainShellCubit>().select(MainTab.home);
          },
          child: Scaffold(
            // IndexedStack keeps opened tabs alive, so switching tabs doesn't
            // reload Home or reset the 3D camera.
            body: IndexedStack(
              index: tab.index,
              children: [for (final MainTab t in MainTab.values) _tab(t)],
            ),
            bottomNavigationBar: fullScreen ? null : NavigationBar(
              selectedIndex: tab.index,
              onDestinationSelected: (i) =>
                  context.read<MainShellCubit>().select(MainTab.values[i]),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.threed_rotation_outlined),
                  selectedIcon: Icon(Icons.threed_rotation),
                  label: 'Inspector',
                ),
                NavigationDestination(
                  icon: Icon(Icons.history_outlined),
                  selectedIcon: Icon(Icons.history_rounded),
                  label: 'History',
                ),
                NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: 'Profile',
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
