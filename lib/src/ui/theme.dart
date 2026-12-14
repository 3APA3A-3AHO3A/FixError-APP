import 'package:material_ui/material_ui.dart';

/// Цвета FixError: тёмно-синий фон, голубой акцент, как на баннере.
abstract final class Fx {
  static const bg = Color(0xFF0F1115);
  static const bgTop = Color(0xFF141821);
  static const surface = Color(0xFF1A1D24);
  static const surfaceHi = Color(0xFF242832);
  static const line = Color(0xFF2E333E);
  static const _primary = Color(0xFF2F8CFF);
  static const _accent = Color(0xFF3FC6FF);

  /// Цвета акцента: свои у FixError, провайдер может задать свой
  /// (заголовок fixerror-brand-color).
  static Color primary = _primary;
  static Color accent = _accent;

  /// Применить цвет провайдера (null — вернуть цвета FixError).
  /// Возвращает true, если цвет изменился.
  static bool brand(Color? c) {
    final p = c ?? _primary;
    final a = c == null ? _accent : Color.lerp(c, Colors.white, 0.25)!;
    if (p == primary && a == accent) return false;
    primary = p;
    accent = a;
    return true;
  }

  static const good = Color(0xFF34D399);
  static const warn = Color(0xFFFBBF24);
  static const bad = Color(0xFFF87171);
  static const text = Color(0xFFF1F4FA);
  static const muted = Color(0xFF9AA3B5);

  static LinearGradient get connected => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color.lerp(primary, const Color(0xFF2F3BFF), 0.35)!, accent],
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
    final base = ThemeData.dark().textTheme.apply(fontFamily: 'Manrope', bodyColor: text, displayColor: text);
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Manrope',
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
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(54),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      textTheme: base,
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF0A1530),
        surfaceTintColor: Colors.transparent,
        indicatorColor: primary.withValues(alpha: 0.18),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            fontFamily: 'Manrope',
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w600,
            color: s.contains(WidgetState.selected) ? text : muted,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? accent : muted),
        ),
      ),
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
