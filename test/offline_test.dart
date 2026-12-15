import 'dart:io';

import 'package:fixerror/src/core.dart';
import 'package:fixerror/src/offline.dart';
import 'package:flutter_test/flutter_test.dart';

const _yaml = '''
proxies:
  - {name: "🇩🇪 Германия", type: vless, server: de.example.org, port: 443}
  - {name: "🇸🇪 Швеция", type: hysteria2, server: se.example.org, port: 8443}
proxy-groups:
  - name: Сервер VPN
    type: select
    proxies: [Авто, "🇩🇪 Германия", "🇸🇪 Швеция"]
  - name: Авто
    type: url-test
    include-all: true
    hidden: true
  - name: Реклама
    type: select
    proxies: [REJECT, DIRECT]
''';

void main() {
  test('серверы и группы без VPN из сохранённого конфига', () {
    final c = OfflineConfig.parse(_yaml, selected: {'Сервер VPN': '🇸🇪 Швеция'});
    final main = c.proxies['Сервер VPN']!;
    expect(main.isSelector, isTrue);
    expect(main.now, '🇸🇪 Швеция');
    expect(c.proxies['Авто']!.all, ['🇩🇪 Германия', '🇸🇪 Швеция']);
    expect(c.proxies['Авто']!.hidden, isTrue);
    expect(c.proxies['Реклама']!.now, 'REJECT');
    expect(c.proxies['GLOBAL']!.all, ['Сервер VPN', 'Авто', 'Реклама']);
    expect(c.endpoints['🇸🇪 Швеция'], (host: 'se.example.org', port: 8443));
  });

  test('выбор, которого больше нет в группе, сбрасывается на первый', () {
    final c = OfflineConfig.parse(_yaml, selected: {'Сервер VPN': 'Удалённый'});
    expect(c.proxies['Сервер VPN']!.now, 'Авто');
  });

  test('битый конфиг не падает', () {
    expect(OfflineConfig.parse('- a\n- b').proxies, isEmpty);
  });

  test('страна из шаблона Remnawave: exclude-filter отсекает чужие хосты', () {
    const y = '''
proxies:
  - {name: "🇸🇪 Швеция 2", type: vless, server: a.example.org, port: 443}
  - {name: "🇫🇮 Финляндия 1", type: vless, server: b.example.org, port: 443}
  - {name: "🇩🇪 Германия 1", type: vless, server: c.example.org, port: 443}
proxy-groups:
  - name: 🇫🇮 Финляндия
    type: fallback
    proxies: ["🇸🇪 Швеция 2", "🇫🇮 Финляндия 1", "🇩🇪 Германия 1"]
    exclude-filter: '^(?!.*(Финляндия)).*\$'
  - name: Без России
    type: select
    include-all: true
    exclude-filter: 'Россия`Германия'
''';
    final c = OfflineConfig.parse(y);
    expect(c.proxies['🇫🇮 Финляндия']!.all, ['🇫🇮 Финляндия 1']);
    expect(c.proxies['🇫🇮 Финляндия']!.now, '🇫🇮 Финляндия 1');
    expect(c.proxies['Без России']!.all, ['🇸🇪 Швеция 2', '🇫🇮 Финляндия 1']);
  });

  test('после отключения автоматическая группа показывает последний реальный сервер', () {
    const y = '''
proxies:
  - {name: "A", type: vless, server: a.example.org, port: 443}
  - {name: "B", type: vless, server: b.example.org, port: 443}
proxy-groups:
  - {name: Авто, type: fallback, proxies: [A, B]}
''';
    expect(OfflineConfig.parse(y, last: {'Авто': 'B'}).proxies['Авто']!.now, 'B');
    expect(OfflineConfig.parse(y, last: {'Авто': 'Нет такого'}).proxies['Авто']!.now, 'A');
    expect(OfflineConfig.parse(y, selected: {'Авто': 'A'}, last: {'Авто': 'B'}).proxies['Авто']!.now, 'A');
  });

  test('HWID: новый берётся из id устройства, выданный раньше не меняется', () {
    final d = Directory.systemTemp.createTempSync('fxhw').path;
    expect(LocalState(d, deviceId: 'dev1').hwid, 'dev1');
    expect(LocalState(d, deviceId: 'dev2').hwid, 'dev1');
    final e = Directory.systemTemp.createTempSync('fxhw').path;
    expect(LocalState(e).hwid, hasLength(32));
  });
}
