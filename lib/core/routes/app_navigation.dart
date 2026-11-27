import 'package:flutter/material.dart';

import '../../Module/Login/View/LoginScreen.dart';
import '../../Module/MainShell/View/MainShellScreen.dart';
import 'auth_guard.dart';

/// Global navigator key: lets us navigate without a BuildContext
/// (e.g. logout, or the route guard redirecting to login).
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

class AppNavigation {
  AppNavigation._();

  static void toLogin() => _replaceAll(const LoginScreen());

  /// The main shell (Home/Inspector/History/Profile tabs) is protected,
  /// so it is wrapped in [AuthGuard].
  static void toHome() =>
      _replaceAll(const AuthGuard(child: MainShellScreen()));

  /// Clears the whole back stack so "back" can't return to login/splash
  /// after logging in, or to protected screens after logging out.
  static void _replaceAll(Widget page) {
    appNavigatorKey.currentState?.pushAndRemoveUntil(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, _, _) => page,
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
      (_) => false,
    );
  }
}
