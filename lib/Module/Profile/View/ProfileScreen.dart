import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../widgets/app_card.dart';
import '../../../core/config/config.dart';
import '../../../core/model/user_model.dart';
import '../../../core/routes/app_navigation.dart';
import '../../../core/services/voice_feedback_setting.dart';
import '../../../core/services/voice_service.dart';
import '../../../core/utils/appColor/appColor.dart';
import '../../../core/utils/dependencyInjection/api_service_launcher.dart';
import '../../../theme/ThemeCubit.dart';
import '../../../theme/theme_state.dart';
import '../../MainShell/bloc/main_shell_cubit.dart';
import '../bloc/profile_cubit.dart';
import '../bloc/profile_state.dart';
import 'widgets/about_sheet.dart';
import 'widgets/logout_sheet.dart';

/// Profile tab: user card, stats, settings (dark mode, voice feedback,
/// about) and logout. Light and dark versions follow the app theme.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final Widget profile = BlocListener<ProfileCubit, ProfileState>(
      listenWhen: (p, c) => !p.loggedOut && c.loggedOut,
      listener: (context, state) => AppNavigation.toLogin(),
      child: const _ProfileView(),
    );
    return BlocProvider(
      create: (_) => ProfileCubit()..loadStats(),
      // The Profile tab stays alive in the background: reload "Inspections
      // done" / "Findings raised" every time it is opened, so inspections
      // and findings saved on other tabs are counted.
      child: _hasShell(context)
          ? BlocListener<MainShellCubit, MainTab>(
              listenWhen: (p, c) => p != c && c == MainTab.profile,
              listener: (context, _) =>
                  context.read<ProfileCubit>().loadStats(),
              child: profile,
            )
          : profile,
    );
  }
}

bool _hasShell(BuildContext context) {
  try {
    BlocProvider.of<MainShellCubit>(context);
    return true;
  } on Object {
    return false;
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

  Future<void> _confirmLogout(BuildContext context) async {
    final UserModel? user = context.read<ProfileCubit>().state.user;
    final bool? ok = await LogoutSheet.show(
      context,
      name: user?.name,
      email: user?.email,
    );
    if (ok == true && context.mounted) {
      context.read<ProfileCubit>().logout();
    }
  }

  void _showAbout(BuildContext context) => AboutSheet.show(context);

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final ProfileState state = context.watch<ProfileCubit>().state;
    final UserModel? user = state.user;

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Text(
          'Profile',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(
              Config.appVersion,
              style: TextStyle(
                fontFamily: 'monospace',
                fontFamilyFallback: const ['RobotoMono', 'Courier'],
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (user != null) _UserCard(user: user),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Inspections done',
                  value: state.inspectionsDone,
                  loading: state.loadingStats,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _StatCard(
                  label: 'Findings raised',
                  value: state.findingsRaised,
                  loading: state.loadingStats,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                BlocBuilder<ThemeCubit, ThemeState>(
                  builder: (context, theme) => _SettingRow(
                    icon: Icons.dark_mode_outlined,
                    title: 'Dark mode',
                    trailing: Switch(
                      key: const Key('dark_mode_switch'),
                      value: theme.isDark,
                      onChanged: (_) =>
                          context.read<ThemeCubit>().toggleTheme(),
                    ),
                    onTap: () => context.read<ThemeCubit>().toggleTheme(),
                  ),
                ),
                const _VoiceFeedbackRow(),
                Divider(height: 1, color: scheme.outline),
                _SettingRow(
                  icon: Icons.info_outline_rounded,
                  title: 'About',
                  subtitle: '${Config.appName} • Vessel Digital Twin',
                  trailing: Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                  onTap: () => _showAbout(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              key: const Key('logout_button'),
              onPressed:
                  state.isLoggingOut ? null : () => _confirmLogout(context),
              style: OutlinedButton.styleFrom(
                foregroundColor: scheme.onSurface,
                side: const BorderSide(color: AppColors.fail, width: 1.2),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: state.isLoggingOut
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.logout_rounded,
                      size: 18,
                      color: AppColors.fail,
                    ),
              label: const Text('Log out'),
            ),
          ),
        ],
      ),
    );
  }
}

/// Avatar with initials, name, email and role chip.
class _UserCard extends StatelessWidget {
  const _UserCard({required this.user});

  final UserModel user;

  static String _initials(String name) {
    final List<String> parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    final String first = parts.first[0];
    final String last = parts.length > 1 ? parts.last[0] : '';
    return (first + last).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color avatarBg = isDark ? AppColors.cyanBright : AppColors.marinePrimary;
    final Color avatarFg = isDark ? AppColors.darkBackground : Colors.white;

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: avatarBg,
            child: Text(
              _initials(user.name),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: avatarFg,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 6),
                _RoleChip(role: user.role),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RoleChip extends StatelessWidget {
  const _RoleChip({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bg = isDark ? AppColors.cyanBright : AppColors.roleChipLight;
    final Color fg = isDark ? AppColors.darkBackground : AppColors.marinePrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_user_outlined, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            role.label,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.loading,
  });

  final String label;
  final int value;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label: ${loading ? 'loading' : value}',
      excludeSemantics: true,
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 6),
            Text(
              loading ? '–' : '$value',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w700,
                height: 1.1,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One row of the settings card (48 dp+ touch target).
class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Icon(icon, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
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
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

/// "Voice feedback": turns the app's spoken replies on or off.
class _VoiceFeedbackRow extends StatelessWidget {
  const _VoiceFeedbackRow();

  @override
  Widget build(BuildContext context) {
    if (!getIt.isRegistered<VoiceFeedbackSetting>()) {
      return const SizedBox.shrink();
    }
    final VoiceFeedbackSetting setting = getIt<VoiceFeedbackSetting>();
    return ValueListenableBuilder<bool>(
      valueListenable: setting,
      builder: (context, on, _) {
        void toggle() {
          setting.setEnabled(!on);
          // Turning it off also stops anything being said right now.
          if (on && getIt.isRegistered<SpeechOutput>()) {
            getIt<SpeechOutput>().stop();
          }
        }

        return _SettingRow(
          icon: Icons.record_voice_over_outlined,
          title: 'Voice feedback',
          trailing: Switch(
            key: const Key('voice_feedback_switch'),
            value: on,
            onChanged: (_) => toggle(),
          ),
          onTap: toggle,
        );
      },
    );
  }
}
