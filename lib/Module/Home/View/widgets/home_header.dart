import 'package:flutter/material.dart';

import '../../../../widgets/marine_inspect_logo.dart';
import '../../../../core/model/user_model.dart';
import '../../../../core/utils/appColor/appColor.dart';

/// "Welcome, Arjun / Active Survey Shift" + role chip.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.user});

  final UserModel? user;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final String firstName = (user?.name ?? '').split(' ').first;

    return Row(
      children: [
        const MarineInspectLogo(
          size: 38,
          borderRadius: 8,
          backgroundColor: AppColors.marinePrimary,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome, $firstName',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              Text(
                'Active Survey Shift',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        if (user != null)
          Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.marinePrimary : AppColors.roleChipLight,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.verified_user_outlined,
                  size: 16,
                  color: isDark ? Colors.white : AppColors.marinePrimary,
                ),
                const SizedBox(width: 6),
                Text(
                  user!.role.label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : AppColors.marinePrimary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
