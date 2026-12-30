import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';

class ExamSubmittedScreen extends StatelessWidget {
  final String examTitle;

  const ExamSubmittedScreen({super.key, required this.examTitle});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(examTitle)),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 72,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('Exam submitted', style: theme.textTheme.headlineSmall),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Your score appears in your exam list once your teacher releases the results.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.xl),
                FilledButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('Done'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
