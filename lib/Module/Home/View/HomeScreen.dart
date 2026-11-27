import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../Widgets/marine_inspect_logo.dart';
import '../../../core/config/config.dart';
import '../../../core/model/user_model.dart';
import '../../../core/routes/app_navigation.dart';
import '../../../theme/ThemeCubit.dart';
import '../bloc/home_cubit.dart';
import '../bloc/home_state.dart';

/// Placeholder Home - shows who is logged in, theme toggle and logout.
/// The real Home (vessel card, stats, navigation bar) comes later.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => HomeCubit(),
      child: BlocListener<HomeCubit, HomeState>(
        listenWhen: (p, c) => !p.loggedOut && c.loggedOut,
        listener: (context, state) => AppNavigation.toLogin(),
        child: const _HomeView(),
      ),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  Future<void> _confirmLogout(BuildContext context) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      context.read<HomeCubit>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final user = context.select((HomeCubit c) => c.state.user);

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            MarineInspectLogo(size: 32, borderRadius: 8),
            SizedBox(width: 10),
            Text(Config.appName, style: TextStyle(fontSize: 17)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: isDark ? 'Light mode' : 'Dark mode',
            onPressed: () => context.read<ThemeCubit>().toggleTheme(),
            icon: Icon(isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
          ),
          IconButton(
            key: const Key('logout_button'),
            tooltip: 'Log out',
            onPressed: () => _confirmLogout(context),
            icon: const Icon(Icons.logout_rounded),
          ),
        ],
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Welcome, ${user?.name ?? ''}',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(user?.email ?? '',
                  style: TextStyle(color: scheme.onSurfaceVariant)),
              const SizedBox(height: 12),
              if (user != null)
                Chip(
                  avatar: Icon(
                    user.role == UserRole.supervisor
                        ? Icons.supervisor_account_outlined
                        : Icons.badge_outlined,
                    size: 18,
                  ),
                  label: Text(user.role.label),
                ),
              const SizedBox(height: 24),
              Text(
                'Home screen - full design coming next',
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
