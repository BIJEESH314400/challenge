import 'package:flutter/material.dart';

import '../../../../core/utils/appColor/appColor.dart';

/// Red banner shown when login fails ("Invalid email or password").
class LoginErrorBanner extends StatelessWidget {
  const LoginErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      liveRegion: true, // screen readers announce the error
      child: Container(
        key: const Key('login_error_banner'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? AppColors.errorBgDark : AppColors.errorBgLight,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color:
                isDark ? AppColors.errorBorderDark : AppColors.errorBorderLight,
          ),
        ),
        child: Row(
          children: [
            const Icon(Icons.cancel_rounded, size: 20, color: AppColors.fail),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
