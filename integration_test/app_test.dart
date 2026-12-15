// Проверка на эмуляторе: настоящее приложение, подписка с заглушки
// tool/ci/fake_provider.py (на компьютере, для эмулятора это 10.0.2.2).
import 'package:fixerror/main.dart' as app;
import 'package:fixerror/src/ui/home_page.dart';
import 'package:fixerror/src/ui/servers.dart';
import 'package:fixerror/src/ui/settings_page.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

const _sub = String.fromEnvironment('FX_SUB', defaultValue: 'http://10.0.2.2:8765/sub');

Future<void> _until(WidgetTester t, Finder f, {Duration timeout = const Duration(seconds: 30)}) async {
  final end = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 200));
    if (f.evaluate().isNotEmpty) return;
  }
  fail('не дождались: $f');
}

/// Насколько видна вкладка: прозрачность её AnimatedOpacity.
double _opacity(WidgetTester t, Type tab) => t
    .renderObject<RenderAnimatedOpacity>(
      find.ancestor(of: find.byType(tab), matching: find.byType(AnimatedOpacity)).first,
    )
    .opacity
    .value;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('подписка, вкладки, группы, кнопки провайдера', (t) async {
    app.main();
    await binding.convertFlutterSurfaceToImage();
    await _until(t, find.text('Вставить из буфера'));
    await t.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('01-onboarding');

    // Ссылка только добавляет подписку, подключения нет.
    await t.enterText(find.byType(TextField), _sub);
    await t.testTextInput.receiveAction(TextInputAction.go);
    await _until(t, find.text('Проверка CI'));
    await t.pump(const Duration(seconds: 2));
    expect(find.text('Не подключено'), findsWidgets);
    await binding.takeScreenshot('02-home');

    // Кнопки провайдера: «Личный кабинет» с той же ссылкой, что «Кабинет», не появляется.
    expect(find.text('Кабинет'), findsOneWidget);
    expect(find.text('Личный кабинет'), findsNothing);
    expect(find.text('Поддержка'), findsOneWidget);

    // Вкладки: после переключения прежняя полностью прозрачна.
    await t.tap(find.text('Серверы').last);
    await t.pump(const Duration(seconds: 1));
    expect(_opacity(t, HomeTab), 0);
    expect(_opacity(t, ServersTab), 1);
    await binding.takeScreenshot('03-servers');

    // Группы свёрнуты: серверов страны в сетке не видно.
    expect(find.text('Финляндия 1'), findsNothing);
    await t.tap(find.text('Сервер VPN').first);
    await t.pump(const Duration(seconds: 1));
    await binding.takeScreenshot('04-servers-open');
    // Под «Финляндией» финский сервер, а не чужой (exclude-filter шаблона).
    expect(find.text('Финляндия 1'), findsWidgets);

    await t.tap(find.text('Настройки').last);
    await t.pump(const Duration(seconds: 1));
    expect(_opacity(t, ServersTab), 0);
    expect(_opacity(t, SettingsTab), 1);
    await binding.takeScreenshot('05-settings');

    await t.tap(find.text('Главная').last);
    await t.pump(const Duration(seconds: 1));
    expect(_opacity(t, SettingsTab), 0);
    await binding.takeScreenshot('06-home-again');
  });
}
