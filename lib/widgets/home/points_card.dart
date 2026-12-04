import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../theme.dart';

/// Hero card on Home: animated point balance + progress toward the next reward.
class PointsCard extends StatelessWidget {
  final double points;
  final String? nextRewardTitle;
  final double? nextRewardCost;
  final VoidCallback onHistory;

  const PointsCard({
    super.key,
    required this.points,
    required this.onHistory,
    this.nextRewardTitle,
    this.nextRewardCost,
  });

  static String format(double value) {
    if (value == value.roundToDouble()) return NumberFormat('#,##0').format(value);
    return NumberFormat('#,##0.00').format(value);
  }

  @override
  Widget build(BuildContext context) {
    final hasGoal = nextRewardCost != null && nextRewardCost! > 0;
    final progress = hasGoal ? (points / nextRewardCost!).clamp(0.0, 1.0) : 1.0;
    final remaining = hasGoal ? (nextRewardCost! - points).clamp(0.0, double.infinity) : 0.0;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: [
          BoxShadow(color: AppColors.accent.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: -6,
            top: -10,
            child: IgnorePointer(child: Image.asset('assets/robot.png', width: 120)),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.xl - 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('My Points', style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 14)),
                const SizedBox(height: AppSpacing.xs),
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: points),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, value, __) => Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(format(value),
                          style: GoogleFonts.poppins(fontSize: 38, fontWeight: FontWeight.w700, height: 1.1)),
                      const SizedBox(width: 6),
                      Text('PTS',
                          style: GoogleFonts.poppins(
                              color: AppColors.amberSoft, fontSize: 13, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                if (hasGoal) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 90),
                    child: Text(
                      '${format(remaining)} pts to $nextRewardTitle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: progress),
                      duration: const Duration(milliseconds: 900),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, __) => LinearProgressIndicator(
                        value: v,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        valueColor: const AlwaysStoppedAnimation(AppColors.amber),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
                SizedBox(
                  height: 40,
                  child: ElevatedButton.icon(
                    onPressed: onHistory,
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text('View History'),
                    style: ElevatedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.pill)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
