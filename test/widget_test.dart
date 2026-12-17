import 'dart:convert';

import 'package:fixerror/src/news.dart';
import 'package:fixerror/src/policy.dart';
import 'package:fixerror/src/subscription.dart';
import 'package:fixerror/src/ui/controller.dart';
import 'package:fixerror/src/ui/widgets.dart';
import 'package:flutter/widgets.dart' show IconData;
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
    final cfg = jsonDecode(buildCoreConfig(_sub, controllerSocket: 'api.sock', secret: 's')) as Map;
    expect(cfg['mixed-port'], isNull);
    expect(cfg['external-controller'], isNull, reason: 'никакого порта управления на 127.0.0.1');
    expect(cfg['external-controller-unix'], 'api.sock');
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
      () => buildCoreConfig('dmxlc3M6Ly8=', controllerSocket: 'api.sock', secret: 's'),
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

  test('User-Agent: FixError первым, ядро в конце', () {
    expect(userAgent('Android'), startsWith('FixError/'));
    expect(userAgent('Android'), contains('(Android'));
    expect(userAgent('Android'), contains(' mihomo/'));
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
    expect(seen.first, startsWith('/abc FixError/'));
  });

  test('подписка только по https и не больше лимита', () async {
    var calls = 0;
    final ok = MockClient((req) async {
      calls++;
      return http.Response.bytes(utf8.encode(_sub), 200);
    });
    await expectLater(
      fetchSubscription(Uri.parse('http://sub.example/abc'), hwid: 'h', os: 'Android', client: ok),
      throwsA(isA<SubscriptionException>()),
    );
    expect(calls, 0);
    final big = MockClient((req) async => http.Response.bytes(List.filled(maxSubscriptionBytes + 1, 0x61), 200));
    await expectLater(
      fetchSubscription(Uri.parse('https://sub.example/abc'), hwid: 'h', os: 'Android', client: big),
      throwsA(isA<SubscriptionException>()),
    );
    expect(AppController.subscriptionFromLink('fixerror://install-config?url=http%3A%2F%2Fsub.example%2Fa'), isNull);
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

  test('заголовки провайдера fixerror-*', () {
    final i = SubscriptionInfo.fromHeaders({
      'fixerror-brand-name': 'base64:${base64.encode(utf8.encode('Мой VPN'))}',
      'fixerror-brand-color': '#8B5CF6',
      'fixerror-brand-logo': 'http://insecure.example/logo.svg',
      'fixerror-split-mode': 'exclude',
      'fixerror-split-apps': 'ru.sberbankmobile, ru.gosuslugi.pos, not a package',
      'fixerror-lock': 'split, servers, unknown',
      'fixerror-hide': 'connections',
      'fixerror-auto-connect': 'true',
      'fixerror-announce-color': 'warning',
    });
    final p = i.policy;
    expect(p.brandName, 'Мой VPN');
    expect(p.brandColor?.toARGB32(), 0xFF8B5CF6);
    expect(p.brandLogo, isNull, reason: 'только https');
    expect(p.splitMode, 'exclude');
    expect(p.splitApps, ['ru.sberbankmobile', 'ru.gosuslugi.pos']);
    expect(p.lock, {'split', 'servers'});
    expect(p.hidden('connections'), isTrue);
    expect(p.autoConnect, isTrue);
    expect(p.announceColor, 'warning');
    final back = ProviderPolicy.fromJson(p.toJson());
    expect(back.lock, p.lock);
    expect(back.brandColor, p.brandColor);
  });

  test('настройки ядра из приложения', () {
    final cfg = jsonDecode(
      buildCoreConfig(
        _sub,
        controllerSocket: 'api.sock',
        secret: 's',
        options: const CoreOptions(
          mode: 'global',
          stack: 'system',
          dns: ['https://9.9.9.9/dns-query'],
          localProxyPort: 17891,
          localProxyAuth: 'fx:secret',
        ),
      ),
    ) as Map;
    expect(cfg['mode'], 'global');
    expect((cfg['tun'] as Map)['stack'], 'system');
    expect((cfg['dns'] as Map)['nameserver'], ['https://9.9.9.9/dns-query']);
    final l = (cfg['listeners'] as List).cast<Map>().single;
    expect(l['listen'], '127.0.0.1');
    expect(l['port'], 17891);
    expect(cfg['skip-auth-prefixes'], isEmpty, reason: 'локальный прокси только с паролем');
  });

  test('кнопки, пополнение и объявления провайдера', () {
    final news = jsonEncode([
      {'title': 'Работы', 'text': 'Ночью', 'date': 1765700000, 'level': 'warning'},
      {'text': 'Без заголовка', 'url': 'http://insecure.example'},
    ]);
    final p = SubscriptionInfo.fromHeaders({
      'fixerror-buttons': jsonEncode([
        {'text': 'Канал', 'url': 'tg://resolve?domain=x', 'icon': 'radio'},
        {'text': 'Плохая', 'url': 'javascript:alert(1)'},
      ]),
      'fixerror-topup-days': '3',
      'fixerror-topup-url': 'https://example.org/pay',
      'fixerror-news': 'base64:${base64.encode(utf8.encode(news))}',
      'fixerror-lock': 'mode, dns',
    }).policy;
    expect(p.buttons.map((b) => b.text), ['Канал']);
    expect(p.topupDays, 3);
    expect(p.topupUrl, 'https://example.org/pay');
    expect(p.lock, {'mode', 'dns'});
    expect(p.news.length, 2);
    expect(p.news.first.level, 'warning');
    expect(p.news.first.date?.year, 2025);
    expect(p.news.last.title, 'Без заголовка');
    expect(p.news.last.url, isNull, reason: 'только https и tg');
    final back = ProviderPolicy.fromJson(jsonDecode(jsonEncode(p.toJson())) as Map);
    expect(back.news.first.id, p.news.first.id);
    expect(NewsItem.parseList(jsonEncode(List.filled(30, {'title': 'x'}))).length, 20);
  });

  test('совместимые заголовки Happ и FlClashX', () {
    final p = SubscriptionInfo.fromHeaders({
      'flclashx-servicename': 'Other VPN',
      'flclashx-hex': 'FF5733:vibrant',
      'flclashx-serverinfo': 'Proxy',
      'sub-expire-button-link': 'https://example.org/renew',
      'subscription-autoconnect': '1',
      'check-url-via-proxy': 'https://cp.cloudflare.com/generate_204',
      'per-app-proxy-mode': 'on',
      'per-app-proxy-list-invert': 'ru.sberbankmobile,ru.gosuslugi.pos',
    }).policy;
    expect(p.brandName, 'Other VPN');
    expect(p.brandColor?.toARGB32(), 0xFFFF5733);
    expect(p.mainGroup, 'Proxy');
    expect(p.renewUrl, 'https://example.org/renew');
    expect(p.autoConnect, isTrue);
    expect(p.pingUrl, 'https://cp.cloudflare.com/generate_204');
    expect(p.splitMode, 'exclude');
    expect(p.splitApps, ['ru.sberbankmobile', 'ru.gosuslugi.pos']);
    final own = SubscriptionInfo.fromHeaders({
      'fixerror-brand-name': 'Мой',
      'flclashx-servicename': 'Other',
      'per-app-proxy-list': 'org.telegram.messenger',
    }).policy;
    expect(own.brandName, 'Мой', reason: 'свой заголовок важнее совместимого');
    expect(own.splitMode, 'only');
  });

  test('кнопки провайдера: одна ссылка — одна кнопка', () {
    final l = dedupeLinks(const [
      ProviderLink('Кабинет', 'https://example.org/lk', IconData(1)),
      ProviderLink('Личный кабинет', 'http://www.example.org/lk/', IconData(2)),
      ProviderLink('Канал', 'https://t.me/x', IconData(3)),
      ProviderLink('канал', 'https://t.me/y', IconData(4)),
    ]);
    expect(l.map((e) => e.text), ['Кабинет', 'Канал']);
  });

  test('svgIsMono: флаг цветной, иконка одноцветная', () {
    expect(svgIsMono('<svg><path fill="#000" d=""/><path fill="#000" d=""/></svg>'), isTrue);
    expect(svgIsMono('<svg><path stroke="currentColor" fill="none"/></svg>'), isTrue);
    expect(svgIsMono('<svg><rect fill="#fff"/><rect fill="#0039a6"/><rect fill="#d52b1e"/></svg>'), isFalse);
  });
}
