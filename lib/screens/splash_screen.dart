import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../navigation/main_navigation.dart';
import 'auth_choice_page.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _checkSession();
  }

  Future<void> _checkSession() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('token');
    final memberCode = prefs.getString('member_code') ?? '';

    if (token != null && token.isNotEmpty && memberCode.isNotEmpty) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MainNavigation(memberCode: memberCode),
        ),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const AuthChoicePage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}

class InterstitialAdService {
  InterstitialAd? _interstitialAd;
  bool _isLoading = false;

  Future<void> loadAd() async {
    if (_isLoading || _interstitialAd != null) return;

    _isLoading = true;

    await InterstitialAd.load(
      // Google test Interstitial Ad Unit ID.
      // Replace with your production Ad Unit ID before release.
      adUnitId: 'ca-app-pub-3940256099942544/1033173712',
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (InterstitialAd ad) {
          _interstitialAd = ad;
          _isLoading = false;
          debugPrint('Interstitial ad loaded');
        },
        onAdFailedToLoad: (LoadAdError error) {
          _interstitialAd = null;
          _isLoading = false;
          debugPrint(
            'Failed to load interstitial ad: ${error.message}',
          );
        },
      ),
    );
  }

  bool get isReady => _interstitialAd != null;

  void showAd({
    VoidCallback? onClosed,
  }) {
    // IMPORTANT:
    // Do not block the user if the ad is unavailable.
    if (_interstitialAd == null) {
      debugPrint('Interstitial ad is not ready');

      loadAd();

      // Continue to the next screen immediately.
      onClosed?.call();
      return;
    }

    final ad = _interstitialAd!;
    _interstitialAd = null;

    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();

        // Preload the next advertisement.
        loadAd();

        // Continue the application.
        onClosed?.call();
      },

      onAdFailedToShowFullScreenContent: (ad, error) {
        debugPrint(
          'Failed to show interstitial ad: ${error.message}',
        );

        ad.dispose();

        // Preload another advertisement.
        loadAd();

        // Continue the application even if the ad fails.
        onClosed?.call();
      },
    );

    ad.show();
  }

  void dispose() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
  }
}