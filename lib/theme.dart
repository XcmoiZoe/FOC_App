import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Single source of truth for app colours. Use these instead of hard-coded hex.
class AppColors {
  // Brand
  static const Color primary = Color(0xFF6F2DBD);
  static const Color deep = Color(0xFF4C1D95);
  static const Color accent = Color(0xFF7C3AED);
  static const Color amber = Color(0xFFFFC107);
  static const Color amberSoft = Color(0xFFFFD54F);

  // Surfaces (dark → light)
  static const Color background = Color(0xFF200F46);
  static const Color surface = Color(0xFF2A125A);
  static const Color surfaceHigh = Color(0xFF381B75);
  static const Color navBar = Color(0xFF1A0B3B);
  static const Color outline = Color(0x33FFFFFF);

  // Text
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Colors.white70;
  static const Color textMuted = Colors.white54;

  // Semantic
  static const Color gain = Color(0xFF22C55E);
  static const Color loss = Color(0xFFEF4444);

  static const LinearGradient heroGradient = LinearGradient(
    colors: [deep, accent],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

class AppRadius {
  static const double sm = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double pill = 999;
}

class AppTheme {
  // Kept for backwards compatibility with existing imports.
  static const Color primaryPurple = AppColors.primary;
  static const Color deepPurple = AppColors.deep;
  static const Color accentPurple = AppColors.accent;
  static const Color accentAmber = AppColors.amber;

  static ThemeData dark() {
    final base = ThemeData.dark();
    final textTheme = GoogleFonts.poppinsTextTheme(base.textTheme)
        .apply(bodyColor: AppColors.textPrimary, displayColor: AppColors.textPrimary);

    return base.copyWith(
      brightness: Brightness.dark,
      primaryColor: AppColors.primary,
      scaffoldBackgroundColor: AppColors.background,
      // Kept as the original light-seeded scheme on purpose: existing dialogs in
      // home/signup rely on its light surfaces for their dark text. New screens
      // use AppColors explicitly.
      colorScheme: ColorScheme.fromSeed(seedColor: AppColors.primary),
      textTheme: textTheme,
      // styles to use on light surfaces (cards, inputs)
      extensions: <ThemeExtension<dynamic>>[
        LightTextStyles(
          body: GoogleFonts.poppins(color: Colors.black87),
          subtitle: GoogleFonts.poppins(color: Colors.black54),
        ),
      ],
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.amber,
          foregroundColor: Colors.black,
          textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: GoogleFonts.poppins(color: Colors.white),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.amber),
      appBarTheme: const AppBarTheme(backgroundColor: AppColors.deep, elevation: 0, centerTitle: true),
    );
  }

  @Deprecated('Theme is dark; use AppTheme.dark()')
  static ThemeData light() => dark();
}

class LightTextStyles extends ThemeExtension<LightTextStyles> {
  final TextStyle? body;
  final TextStyle? subtitle;

  const LightTextStyles({this.body, this.subtitle});

  @override
  LightTextStyles copyWith({TextStyle? body, TextStyle? subtitle}) => LightTextStyles(body: body ?? this.body, subtitle: subtitle ?? this.subtitle);

  @override
  LightTextStyles lerp(ThemeExtension<LightTextStyles>? other, double t) {
    if (other is! LightTextStyles) return this;
    return LightTextStyles(body: TextStyle.lerp(body, other.body, t), subtitle: TextStyle.lerp(subtitle, other.subtitle, t));
  }
}
