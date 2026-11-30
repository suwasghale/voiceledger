import 'package:material_ui/material_ui.dart';

/// Colours, font and component styles shared by the whole app.
///
/// Material 3 builds a full, accessible colour scheme (with good contrast in
/// light *and* dark mode) from a single "seed" colour, so we only choose the
/// brand colour and let [ColorScheme.fromSeed] do the rest.
abstract final class AppTheme {
  /// Brand green: money / "safe to spend".
  static const Color brandGreen = Color(0xFF14967A);

  /// Accent amber, used for the coin in the logo and warnings.
  static const Color brandAmber = Color(0xFFFFC107);

  /// Custom font declared in pubspec.yaml (assets/fonts).
  static const String fontFamily = 'Poppins';

  /// Corner radius used by cards and banners.
  static const double radius = 20;

  /// Theme used when the phone is in light mode.
  static ThemeData light() => _build(Brightness.light);

  /// Theme used when the phone is in dark mode.
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: brandGreen,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: scheme.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
        elevation: 0,
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
