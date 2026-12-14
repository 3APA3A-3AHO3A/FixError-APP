import 'package:material_ui/material_ui.dart';

/// Цвета FixError: тёмно-синий фон, голубой акцент, как на баннере.
abstract final class Fx {
  static const bg = Color(0xFF060E22);
  static const bgTop = Color(0xFF0B1F45);
  static const surface = Color(0xFF0F1D3D);
  static const surfaceHi = Color(0xFF16274F);
  static const line = Color(0xFF223563);
  static const primary = Color(0xFF3B82F6);
  static const accent = Color(0xFF22D3EE);
  static const good = Color(0xFF34D399);
  static const warn = Color(0xFFFBBF24);
  static const bad = Color(0xFFF87171);
  static const text = Color(0xFFE6EEFF);
  static const muted = Color(0xFF8DA2C8);

  static const connected = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF2563EB), accent],
  );

  static ThemeData theme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primary,
      brightness: Brightness.dark,
      surface: surface,
      primary: primary,
      secondary: accent,
      error: bad,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: text,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: line),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: line,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHi,
        hintStyle: const TextStyle(color: muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textTheme: ThemeData.dark().textTheme.apply(bodyColor: text, displayColor: text),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: surfaceHi,
        contentTextStyle: TextStyle(color: text),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Цвет задержки: зелёный — быстро, жёлтый — терпимо, красный — плохо.
  static Color delayColor(int? ms) {
    if (ms == null) return muted;
    if (ms < 200) return good;
    if (ms < 500) return warn;
    return bad;
  }
}
