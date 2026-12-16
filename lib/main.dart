import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'src/desktop.dart';
import 'src/tls.dart';
import 'src/ui/controller.dart';
import 'src/ui/home_page.dart';
import 'src/ui/theme.dart';

void main([List<String> args = const []]) {
  // Контроллер обращается к платформе ещё до runApp: без привязки каналы недоступны
  // и запуск обрывается на чёрном экране.
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final (pkg, file) in [('Onest', 'Onest-OFL.txt'), ('Lucide', 'Lucide-LICENSE.txt')]) {
      yield LicenseEntryWithLineBreaks([pkg], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
  if (Platform.isWindows) {
    DesktopCore.setArgs(args);
    installBundledRoots();
  }
  final app = Platform.isAndroid || Platform.isWindows ? (AppController()..init()) : null;
  if (app != null && Platform.isWindows) _bindDesktop(app);
  runApp(FixErrorApp(app: app));
}

/// Windows: трей показывает состояние VPN, из его меню можно подключиться
/// и выйти. Закрытие окна только прячет его в трей (windows/runner).
void _bindDesktop(AppController app) {
  DesktopCore.onTray((action) {
    switch (action) {
      case 'toggle':
        unawaited(app.toggle());
      case 'quit':
        unawaited(DesktopCore.quit());
    }
  });
  void sync() {
    final p = app.power;
    unawaited(
      DesktopCore.setTray(
        connected: p == 'on',
        busy: p == 'connecting',
        tip: switch (p) {
          'on' => 'FixError: подключено',
          'connecting' => 'FixError: подключение…',
          _ => 'FixError: отключено',
        },
      ),
    );
  }

  app.addListener(sync);
  sync();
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
          builder: (context, child) {
            // Заголовок окна Windows — в цвет темы приложения.
            if (Platform.isWindows) {
              unawaited(DesktopCore.setDarkTitle(Theme.of(context).brightness == Brightness.dark));
            }
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: !a.animations),
              child: child!,
            );
          },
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
