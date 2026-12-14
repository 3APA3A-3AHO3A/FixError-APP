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
}
