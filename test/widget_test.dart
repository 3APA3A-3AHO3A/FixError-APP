import 'dart:convert';

import 'package:fixerror/src/subscription.dart';
import 'package:fixerror/src/ui/controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:flutter_test/flutter_test.dart';

const _sub = '''
mixed-port: 7890
external-controller: 0.0.0.0:9090
dns:
  enable: false
  listen: 0.0.0.0:53
  nameserver: [1.1.1.1]
proxies:
  - {name: "Сервер 1", type: vless, server: example.com, port: 443, uuid: 00000000-0000-0000-0000-000000000000}
proxy-groups:
  - {name: Выбор, type: select, proxies: ["Сервер 1"]}
rules:
  - MATCH,Выбор
''';

void main() {
  test('конфиг ядра: TUN по дескриптору, управление только локально', () {
    final cfg = jsonDecode(buildCoreConfig(_sub, controllerPort: 19090, secret: 's')) as Map;
    expect(cfg['mixed-port'], isNull);
    expect(cfg['external-controller'], '127.0.0.1:19090');
    expect(cfg['secret'], 's');
    expect(cfg['allow-lan'], false);
    expect((cfg['tun'] as Map)['file-descriptor'], 3);
    expect((cfg['dns'] as Map)['enable'], true);
    expect((cfg['dns'] as Map).containsKey('listen'), false);
    expect((cfg['dns'] as Map)['nameserver'], ['1.1.1.1']);
    expect((cfg['proxies'] as List).first['name'], 'Сервер 1');
  });

  test('подписка без серверов mihomo отклоняется', () {
    expect(
      () => buildCoreConfig('dmxlc3M6Ly8=', controllerPort: 1, secret: 's'),
      throwsA(isA<SubscriptionException>()),
    );
  });

  test('заголовки подписки', () {
    final info = SubscriptionInfo.fromHeaders({
      'profile-title': 'base64:${base64.encode(utf8.encode('Мой VPN\nописание'))}',
      'subscription-userinfo': 'upload=1; download=2; total=10; expire=1800000000',
      'announce': 'привет',
    });
    expect(info.title, 'Мой VPN');
    expect(info.used, 3);
    expect(info.total, 10);
    expect(info.expire, DateTime.fromMillisecondsSinceEpoch(1800000000000, isUtc: true));
    expect(info.announce, 'привет');
  });

  test('User-Agent начинается с mihomo/', () {
    expect(userAgent('Android'), startsWith('mihomo/'));
    expect(userAgent('Android'), contains('FixError/'));
  });

  test('адрес /mihomo', () {
    expect(mihomoPathUrl(Uri.parse('https://sub.example/abc'))!.toString(), 'https://sub.example/abc/mihomo');
    expect(mihomoPathUrl(Uri.parse('https://sub.example/abc/mihomo')), isNull);
  });

  test('запасной адрес /mihomo, если панель отдала base64', () async {
    final seen = <String>[];
    final client = MockClient((req) async {
      seen.add('${req.url.path} ${req.headers['User-Agent']}');
      return req.url.path.endsWith('/mihomo')
          ? http.Response.bytes(utf8.encode(_sub), 200)
          : http.Response('dmxlc3M6Ly8=', 200);
    });
    final sub = await fetchSubscription(Uri.parse('https://sub.example/abc'), hwid: 'h', os: 'Android', client: client);
    expect(looksLikeMihomo(sub.body), isTrue);
    expect(seen.length, 2);
    expect(seen.first, startsWith('/abc mihomo/'));
  });

  test('ссылки импорта подписки', () {
    const sub = 'https://sub.example.org/abc';
    final enc = Uri.encodeQueryComponent(sub);
    expect(AppController.subscriptionFromLink('fixerror://install-config?url=$enc'), sub);
    expect(AppController.subscriptionFromLink('clash://install-config?url=$enc&name=x'), sub);
    expect(AppController.subscriptionFromLink('clashmeta://install-config?url=$enc'), sub);
    expect(AppController.subscriptionFromLink('fixerror://install-config?url=file%3A%2F%2Fx'), isNull);
    expect(AppController.subscriptionFromLink('fixerror://install-config'), isNull);
  });

  test('заголовки автообновления и кабинета', () {
    final i = SubscriptionInfo.fromHeaders({
      'profile-update-interval': '6',
      'profile-web-page-url': 'https://example.org/lk',
    });
    expect(i.updateHours, 6);
    expect(i.webPage, 'https://example.org/lk');
    final back = SubscriptionInfo.fromJson(i.toJson());
    expect(back.updateHours, 6);
    expect(back.updatedAt, isNotNull);
  });
}
