import 'package:flutter/material.dart';
import '../theme/app_durations.dart';
import '../theme/app_radius.dart';
import '../theme/app_theme.dart';

/// Animated shimmer placeholder for skeleton loading states.
class ShimmerLoading extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius? borderRadius;

  const ShimmerLoading({
    super.key,
    this.width,
    this.height = 16,
    this.borderRadius,
  });

  @override
  State<ShimmerLoading> createState() => _ShimmerLoadingState();
}

class _ShimmerLoadingState extends State<ShimmerLoading>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: AppDurations.shimmer,
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ext = Theme.of(context).ext;

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius ?? AppRadius.borderSm,
            gradient: LinearGradient(
              colors: [ext.shimmerBase, ext.shimmerHighlight, ext.shimmerBase],
              stops: [
                (_controller.value - 0.3).clamp(0.0, 1.0),
                _controller.value,
                (_controller.value + 0.3).clamp(0.0, 1.0),
              ],
              begin: const Alignment(-1, -0.3),
              end: const Alignment(2, 0.3),
            ),
          ),
        );
      },
    );
  }
}

/// Pre-built shimmer card placeholder.
class ShimmerCard extends StatelessWidget {
  final double height;

  const ShimmerCard({super.key, this.height = 80});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ShimmerLoading(height: height, borderRadius: AppRadius.borderLg),
    );
  }
}

/// Vertical list of shimmer items.
class ShimmerList extends StatelessWidget {
  final int itemCount;
  final double itemHeight;

  const ShimmerList({super.key, this.itemCount = 4, this.itemHeight = 64});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        itemCount,
        (_) => ShimmerCard(height: itemHeight),
      ),
    );
  }
}

/// Skeleton for a stat/metric card (icon + number + label).
class SkeletonStatCard extends StatelessWidget {
  const SkeletonStatCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 8),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          ShimmerLoading(
            width: 32,
            height: 32,
            borderRadius: BorderRadius.circular(10),
          ),
          const SizedBox(height: 8),
          ShimmerLoading(
            width: 56,
            height: 18,
            borderRadius: BorderRadius.circular(6),
          ),
          const SizedBox(height: 4),
          ShimmerLoading(
            width: 80,
            height: 12,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }
}

/// 2×N grid of stat card skeletons.
class SkeletonStatGrid extends StatelessWidget {
  final int count;
  const SkeletonStatGrid({super.key, this.count = 4});

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.3,
      children: List.generate(count, (_) => const SkeletonStatCard()),
    );
  }
}

/// Skeleton for a list tile row (avatar + two lines of text).
class SkeletonListTile extends StatelessWidget {
  final bool showAvatar;
  const SkeletonListTile({super.key, this.showAvatar = true});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
      child: Row(
        children: [
          if (showAvatar) ...[
            ShimmerLoading(
              width: 44,
              height: 44,
              borderRadius: BorderRadius.circular(22),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ShimmerLoading(
                  height: 14,
                  borderRadius: BorderRadius.circular(4),
                ),
                const SizedBox(height: 6),
                ShimmerLoading(
                  width: 140,
                  height: 12,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Several SkeletonListTile rows.
class SkeletonListTiles extends StatelessWidget {
  final int count;
  final bool showAvatar;
  const SkeletonListTiles({super.key, this.count = 5, this.showAvatar = true});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: List.generate(
        count,
        (_) => SkeletonListTile(showAvatar: showAvatar),
      ),
    );
  }
}

/// Skeleton for a profile header (avatar + name + role chip).
class SkeletonProfileHeader extends StatelessWidget {
  const SkeletonProfileHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ShimmerLoading(
          width: 88,
          height: 88,
          borderRadius: BorderRadius.circular(44),
        ),
        const SizedBox(height: 12),
        ShimmerLoading(
          width: 140,
          height: 18,
          borderRadius: BorderRadius.circular(6),
        ),
        const SizedBox(height: 8),
        ShimmerLoading(
          width: 80,
          height: 12,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }
}

/// Full page skeleton for a typical list screen (header bar + list tiles).
class SkeletonScreen extends StatelessWidget {
  final bool showStats;
  final int listCount;
  const SkeletonScreen({super.key, this.showStats = false, this.listCount = 6});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showStats) ...[
            SkeletonStatGrid(count: 4),
            const SizedBox(height: 20),
          ],
          ShimmerLoading(
            width: 120,
            height: 14,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 10),
          SkeletonListTiles(count: listCount),
        ],
      ),
    );
  }
}
