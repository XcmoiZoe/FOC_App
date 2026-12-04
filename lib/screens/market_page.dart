import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';

/// Market landing screen. Previously this tab auto-launched the browser every
/// time it was opened and left a spinner behind; now the user chooses to open it.
class MarketPage extends StatelessWidget {
  const MarketPage({super.key});

  static final Uri _storeUrl = Uri.parse('https://yesadssolution.com/yes-redeem');

  Future<void> _openStore(BuildContext context) async {
    final ok = await launchUrl(_storeUrl, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the store. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Market', style: GoogleFonts.poppins(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: AppSpacing.xs),
              Text('Shop partner deals with your YES points.',
                  style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 14)),
              const SizedBox(height: AppSpacing.xl),
              Container(
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  gradient: AppColors.heroGradient,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: const Icon(Icons.storefront_rounded, color: AppColors.amber, size: 32),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    Text('YES Redeem Store',
                        style: GoogleFonts.poppins(fontSize: 20, fontWeight: FontWeight.w700)),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Browse vouchers, load and partner products. The store opens in your browser.',
                      style: GoogleFonts.poppins(color: AppColors.textSecondary, fontSize: 13, height: 1.4),
                    ),
                    const SizedBox(height: AppSpacing.xl),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () => _openStore(context),
                        icon: const Icon(Icons.open_in_new_rounded, size: 20),
                        label: const Text('Open Store'),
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
        ),
      ),
    );
  }
}
