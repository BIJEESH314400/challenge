import 'package:flutter/material.dart';

import '../model/user_model.dart';
import '../services/session_service.dart';
import '../utils/dependencyInjection/api_service_launcher.dart';
import 'app_navigation.dart';

/// Route guard: wrap any protected screen with this.
/// - not logged in      -> redirect to Login
/// - wrong role         -> "Access denied" screen
/// - otherwise          -> shows [child]
///
/// Example: `AuthGuard(allowedRoles: {UserRole.supervisor}, child: ...)`
class AuthGuard extends StatelessWidget {
  const AuthGuard({super.key, required this.child, this.allowedRoles});

  final Widget child;

  /// null = any logged-in user.
  final Set<UserRole>? allowedRoles;

  @override
  Widget build(BuildContext context) {
    final UserModel? user = getIt<SessionService>().currentUser;

    if (user == null) {
      // Can't navigate during build, so redirect right after this frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        AppNavigation.toLogin();
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (allowedRoles != null && !allowedRoles!.contains(user.role)) {
      return _AccessDenied(role: user.role);
    }

    return child;
  }
}

class _AccessDenied extends StatelessWidget {
  const _AccessDenied({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, size: 48, color: scheme.error),
              const SizedBox(height: 12),
              const Text(
                'Access denied',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                'This screen is not available for the ${role.label} role.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
