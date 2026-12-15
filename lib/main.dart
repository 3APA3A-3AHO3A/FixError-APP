import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/ui/controller.dart';
import 'src/ui/home_page.dart';
import 'src/ui/theme.dart';

void main() {
  // Контроллер обращается к платформе ещё до runApp: без привязки каналы недоступны
  // и запуск обрывается на чёрном экране.
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (pkg, file) in [('Inter', 'Inter-OFL.txt'), ('Lucide', 'Lucide-LICENSE.txt')]) {
      yield LicenseEntryWithLineBreaks([pkg], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
  runApp(FixErrorApp(app: Platform.isAndroid ? (AppController()..init()) : null));
}

class FixErrorApp extends StatelessWidget {
  const FixErrorApp({super.key, required this.app, this.home});
  final AppController? app;

  /// Для предпросмотра: свой экран вместо главного.
  final Widget? home;

  @override
  Widget build(BuildContext context) {
    final a = app;
    if (a == null) {
      return MaterialApp(
        title: 'FixError',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(FxColors.darkTheme()),
        home: const _NotYet(),
      );
    }
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final (dark, light) = accentsFor(a);
        return MaterialApp(
          title: 'FixError',
          debugShowCheckedModeBanner: false,
          theme: _theme('l$light', () => FxColors.lightTheme(accent: light)),
          darkTheme: _theme('d${a.oled}$dark', () => FxColors.darkTheme(oled: a.oled, accent: dark)),
          themeMode: switch (a.themeMode) {
            'light' => ThemeMode.light,
            'system' => ThemeMode.system,
            _ => ThemeMode.dark,
          },
          themeAnimationDuration: Dur.slow,
          themeAnimationCurve: Dur.inOut,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: !a.animations),
            child: child!,
          ),
          home: home ?? HomePage(app: a),
        );
      },
    );
  }
}

/// Тема строится один раз на сочетание настроек. Иначе каждое обновление
/// контроллера (раз в секунду при подключении) давало новую ThemeData,
/// AnimatedTheme принимал её за смену темы и перерисовывал всё приложение.
final _themes = <String, ThemeData>{};
ThemeData _theme(String key, FxColors Function() colors) => _themes.putIfAbsent(key, () => buildTheme(colors()));

/// Акцент для тёмной и светлой темы: выбор человека, иначе цвет
/// провайдера (если не отключён), иначе платина и лесной зелёный.
(Color?, Color?) accentsFor(AppController a) {
  final own = a.accent;
  if (own != null) {
    final pair = FxColors.accents.where((p) => p.$1.toARGB32() == own).firstOrNull;
    return (pair?.$1, pair?.$2);
  }
  final brand = a.providerColor ? a.policy.brandColor : null;
  if (brand != null) {
    final hsl = HSLColor.fromColor(brand);
    return (
      hsl.withLightness(hsl.lightness.clamp(0.62, 0.78)).toColor(),
      hsl.withLightness(hsl.lightness.clamp(0.25, 0.38)).toColor(),
    );
  }
  return (null, null);
}

class _NotYet extends StatelessWidget {
  const _NotYet();
  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('Версия для этой системы скоро появится.')));
}
