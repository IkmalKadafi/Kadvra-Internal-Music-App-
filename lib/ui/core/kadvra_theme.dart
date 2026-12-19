import 'package:material_ui/material_ui.dart';

class KadvraTheme {
  const KadvraTheme._();

  static const Color obsidianBackground = Color(0xFF0D0E12);
  static const Color surfaceCard = Color(0xFF171920);
  static const Color surfaceElevated = Color(0xFF1F222C);
  static const Color defaultSeed = Color(0xFF7C8CFF);

  static ColorScheme get defaultColorScheme => ColorScheme.fromSeed(
    seedColor: defaultSeed,
    brightness: Brightness.dark,
    surface: surfaceCard,
  );

  static ThemeData buildTheme({ColorScheme? colorScheme}) {
    final scheme = colorScheme ?? defaultColorScheme;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: obsidianBackground,
      appBarTheme: const AppBarTheme(
        backgroundColor: obsidianBackground,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surfaceCard,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF111319),
        indicatorColor: scheme.primary.withValues(alpha: 0.22),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? scheme.onSurface : scheme.onSurfaceVariant,
          );
        }),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF14161D),
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surfaceElevated,
      ),
    );
  }

  /// Dynamically derives a dark [ColorScheme] from a cover art URL with a safe
  /// fallback to [defaultColorScheme] when offline or unsupported.
  static Future<ColorScheme> extractDynamicScheme(String? artworkUrl) async {
    if (artworkUrl == null || artworkUrl.trim().isEmpty) {
      return defaultColorScheme;
    }
    try {
      final extracted = await ColorScheme.fromImageProvider(
        provider: NetworkImage(artworkUrl),
        brightness: Brightness.dark,
      );
      return extracted;
    } catch (_) {
      return defaultColorScheme;
    }
  }
}
