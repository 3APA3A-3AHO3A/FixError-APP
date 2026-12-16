import 'dart:convert';

import 'package:fixerror/src/subscription.dart';
import 'package:flutter_test/flutter_test.dart';

const _sub = '''
mixed-port: 7890
tun: {enable: true, stack: system, file-descriptor: 9}
proxies:
  - {name: "Сервер 1", type: vless, server: example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
proxy-groups:
  - {name: "VPN", type: select, proxies: ["Сервер 1"]}
rules:
  - MATCH,VPN
''';

Map<String, Object?> _build(CoreOptions o) => Map<String, Object?>.from(
  jsonDecode(buildCoreConfig(_sub, controllerSocket: 'api.sock', secret: 's', options: o)) as Map,
);

void main() {
  test('Windows TUN: ядро само ставит маршруты, без дескриптора от Android', () {
    final cfg = _build(const CoreOptions(desktop: 'tun', tunV4: '172.20.0.1'));
    final tun = cfg['tun'] as Map;
    expect(tun['enable'], true);
    expect(tun['auto-route'], true);
    expect(tun['auto-detect-interface'], true);
    expect(tun['strict-route'], true);
    expect(tun.containsKey('file-descriptor'), false);
    expect(tun['inet4-address'], ['172.20.0.1/30']);
    expect(cfg['external-controller-unix'], 'api.sock');
    expect(cfg.containsKey('mixed-port'), false);
  });

  test('Windows «Системный прокси»: без TUN, свой порт только на 127.0.0.1 и без UDP', () {
    final cfg = _build(const CoreOptions(desktop: 'proxy', sysProxyPort: 23456));
    expect(cfg.containsKey('tun'), false);
    final l = (cfg['listeners'] as List).cast<Map>().singleWhere((e) => e['name'] == 'fixerror-system');
    expect(l['listen'], '127.0.0.1');
    expect(l['port'], 23456);
    expect(l['udp'], false);
    expect(cfg['allow-lan'], false);
  });

  test('Android по-прежнему получает TUN по дескриптору без маршрутов', () {
    final tun = _build(const CoreOptions())['tun'] as Map;
    expect(tun['file-descriptor'], 3);
    expect(tun['auto-route'], false);
  });
}
