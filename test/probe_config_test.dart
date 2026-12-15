import 'dart:convert';

import 'package:fixerror/src/subscription.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ядро для пинга: без TUN, правил и портов, свой порт управления', () {
    const sub = '''
mixed-port: 7890
proxies:
  - {name: A, type: vless, server: a.example, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
  - {name: Напрямую (без VPN), type: direct}
proxy-groups:
  - {name: Сервер VPN, type: select, proxies: [A, Напрямую (без VPN)]}
rule-providers:
  ru: {type: http, behavior: domain, url: https://example.com/ru.txt, path: ./ru.txt}
rules:
  - RULE-SET,ru,DIRECT
  - MATCH,Сервер VPN
dns:
  enable: true
  enhanced-mode: fake-ip
  fake-ip-filter: [rule-set:ru]
  nameserver-policy:
    rule-set:ru: https://77.88.8.8/dns-query
    "+.example.org": https://1.1.1.1/dns-query
  nameserver: [https://8.8.8.8/dns-query]
''';
    final built = buildCoreConfig(sub, controllerSocket: 'api.sock', secret: 's');
    final c = jsonDecode(probeCoreConfig(built, 'api.sock')) as Map;
    expect(c.containsKey('tun'), isFalse);
    expect(c.containsKey('rule-providers'), isFalse);
    expect(c['rules'], ['MATCH,DIRECT']);
    expect(c['external-controller'], isNull);
    expect(c['external-controller-unix'], 'api.sock');
    expect(c['secret'], 's');
    expect((c['proxies'] as List).length, 2);
    final dns = c['dns'] as Map;
    expect(dns['enhanced-mode'], 'redir-host');
    expect(dns.containsKey('fake-ip-filter'), isFalse);
    expect((dns['nameserver-policy'] as Map).keys, ['+.example.org']);
  });

  test('прокси «Внешний IP» идёт через главную группу', () {
    const sub = """
proxies:
  - {name: A, type: direct}
proxy-groups:
  - {name: Сервер VPN, type: select, proxies: [A]}
  - {name: Прочие, type: select, proxies: [A]}
""";
    final c = jsonDecode(
      buildCoreConfig(
        sub,
        controllerSocket: 'api.sock',
        secret: 's',
        options: const CoreOptions(localProxyPort: 2, localProxyAuth: 'u:p'),
      ),
    ) as Map;
    final l = (c['listeners'] as List).single as Map;
    expect(l['proxy'], 'Сервер VPN');
  });

  test('адреса TUN передаются ядру', () {
    const sub = 'proxies:\n  - {name: A, type: direct}\n';
    final c = jsonDecode(
      buildCoreConfig(
        sub,
        controllerSocket: 'api.sock',
        secret: 's',
        options: const CoreOptions(tunV4: '172.20.1.5', tunV6: 'fd12:1:2:3::1'),
      ),
    ) as Map;
    final t = c['tun'] as Map;
    expect(t['inet4-address'], ['172.20.1.5/30']);
    expect(t['inet6-address'], ['fd12:1:2:3::1/126']);
  });
}
