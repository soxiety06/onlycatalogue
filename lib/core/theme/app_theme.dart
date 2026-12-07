import 'package:material_ui/material_ui.dart';

class AppTheme {
  static const Color gradientStart = Color(0xFF0B0C10); // Deep obsidian
  static const Color gradientMid = Color(0xFF131520); // Midnight slate
  static const Color gradientEnd = Color(0xFF1C1422); // Subtle velvet plum

  static const Color surfaceDark = Color(0xFF171923);
  static const Color surfaceElevated = Color(0xFF1F2230);
  static const Color cardFill = Color(0xFF1A1D29);
  static const Color cardBorder = Color(0xFF2B2F42);

  static const Color accentRose = Color(0xFFFF4D79);
  static const Color accentCyan = Color(0xFF00B4D8);
  static const Color accentGold = Color(0xFFF59E0B);

  static const LinearGradient mainGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    stops: [0.0, 0.55, 1.0],
    colors: [gradientStart, gradientMid, gradientEnd],
  );

  static List<BoxShadow> get elevatedCardShadow => [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.55),
          blurRadius: 28,
          spreadRadius: 2,
          offset: const Offset(0, 14),
        ),
        BoxShadow(
          color: accentRose.withValues(alpha: 0.22),
          blurRadius: 34,
          offset: const Offset(0, 8),
        ),
      ];

  static ThemeData get darkTheme {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: 'Roboto',
      colorScheme: ColorScheme.fromSeed(
        seedColor: accentRose,
        brightness: Brightness.dark,
        surface: surfaceDark,
      ),
      scaffoldBackgroundColor: Colors.transparent,
    );
  }
}