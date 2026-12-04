import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme.dart';

/// Section title used across Home.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const SectionHeader(this.title, {super.key, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: GoogleFonts.poppins(fontSize: 17, fontWeight: FontWeight.w700)),
        if (subtitle != null)
          Text(subtitle!, style: GoogleFonts.poppins(color: AppColors.textMuted, fontSize: 12)),
      ],
    );
  }
}

/// One earning task card in the Home grid.
class TaskTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String reward;
  final VoidCallback onTap;
  final bool loading;
  final bool disabled;
  final Color tint;

  const TaskTile({
    super.key,
    required this.icon,
    required this.label,
    required this.reward,
    required this.onTap,
    this.loading = false,
    this.disabled = false,
    this.tint = AppColors.amber,
  });

  @override
  Widget build(BuildContext context) {
    final inactive = disabled || loading;
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(AppRadius.md + 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md + 4),
        onTap: loading
            ? null
            : () {
                HapticFeedback.lightImpact();
                onTap();
              },
        child: Opacity(
          opacity: disabled ? 0.55 : 1,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md + 2),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: tint.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: loading
                      ? Padding(
                          padding: const EdgeInsets.all(12),
                          child: CircularProgressIndicator(strokeWidth: 2, color: tint),
                        )
                      : Icon(icon, color: tint, size: 24),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(fontSize: 13, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(
                        loading ? 'Loading…' : reward,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: inactive ? AppColors.textMuted : AppColors.amberSoft,
                        ),
                      ),
                    ],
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
