import 'package:fixerror/src/core.dart';
import 'package:fixerror/src/net_stats.dart';
import 'package:flutter_test/flutter_test.dart';

Conn _c(
  String id,
  String domain,
  int up,
  int down,
  List<String> chains, {
  String ip = '93.184.216.34',
  String remote = '',
}) => Conn(
  id: id,
  host: domain,
  network: 'tcp',
  chains: chains,
  rule: 'RuleSet',
  payload: 'Прочие сайты',
  up: up,
  down: down,
  start: DateTime(2026),
  domain: domain,
  ip: ip,
  remote: remote,
);

void main() {
  test('siteOf складывает поддомены', () {
    expect(siteOf('rr3.sn-abc.googlevideo.com'), 'googlevideo.com');
    expect(siteOf('news.bbc.co.uk'), 'bbc.co.uk');
    expect(siteOf('ya.ru'), 'ya.ru');
  });

  test('isPublicV4 отсекает частные и fake-ip', () {
    expect(isPublicV4('8.8.8.8'), isTrue);
    expect(isPublicV4('10.0.0.1'), isFalse);
    expect(isPublicV4('192.168.1.1'), isFalse);
    expect(isPublicV4('100.64.0.1'), isFalse);
    expect(isPublicV4('198.18.0.5'), isFalse);
  });

  test('ingest считает разницу байтов и делит VPN/напрямую', () {
    final s = NetStats()..reset(DateTime(2026));
    s.ingest([
      _c('1', 'a.example.com', 10, 100, ['🇩🇪 Германия 1', 'Сервер VPN']),
      _c('2', 'vk.com', 5, 50, ['DIRECT']),
    ]);
    s.ingest([
      _c('1', 'a.example.com', 20, 300, ['🇩🇪 Германия 1', 'Сервер VPN']),
      _c('3', 'b.example.com', 0, 10, ['🇩🇪 Германия 1', 'Сервер VPN']),
    ]);
    final ex = s.sites['example.com']!;
    expect(ex.bytes, 330);
    expect(ex.conns, 2);
    expect(ex.viaVpn, isTrue);
    expect(s.vpnBytes, 330);
    expect(s.directBytes, 55);
    expect(s.top().first.host, 'example.com');

    ex.country = 'de';
    s.sites['vk.com']!.country = 'ru';
    final cs = s.countries();
    expect(cs.map((c) => c.code), ['de', 'ru']);
    expect(cs.first.vpnBytes, 330);
  });

  test('прямое соединение с fake-ip берёт адрес из remoteDestination', () {
    final s = NetStats()..reset(DateTime(2026));
    s.ingest([
      _c('1', 'ya.ru', 1, 10, ['DIRECT'], ip: '198.18.0.7', remote: '77.88.44.242'),
      _c('2', 'x.com', 1, 10, ['🇩🇪 Германия 1'], ip: '198.18.0.8', remote: '203.0.113.9'),
    ]);
    expect(s.sites['ya.ru']!.ips, {'77.88.44.242'});
    expect(s.sites['x.com']!.ips, isEmpty);
    expect(
      Conn.fromJson({
        'id': '1',
        'metadata': {'remoteDestination': '77.88.44.242:443'},
      }).remote,
      '77.88.44.242',
    );
  });

  test('подпись составного правила без сырого выражения', () {
    expect(ruleLabelOf('AND', '((RuleSet,cloudflare),(NETWORK,UDP))'), 'cloudflare · UDP');
    expect(ruleLabelOf('OR', '((DOMAIN,a.com),(DOMAIN,b.com))'), 'a.com или b.com');
    expect(ruleLabelOf('NOT', '((GEOIP,RU))'), 'не RU');
    expect(ruleLabelOf('GEOSITE', 'youtube'), 'youtube');
    expect(ruleLabelOf('Match', ''), 'Match');
  });
}
