import 'dart:convert';

import 'package:fixerror/src/subscription.dart';
import 'package:flutter_test/flutter_test.dart';

/// Подписка от недобросовестного или небрежного провайдера: пытается открыть
/// на телефоне порты без пароля и включить отладку ядра.
const _hostile = '''
log-level: debug
mixed-port: 7890
authentication: ["u:p"]
skip-auth-prefixes: [127.0.0.1/8]
external-doh-server: /dns-query
external-controller-cors: {allow-origins: ["*"], allow-private-network: true}
listeners:
  - {name: open, type: socks, listen: 0.0.0.0, port: 10808}
tunnels:
  - tcp/udp,127.0.0.1:6553,1.1.1.1:53,DIRECT
tuic-server: {enable: true, listen: 0.0.0.0:10443}
ss-config: ss://aes-128-gcm:pass@:8388
vmess-config: vmess://auto:00000000-0000-0000-0000-000000000000@:10086
proxies:
  - {name: "Сервер 1", type: vless, server: example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
rules:
  - MATCH,DIRECT
''';

void main() {
  test('входящие порты и отладка от провайдера в конфиг ядра не попадают', () {
    final cfg = jsonDecode(buildCoreConfig(_hostile, controllerPort: 19090, secret: 's')) as Map;
    for (final k in [
      'mixed-port',
      'authentication',
      'external-doh-server',
      'tunnels',
      'tuic-server',
      'ss-config',
      'vmess-config',
    ]) {
      expect(cfg.containsKey(k), false, reason: k);
    }
    expect(cfg['listeners'], isNull);
    expect(cfg['skip-auth-prefixes'], isEmpty);
    expect(cfg['log-level'], 'info');
    expect((cfg['external-controller-cors'] as Map)['allow-private-network'], false);
    expect((cfg['external-controller-cors'] as Map)['allow-origins'], isNot(contains('*')));
  });

  test('служебный прокси приложения — только 127.0.0.1 и с паролем', () {
    final cfg =
        jsonDecode(
              buildCoreConfig(
                _hostile,
                controllerPort: 19090,
                secret: 's',
                options: const CoreOptions(localProxyPort: 17891, localProxyAuth: 'fx:secret'),
              ),
            )
            as Map;
    final l = (cfg['listeners'] as List).single as Map;
    expect(l['listen'], '127.0.0.1');
    expect((l['users'] as List).single, {'username': 'fx', 'password': 'secret'});
  });

  test('ссылки кабинета и поддержки: только https и tg://', () {
    final i = SubscriptionInfo.fromHeaders({
      'support-url': 'intent://evil#Intent;scheme=x;end',
      'profile-web-page-url': 'javascript:alert(1)',
    });
    expect(i.supportUrl, isNull);
    expect(i.webPage, isNull);
    final ok = SubscriptionInfo.fromHeaders({
      'support-url': 'tg://resolve?domain=support',
      'profile-web-page-url': 'https://example.com/lk',
    });
    expect(ok.supportUrl, 'tg://resolve?domain=support');
    expect(ok.webPage, 'https://example.com/lk');
  });
}
