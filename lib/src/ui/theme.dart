import 'package:material_ui/material_ui.dart';

/// Шкала отступов: 4/8/12/16/24/32. Других значений в вёрстке нет.
abstract final class Sp {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;

  /// Поля страницы слева и справа.
  static const page = 16.0;
}

/// Скругления. Вложенный элемент = внешний радиус минус отступ до него,
/// чтобы углы шли параллельно (карточка 24 с полем 8 → плитка 16).
abstract final class Rad {
  static const sheet = 28.0;
  static const card = 24.0;
  static const tile = 16.0;
  static const field = 14.0;
  static const small = 10.0;
  static const pill = 999.0;
}

/// Длительности анимаций: короткие для нажатий, средние для смены
/// состояний, длинные для появления блоков. Закрытие быстрее открытия.
abstract final class Dur {
  static const press = Duration(milliseconds: 120);
  static const fast = Duration(milliseconds: 180);
  static const base = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 360);
  static const out = Curves.easeOutCubic;
  static const inOut = Curves.easeInOutCubic;
}

/// Цвета темы. Слои поверхностей отличаются тоном, а не рамками:
/// bg → surface (карточка) → raised (плитка внутри карточки) → high (нажатие, поле).
@immutable
class FxColors extends ThemeExtension<FxColors> {
  const FxColors({
    required this.dark,
    required this.bg,
    required this.surface,
    required this.raised,
    required this.high,
    required this.line,
    required this.text,
    required this.muted,
    required this.faint,
    required this.accent,
    required this.onAccent,
    required this.good,
    required this.warn,
    required this.bad,
    required this.chartDown,
    required this.chartUp,
  });

  final bool dark;
  final Color bg;
  final Color surface;
  final Color raised;
  final Color high;

  /// Тонкие разделители внутри групп, не рамки.
  final Color line;
  final Color text;
  final Color muted;
  final Color faint;
  final Color accent;
  final Color onAccent;
  final Color good;
  final Color warn;
  final Color bad;
  final Color chartDown;
  final Color chartUp;

  /// Цвет логотипа FixError: статус «подключено».
  static const brandGreen = Color(0xFF10B77A);

  static const _platinum = Color(0xFFD5D9E0);
  static const _forest = Color(0xFF1E352F);

  /// Акценты, которые можно выбрать в «Теме» (тёмная, светлая).
  static const accents = <(Color, Color)>[
    (_platinum, _forest),
    (Color(0xFF7C98FF), Color(0xFF2F4FBF)),
    (Color(0xFF5DBB94), Color(0xFF1F7A55)),
    (Color(0xFFE0A86E), Color(0xFF9A5B1E)),
    (Color(0xFFC59BEA), Color(0xFF6B3FA0)),
    (Color(0xFFE77F7F), Color(0xFFA8432F)),
  ];

  static FxColors darkTheme({bool oled = false, Color? accent}) {
    final a = accent ?? _platinum;
    return FxColors(
      dark: true,
      bg: oled ? const Color(0xFF000000) : const Color(0xFF0B0C0E),
      // OLED: строго нейтральные серые (R=G=B) и не темнее ~10 %. Почти чёрные
      // оттенки OLED-матрицы на низкой яркости показывают с зелёным налётом.
      surface: oled ? const Color(0xFF1A1A1A) : const Color(0xFF151619),
      raised: oled ? const Color(0xFF242424) : const Color(0xFF1D1F23),
      high: oled ? const Color(0xFF2E2E2E) : const Color(0xFF26292E),
      line: const Color(0x14FFFFFF),
      text: const Color(0xFFF2F2F0),
      muted: const Color(0xFF8B919A),
      faint: const Color(0xFF5A5F67),
      accent: a,
      onAccent: a.computeLuminance() > 0.4 ? const Color(0xFF0B0C0E) : Colors.white,
      good: const Color(0xFF3CCB91),
      warn: const Color(0xFFE2B865),
      bad: const Color(0xFFE58A7A),
      chartDown: a,
      chartUp: const Color(0xFF8B919A),
    );
  }

  static FxColors lightTheme({Color? accent}) {
    final a = accent ?? _forest;
    return FxColors(
      dark: false,
      bg: const Color(0xFFF2F1EC),
      surface: const Color(0xFFFFFFFF),
      raised: const Color(0xFFF6F5F1),
      high: const Color(0xFFECEBE5),
      line: const Color(0x12000000),
      text: const Color(0xFF121413),
      muted: const Color(0xFF666B68),
      faint: const Color(0xFFA3A7A4),
      accent: a,
      onAccent: a.computeLuminance() > 0.4 ? const Color(0xFF121413) : Colors.white,
      good: const Color(0xFF1F8A5B),
      warn: const Color(0xFF9A6B12),
      bad: const Color(0xFFB0472F),
      chartDown: a,
      chartUp: const Color(0xFF9AA09C),
    );
  }

  /// Задержка цветом: зелёный — быстро, жёлтый — терпимо, красный — плохо.
  Color delay(int? ms) {
    if (ms == null) return faint;
    if (ms < 200) return good;
    if (ms < 500) return warn;
    return bad;
  }

  /// Мягкая тень карточки в светлой теме (в тёмной слои видны по тону).
  List<BoxShadow> get cardShadow => dark
      ? const []
      : const [
          BoxShadow(color: Color(0x0A000000), blurRadius: 2, offset: Offset(0, 1)),
          BoxShadow(color: Color(0x08000000), blurRadius: 16, offset: Offset(0, 6)),
        ];

  @override
  FxColors copyWith() => this;

  @override
  FxColors lerp(FxColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return FxColors(
      dark: t < 0.5 ? dark : other.dark,
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      raised: l(raised, other.raised),
      high: l(high, other.high),
      line: l(line, other.line),
      text: l(text, other.text),
      muted: l(muted, other.muted),
      faint: l(faint, other.faint),
      accent: l(accent, other.accent),
      onAccent: l(onAccent, other.onAccent),
      good: l(good, other.good),
      warn: l(warn, other.warn),
      bad: l(bad, other.bad),
      chartDown: l(chartDown, other.chartDown),
      chartUp: l(chartUp, other.chartUp),
    );
  }
}

/// Шрифтовая шкала. Иерархия — весом и цветом, размеров немного.
abstract final class Tx {
  static const _f = 'Onest';
  static const _tab = [FontFeature.tabularFigures()];

  /// Крупные числа (скорость).
  static const display = TextStyle(
    fontFamily: _f,
    fontSize: 30,
    height: 1.1,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.8,
    fontFeatures: _tab,
  );

  /// Заголовок страницы.
  static const title = TextStyle(
    fontFamily: _f,
    fontSize: 26,
    height: 1.15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.6,
  );

  /// Заголовок карточки, название провайдера.
  static const headline = TextStyle(
    fontFamily: _f,
    fontSize: 18,
    height: 1.25,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );

  /// Основной текст строк и кнопок.
  static const body = TextStyle(
    fontFamily: _f,
    fontSize: 15,
    height: 1.35,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.1,
  );

  /// Текст абзацев (объявления).
  static const para = TextStyle(fontFamily: _f, fontSize: 14, height: 1.45, fontWeight: FontWeight.w400);

  /// Подписи под строками.
  static const sub = TextStyle(fontFamily: _f, fontSize: 13, height: 1.3, fontWeight: FontWeight.w400);

  /// Числа в подписях (пинг, объём).
  static const num = TextStyle(fontFamily: _f, fontSize: 13, height: 1.2, fontWeight: FontWeight.w500);

  /// Цифры одной ширины — только там, где число меняется на месте (таймер):
  /// у Onest такие цифры заметно шире, в обычном тексте выглядят разреженно.
  static const tabular = _tab;

  /// Надписи разделов: заглавные, с разрядкой.
  static const label = TextStyle(
    fontFamily: _f,
    fontSize: 11.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.9,
  );
}

extension FxContext on BuildContext {
  FxColors get fx => Theme.of(this).extension<FxColors>()!;
}

ThemeData buildTheme(FxColors c) {
  final scheme = ColorScheme(
    brightness: c.dark ? Brightness.dark : Brightness.light,
    primary: c.accent,
    onPrimary: c.onAccent,
    secondary: c.accent,
    onSecondary: c.onAccent,
    error: c.bad,
    onError: Colors.white,
    surface: c.surface,
    onSurface: c.text,
    surfaceContainerHighest: c.high,
    outline: c.line,
    outlineVariant: c.line,
  );
  final base = (c.dark ? ThemeData.dark() : ThemeData.light()).textTheme.apply(
    fontFamily: 'Onest',
    bodyColor: c.text,
    displayColor: c.text,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Onest',
    colorScheme: scheme,
    extensions: [c],
    scaffoldBackgroundColor: c.bg,
    canvasColor: c.bg,
    splashFactory: InkSparkle.constantTurbulenceSeedSplashFactory,
    splashColor: c.text.withValues(alpha: 0.06),
    highlightColor: c.text.withValues(alpha: 0.04),
    hoverColor: Colors.transparent,
    textTheme: base,
    dividerTheme: DividerThemeData(color: c.line, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.muted, size: 20),
    appBarTheme: AppBarTheme(
      backgroundColor: c.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: c.text,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: FadeForwardsPageTransitionsBuilder()},
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.surface,
      modalBackgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.high,
      dragHandleSize: const Size(36, 4),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(Rad.sheet))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rad.card)),
      titleTextStyle: Tx.headline.copyWith(color: c.text),
      contentTextStyle: Tx.para.copyWith(color: c.muted),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.raised,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: Sp.lg, vertical: 14),
      hintStyle: Tx.body.copyWith(color: c.faint),
      prefixIconColor: c.muted,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(Rad.field), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Rad.field),
        borderSide: BorderSide(color: c.accent.withValues(alpha: 0.5)),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.accent,
      selectionColor: c.accent.withValues(alpha: 0.25),
      selectionHandleColor: c.accent,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.onAccent : (c.dark ? c.muted : Colors.white),
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.accent : (c.dark ? c.high : const Color(0xFFDCDBD3)),
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
      thumbIcon: const WidgetStatePropertyAll(Icon(null)),
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.accent,
      linearTrackColor: c.high,
      circularTrackColor: Colors.transparent,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: c.high, borderRadius: BorderRadius.circular(Rad.small)),
      textStyle: Tx.sub.copyWith(color: c.text),
      waitDuration: const Duration(milliseconds: 400),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: c.dark ? c.high : c.text,
      contentTextStyle: Tx.body.copyWith(color: c.dark ? c.text : c.bg),
      behavior: SnackBarBehavior.floating,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(Sp.page, 0, Sp.page, 96),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rad.tile)),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Rad.tile)),
      textStyle: Tx.body.copyWith(color: c.text),
    ),
  );
}
