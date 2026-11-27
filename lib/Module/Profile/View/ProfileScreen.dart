import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/model/user_model.dart';
import '../../../core/routes/app_navigation.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../theme/ThemeCubit.dart';
import '../../../theme/theme_state.dart';
import '../bloc/profile_cubit.dart';
import '../bloc/profile_state.dart';

/// Profile tab (basic version until the Stitch design arrives):
/// user info, dark mode switch, logout with confirmation.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ProfileCubit(),
      child: BlocListener<ProfileCubit, ProfileState>(
        listenWhen: (p, c) => !p.loggedOut && c.loggedOut,
        listener: (context, state) => AppNavigation.toLogin(),
        child: const _ProfileView(),
      ),
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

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
      context.read<ProfileCubit>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final ProfileState state = context.watch<ProfileCubit>().state;
    final UserModel? user = state.user;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 8),
          CircleAvatar(
            radius: 36,
            backgroundColor: AppColors.marinePrimary,
            child: Text(
              (user?.name.isNotEmpty ?? false) ? user!.name[0] : '?',
              style: const TextStyle(
                fontSize: 28,
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            user?.name ?? '',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          Text(
            user?.email ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          if (user != null)
            Center(child: Chip(label: Text(user.role.label))),
          const SizedBox(height: 16),
          BlocBuilder<ThemeCubit, ThemeState>(
            builder: (context, theme) => SwitchListTile(
              secondary: const Icon(Icons.dark_mode_outlined),
              title: const Text('Dark mode'),
              value: theme.isDark,
              onChanged: (_) => context.read<ThemeCubit>().toggleTheme(),
            ),
          ),
          const Divider(),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            key: const Key('logout_button'),
            onPressed:
                state.isLoggingOut ? null : () => _confirmLogout(context),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppColors.fail,
              side: const BorderSide(color: AppColors.fail),
            ),
            icon: state.isLoggingOut
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout_rounded),
            label: const Text('Log out'),
          ),
        ],
      ),
    );
  }
}
