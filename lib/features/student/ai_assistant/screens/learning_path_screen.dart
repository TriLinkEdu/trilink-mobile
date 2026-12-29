import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:trilink_mobile/core/widgets/empty_state_widget.dart';
import 'package:trilink_mobile/core/widgets/illustrations.dart';
import 'package:trilink_mobile/core/widgets/pressable.dart';

import '../../../../core/di/injection_container.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_radius.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/shimmer_loading.dart';
import '../../shared/widgets/student_page_background.dart';
import '../cubit/ai_assistant_cubit.dart';
import '../models/ai_assistant_models.dart';
import '../repositories/student_ai_assistant_repository.dart';

class LearningPathScreen extends StatelessWidget {
  final List<LearningPathItemModel>? items;
  final String? focusTopicId;

  const LearningPathScreen({
    super.key,
    this.items,
    this.focusTopicId,
  });

  @override
  Widget build(BuildContext context) {
    final hasSeedItems = items != null && items!.isNotEmpty;
    return BlocProvider(
      create: (_) {
        final cubit = AiAssistantCubit(
          sl<StudentAiAssistantRepository>(),
          sl(),
        );
        if (hasSeedItems) {
          cubit.seedAssistantData(
            AiAssistantData(
              learningPath: items!,
              resources: const [],
              insights: const [],
            ),
          );
        } else {
          cubit.loadAssistantData(suppressError: true);
        }
        return cubit;
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Learning Path')),
        body: StudentPageBackground(
          child: hasSeedItems
              ? _LearningPathContent(
                  focusTopicId: focusTopicId,
                )
              : _LearningPathBlocView(focusTopicId: focusTopicId),
        ),
      ),
    );
  }
}

class _LearningPathBlocView extends StatelessWidget {
  final String? focusTopicId;

  const _LearningPathBlocView({this.focusTopicId});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AiAssistantCubit, AiAssistantState>(
      builder: (context, state) {
        final loading =
            state.status == AiAssistantStatus.initial ||
            state.status == AiAssistantStatus.loading;
        if (loading) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: ShimmerList(),
          );
        }
        final list = state.data?.learningPath ?? [];
        if (list.isEmpty) {
          return const EmptyStateWidget(
            illustration: BooksIllustration(),
            icon: Icons.route_rounded,
            title: 'No learning path items',
            subtitle: 'Your personalized learning path will appear here.',
          );
        }
        return _LearningPathContent(focusTopicId: focusTopicId);
      },
    );
  }
}

class _LearningPathContent extends StatefulWidget {
  final String? focusTopicId;

  const _LearningPathContent({this.focusTopicId});

  @override
  State<_LearningPathContent> createState() => _LearningPathContentState();
}

class _LearningPathContentState extends State<_LearningPathContent> {
  bool _didAutoFocus = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoFocus());
  }

  void _maybeAutoFocus() {
    if (_didAutoFocus || !mounted) return;
    final focusId = widget.focusTopicId;
    if (focusId == null || focusId.isEmpty) return;

    final items = context.read<AiAssistantCubit>().state.data?.learningPath;
    if (items == null || items.isEmpty) return;

    LearningPathItemModel? match;
    for (final item in items) {
      if (item.topicId == focusId) {
        match = item;
        break;
      }
    }
    match ??= items.isNotEmpty ? items.first : null;
    if (match == null) return;

    _didAutoFocus = true;
    _showItemDetail(match);
  }

  void _showItemDetail(LearningPathItemModel item) {
    showDialog(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return AlertDialog(
          title: Text(item.title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (item.subject.isNotEmpty) ...[
                Text(
                  'Subject: ${item.subject}',
                  style: theme.textTheme.bodyMedium,
                ),
                AppSpacing.gapXs,
              ],
              if (item.duration.isNotEmpty) ...[
                Text(
                  'Duration: ${item.duration}',
                  style: theme.textTheme.bodyMedium,
                ),
                AppSpacing.gapXs,
              ],
              Text(
                'Progress: ${(item.progress * 100).toInt()}%',
                style: theme.textTheme.bodyMedium,
              ),
              if (item.explanation != null &&
                  item.explanation!.isNotEmpty) ...[
                AppSpacing.gapSm,
                Text(item.explanation!, style: theme.textTheme.bodySmall),
              ],
              AppSpacing.gapSm,
              ClipRRect(
                borderRadius: AppRadius.borderSm,
                child: LinearProgressIndicator(
                  value: item.progress.clamp(0.0, 1.0),
                  minHeight: 6,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
            if (item.progress < 1.0)
              FilledButton(
                onPressed: () async {
                  await context
                      .read<AiAssistantCubit>()
                      .markLearningPathComplete(item);
                  if (ctx.mounted) {
                    Navigator.of(ctx).pop();
                  }
                },
                child: const Text('Mark as Complete'),
              ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AiAssistantCubit, AiAssistantState>(
      listenWhen: (prev, next) =>
          !_didAutoFocus &&
          widget.focusTopicId != null &&
          prev.status != AiAssistantStatus.loaded &&
          next.status == AiAssistantStatus.loaded,
      listener: (context, state) => _maybeAutoFocus(),
      builder: (context, state) {
        final items = state.data?.learningPath ?? const [];
        if (items.isEmpty) {
          return const EmptyStateWidget(
            illustration: BooksIllustration(),
            icon: Icons.route_rounded,
            title: 'No learning path items',
            subtitle: 'Your personalized learning path will appear here.',
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: items.length,
          separatorBuilder: (_, _) => AppSpacing.gapSm,
          itemBuilder: (context, index) {
            final item = items[index];
            final subtitleParts = <String>[
              if (item.subject.isNotEmpty) item.subject,
              if (item.duration.isNotEmpty) item.duration,
              if (item.subject.isEmpty && item.duration.isEmpty)
                '${(item.progress * 100).toInt()}% mastery',
            ];
            return _LearningStepCard(
              title: item.title,
              subtitle: subtitleParts.join(' • '),
              isActive: item.isActive,
              isComplete: item.progress >= 1.0,
              isBookmarked: item.isBookmarked,
              onTap: () => _showItemDetail(item),
              onBookmarkToggle: () => context
                  .read<AiAssistantCubit>()
                  .toggleLearningPathBookmark(item),
            );
          },
        );
      },
    );
  }
}

class _LearningStepCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool isActive;
  final bool isComplete;
  final bool isBookmarked;
  final VoidCallback onTap;
  final VoidCallback onBookmarkToggle;

  const _LearningStepCard({
    required this.title,
    required this.subtitle,
    required this.isActive,
    required this.isComplete,
    required this.isBookmarked,
    required this.onTap,
    required this.onBookmarkToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Pressable(
      onTap: onTap,
      enableHaptic: false,
      child: Card(
        child: ListTile(
          onTap: onTap,
          leading: Icon(
            isComplete
                ? Icons.check_circle_rounded
                : isActive
                ? Icons.play_circle_fill_rounded
                : Icons.menu_book_rounded,
            color: isComplete ? AppColors.success : null,
          ),
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Pressable(
                onTap: onBookmarkToggle,
                child: Icon(
                  isBookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: isBookmarked
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                  size: 22,
                ),
              ),
              AppSpacing.hGapSm,
              Text(
                isComplete
                    ? 'Done'
                    : isActive
                    ? 'Continue'
                    : 'Start',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: isComplete
                      ? AppColors.success
                      : theme.colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
