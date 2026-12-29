import 'package:flutter/material.dart';
import '../../../../core/routes/route_names.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../dashboard/widgets/student_shell_scope.dart';
import '../../shared/widgets/student_page_background.dart';

/// Thin alias for preferences — the real settings live on Profile.
class StudentSettingsScreen extends StatelessWidget {
  const StudentSettingsScreen({super.key});

  void _openProfile(BuildContext context) {
    final shell = StudentShellScope.maybeOf(context);
    if (shell != null) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
      shell.switchTab(3);
      return;
    }

    Navigator.of(context).pushNamedAndRemoveUntil(
      RouteNames.studentProfile,
      (route) => route.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: StudentPageBackground(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 48,
                  color: theme.colorScheme.primary,
                ),
                AppSpacing.gapLg,
                Text(
                  'Preferences live in Profile',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                AppSpacing.gapSm,
                Text(
                  'Theme, notifications, language, and account options are managed from your Profile tab.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                AppSpacing.gapXl,
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () => _openProfile(context),
                    icon: const Icon(Icons.person_rounded),
                    label: const Text('Open Profile'),
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: AppRadius.borderMd,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
