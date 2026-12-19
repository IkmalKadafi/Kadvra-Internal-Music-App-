import 'package:material_ui/material_ui.dart';

class KadvraTheme {
  const KadvraTheme._();

  static const Color obsidianBackground = Color(0xFF0B0C0E);
  static const Color surfaceCard = Color(0xFF15171C);
  static const Color surfaceElevated = Color(0xFF1F222A);
  static const Color borderSubtle = Color(0xFF262A34);
  static const Color acidLime = Color(0xFFC8E64C);
  static const Color textMuted = Color(0xFF8E939E);
  static const Color navBackground = Color(0xFF0F1014);

  static const TextStyle sectionHeaderStyle = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 1.1,
    color: textMuted,
  );

  static ColorScheme get defaultColorScheme => ColorScheme.fromSeed(
    seedColor: acidLime,
    brightness: Brightness.dark,
    primary: acidLime,
    onPrimary: obsidianBackground,
    surface: surfaceCard,
    onSurface: const Color(0xFFF3F4F6),
    onSurfaceVariant: textMuted,
    outlineVariant: borderSubtle,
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
          side: const BorderSide(color: borderSubtle),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: borderSubtle,
        thickness: 1,
        space: 1,
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Color(0xFF13151A),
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
      return extracted.copyWith(
        surface: surfaceCard,
        outlineVariant: borderSubtle,
      );
    } catch (_) {
      return defaultColorScheme;
    }
  }
}
