import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:yaml/yaml.dart';

import 'policy.dart';
import 'update.dart' show appBuild;

/// Версия ядра, которую приложение называет провайдеру в User-Agent.
const coreVersion = '1.19.35';
const appVersion = String.fromEnvironment('FX_VERSION', defaultValue: '0.1.0');

/// User-Agent подписки: `FixError/0.1.0 (Android; build 127) mihomo/1.19.35`.
/// Своё имя первым — так приложение видно в панели и админках. Ядро в конце:
/// правила панелей, которые ищут `mihomo` в строке, по-прежнему отдают
/// шаблон mihomo; если панель всё же вернула base64, приложение само берёт
/// адрес `…/mihomo` (см. [mihomoPathUrl]).
String userAgent(String os) =>
    'FixError/$appVersion ($os${appBuild > 0 ? '; build $appBuild' : ''}) mihomo/$coreVersion';

/// Сведения о подписке из заголовков ответа (Remnawave и другие панели).
class SubscriptionInfo {
  SubscriptionInfo({
    this.title,
    this.upload = 0,
    this.download = 0,
    this.total = 0,
    this.expire,
    this.supportUrl,
    this.announce,
    this.updateHours,
    this.webPage,
    this.updatedAt,
    this.policy = const ProviderPolicy(),
  });

  final String? title;
  final int upload;
  final int download;
  final int total;
  final DateTime? expire;
  final String? supportUrl;
  final String? announce;

  /// Интервал автообновления подписки в часах (profile-update-interval).
  final int? updateHours;

  /// Личный кабинет провайдера (profile-web-page-url).
  final String? webPage;

  /// Когда подписка была получена.
  final DateTime? updatedAt;

  /// Настройки и запреты провайдера (заголовки fixerror-*).
  final ProviderPolicy policy;

  int get used => upload + download;

  Map<String, Object?> toJson() => {
    'title': title,
    'upload': upload,
    'download': download,
    'total': total,
    'expire': expire?.millisecondsSinceEpoch,
    'supportUrl': supportUrl,
    'announce': announce,
    'updateHours': updateHours,
    'webPage': webPage,
    'updatedAt': updatedAt?.millisecondsSinceEpoch,
    'policy': policy.toJson(),
  };

  factory SubscriptionInfo.fromJson(Map j) => SubscriptionInfo(
    title: j['title'] as String?,
    upload: (j['upload'] as num?)?.toInt() ?? 0,
    download: (j['download'] as num?)?.toInt() ?? 0,
    total: (j['total'] as num?)?.toInt() ?? 0,
    expire: j['expire'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['expire'] as num).toInt(), isUtc: true),
    supportUrl: j['supportUrl'] as String?,
    announce: j['announce'] as String?,
    updateHours: (j['updateHours'] as num?)?.toInt(),
    webPage: j['webPage'] as String?,
    updatedAt: j['updatedAt'] == null ? null : DateTime.fromMillisecondsSinceEpoch((j['updatedAt'] as num).toInt()),

    policy: j['policy'] is Map ? ProviderPolicy.fromJson(j['policy'] as Map) : const ProviderPolicy(),
  );

  factory SubscriptionInfo.fromHeaders(Map<String, String> headers) {
    String? h(String name) {
      final v = headers[name];
      return v == null || v.isEmpty ? null : decodeHeaderValue(v);
    }

    final usage = <String, int>{};
    for (final part in (headers['subscription-userinfo'] ?? '').split(';')) {
      final kv = part.split('=');
      if (kv.length == 2) {
        final n = int.tryParse(kv[1].trim());
        if (n != null) usage[kv[0].trim()] = n;
      }
    }
    final exp = usage['expire'];
    return SubscriptionInfo(
      title: h('profile-title')?.split('\n').first,
      upload: usage['upload'] ?? 0,
      download: usage['download'] ?? 0,
      total: usage['total'] ?? 0,
      expire: exp == null || exp == 0 ? null : DateTime.fromMillisecondsSinceEpoch(exp * 1000, isUtc: true),
      // Открываются кнопками: только https и tg://, не произвольные схемы.
      supportUrl: buttonUrl(h('support-url')),
      announce: h('announce'),
      updateHours: int.tryParse(headers['profile-update-interval']?.trim() ?? ''),
      webPage: buttonUrl(h('profile-web-page-url')),
      updatedAt: DateTime.now(),
      policy: ProviderPolicy.fromHeaders(headers, decodeHeaderValue),
    );
  }
}

/// Значение заголовка: `base64:...` раскодируется (так передают кириллицу).
String decodeHeaderValue(String value) {
  const prefix = 'base64:';
  if (!value.startsWith(prefix)) return value;
  try {
    return utf8.decode(base64.decode(base64.normalize(value.substring(prefix.length))));
  } on FormatException {
    return value;
  }
}

class Subscription {
  Subscription(this.body, this.info);
  final String body;
  final SubscriptionInfo info;
}

/// Загружает подписку. Если панель отдала не mihomo (например, base64 со
/// ссылками), пробует адрес с `/mihomo` на конце: так Remnawave отдаёт
/// шаблон mihomo независимо от правил ответа, если это не отключено.
Future<Subscription> fetchSubscription(Uri url, {required String hwid, required String os, http.Client? client}) async {
  // В запросе HWID, а в ссылке ключ доступа: по открытому http не отправляем.
  if (!subscriptionSchemeOk(url)) throw SubscriptionException('нужна ссылка https://');
  final first = await _fetch(url, hwid: hwid, os: os, client: client);
  if (looksLikeMihomo(first.body)) return first;
  final alt = mihomoPathUrl(url);
  if (alt == null) return first;
  try {
    final second = await _fetch(alt, hwid: hwid, os: os, client: client);
    if (looksLikeMihomo(second.body)) return second;
  } on SubscriptionException {
    // остаётся первый ответ
  }
  return first;
}

/// Адрес подписки с `/mihomo` на конце, или null, если он уже такой.
Uri? mihomoPathUrl(Uri url) {
  final segs = url.pathSegments.where((s) => s.isNotEmpty).toList();
  if (segs.isEmpty || segs.last == 'mihomo') return null;
  return url.replace(pathSegments: [...segs, 'mihomo']);
}

/// Похоже ли тело ответа на конфиг mihomo с серверами.
bool looksLikeMihomo(String body) {
  try {
    final doc = loadYaml(body);
    return doc is YamlMap && (doc['proxies'] is YamlList || doc['proxy-providers'] is YamlMap);
  } on YamlException {
    return false;
  }
}

/// http:// разрешён только в тестовой сборке CI (локальный сервер подписки на эмуляторе).
const allowHttpForTests = bool.fromEnvironment('FX_ALLOW_HTTP');

bool subscriptionSchemeOk(Uri u) => u.isScheme('https') || (allowHttpForTests && u.isScheme('http'));

/// Больше этого подписка не бывает (обычная — десятки КБ); защищает память.
const maxSubscriptionBytes = 16 << 20;

/// Заголовки запроса подписки: так же их шлёт и фоновая проверка.
Map<String, String> requestHeaders({required String hwid, required String os}) => {
  'User-Agent': userAgent(os),
  'Accept': '*/*',
  'x-hwid': hwid,
  'x-device-os': os,
  'x-app-version': appVersion,
};

Future<Subscription> _fetch(Uri url, {required String hwid, required String os, http.Client? client}) async {
  final c = client ?? http.Client();
  try {
    final r = await c
        .get(
          url,
          headers: requestHeaders(hwid: hwid, os: os),
        )
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) {
      throw SubscriptionException('провайдер ответил ${r.statusCode}');
    }
    if (r.bodyBytes.length > maxSubscriptionBytes) throw SubscriptionException('подписка слишком большая');
    return Subscription(utf8.decode(r.bodyBytes), SubscriptionInfo.fromHeaders(r.headers));
  } finally {
    if (client == null) c.close();
  }
}

class SubscriptionException implements Exception {
  SubscriptionException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Собирает конфиг ядра из ответа провайдера: всё от провайдера оставляем,
/// поверх ставим то, что задаёт приложение (TUN через дескриптор, управление
/// только с 127.0.0.1, без открытых портов). Результат — JSON, он же
/// корректный YAML, поэтому ядро читает его как обычный config.yaml.
/// Настройки ядра из раздела «Общие». null — как в шаблоне провайдера.
class CoreOptions {
  const CoreOptions({
    this.mode,
    this.ipv6,
    this.stack,
    this.sniffer,
    this.dns,
    this.lan = false,
    this.lanPort = 7890,
    this.lanAuth,
    this.localProxyPort,
    this.localProxyAuth,
    this.geoAutoUpdate,
    this.geoUpdateHours = 24,
    this.exitProxy,
    this.tunV4,
    this.tunV6,
    this.desktop,
    this.sysProxyPort,
  });

  /// Только на ПК: tun — весь трафик компьютера через TUN-адаптер (ядро само
  /// ставит маршруты), proxy — системный прокси без TUN. null — Android.
  final String? desktop;

  /// Порт системного прокси (режим proxy), только 127.0.0.1.
  final int? sysProxyPort;

  /// Через какую группу идёт служебный прокси приложения (внешний IP): та же,
  /// что на главной. Иначе запрос шёл по правилам подписки и мог уйти через
  /// другой сервер, и под «LTE 1» показывался IP Финляндии.
  final String? exitProxy;

  /// rule, global, direct.
  final String? mode;
  final bool? ipv6;

  /// gvisor, system, mixed.
  final String? stack;
  final bool? sniffer;

  /// Свои DNS-серверы (DoH), null — как у провайдера.
  final List<String>? dns;

  /// Прокси для других устройств в локальной сети, без пароля.
  final bool lan;
  final int lanPort;

  /// Логин:пароль прокси для локальной сети; null — без пароля.
  final String? lanAuth;

  /// Служебный прокси для самого приложения (внешний IP): только 127.0.0.1, с паролем.
  final int? localProxyPort;
  final String? localProxyAuth;
  final bool? geoAutoUpdate;
  final int geoUpdateHours;

  /// Адреса интерфейса TUN (как их выставила служба VPN), без маски.
  final String? tunV4;
  final String? tunV6;
}

/// Готовые DNS-серверы для раздела «Общие».
const dnsPresets = <String, List<String>>{
  'Cloudflare': ['https://1.1.1.1/dns-query', 'https://1.0.0.1/dns-query'],
  'Google': ['https://8.8.8.8/dns-query', 'https://8.8.4.4/dns-query'],
  'Quad9': ['https://9.9.9.9/dns-query', 'https://149.112.112.112/dns-query'],
};

String buildCoreConfig(
  String body, {
  required String controllerSocket,
  required String secret,
  CoreOptions options = const CoreOptions(),
}) {
  final Object? doc;
  try {
    doc = loadYaml(body);
  } on YamlException {
    throw SubscriptionException('подписка не в формате mihomo (YAML)');
  }
  if (doc is! YamlMap || doc['proxies'] is! YamlList && doc['proxy-providers'] is! YamlMap) {
    throw SubscriptionException('в подписке нет серверов в формате mihomo: нужно правило ответа панели для mihomo');
  }
  final cfg = Map<String, Object?>.from(_plain(doc) as Map);

  for (final k in [
    'port',
    'socks-port',
    'redir-port',
    'tproxy-port',
    'mixed-port',
    'external-ui',
    'external-ui-url',
    'external-controller-tls',
    'external-controller-unix',
    'external-controller-pipe',
    // Входящие от провайдера: открыли бы на телефоне порты без пароля, через
    // которые любое приложение узнаёт адрес сервера VPN или видит, что VPN включён.
    'listeners',
    'tunnels',
    'tuic-server',
    'ss-config',
    'vmess-config',
    'authentication',
    'skip-auth-prefixes',
    // DoH-сервер на порту управления работает без секрета.
    'external-doh-server',
    // Только для Linux с root; приложению не нужны.
    'iptables',
    'ebpf',
  ]) {
    cfg.remove(k);
  }
  cfg['allow-lan'] = false;
  cfg['bind-address'] = '127.0.0.1';
  final o = options;
  final listeners = <Object?>[];
  // Служебный прокси приложения (внешний IP) есть, только пока он нужен
  // (тумблер «Внешний IP»), на случайном порту и с паролем. UDP выключен:
  // в SOCKS5 он работает без пароля, и через него любое приложение узнало бы
  // адрес сервера VPN.
  if (o.localProxyPort != null && o.localProxyAuth != null) {
    listeners.add({
      'name': 'fixerror-app',
      'type': 'mixed',
      'listen': '127.0.0.1',
      'port': o.localProxyPort,
      'udp': false,
      'proxy': ?(o.exitProxy ?? _firstGroup(cfg)),
      'users': [_user(o.localProxyAuth!)],
    });
  }
  // Иначе 127.0.0.1 пропускается без пароля и прокси доступен любому приложению.
  cfg['skip-auth-prefixes'] = <String>[];
  if (o.lan) {
    // С паролем: без него любое приложение на телефоне узнаёт через этот порт
    // адрес сервера VPN. UDP выключен по той же причине.
    listeners.add({
      'name': 'fixerror-lan',
      'type': 'mixed',
      'listen': '0.0.0.0',
      'port': o.lanPort,
      'udp': false,
      'users': o.lanAuth == null ? <Object?>[] : [_user(o.lanAuth!)],
    });
  }
  // Системный прокси на ПК: без пароля, иначе браузеры спрашивали бы его при
  // каждом запуске. Только 127.0.0.1 и без UDP.
  if (o.desktop == 'proxy' && o.sysProxyPort != null) {
    listeners.add({
      'name': 'fixerror-system',
      'type': 'mixed',
      'listen': '127.0.0.1',
      'port': o.sysProxyPort,
      'udp': false,
    });
  }
  if (listeners.isNotEmpty) cfg['listeners'] = listeners;
  if (o.mode != null) cfg['mode'] = o.mode;
  if (o.ipv6 != null) cfg['ipv6'] = o.ipv6;
  if (o.geoAutoUpdate != null) {
    cfg['geo-auto-update'] = o.geoAutoUpdate;
    cfg['geo-update-interval'] = o.geoUpdateHours;
  }
  if (o.sniffer != null) {
    final sn = cfg['sniffer'] is Map ? Map<String, Object?>.from(cfg['sniffer'] as Map) : <String, Object?>{};
    sn['enable'] = o.sniffer;
    if (o.sniffer! && !sn.containsKey('sniff')) {
      sn['sniff'] = {
        'HTTP': {
          'ports': [80, '8080-8880'],
          'override-destination': true,
        },
        'TLS': {
          'ports': [443, 8443],
        },
        'QUIC': {
          'ports': [443, 8443],
        },
      };
    }
    cfg['sniffer'] = sn;
  }
  // Управление ядром — только через unix-сокет в папке приложения: порт на
  // 127.0.0.1 (как 9090/19090 у Clash) видят сканеры VPN в других приложениях.
  cfg.remove('external-controller');
  cfg['external-controller-unix'] = controllerSocket;
  cfg['secret'] = secret;
  // Браузер на телефоне не должен обращаться к управлению ядром (по умолчанию
  // ядро разрешает любые сайты). Сам интерфейс заголовок Origin не шлёт.
  cfg['external-controller-cors'] = {
    'allow-origins': ['https://fixerror.invalid'],
    'allow-private-network': false,
  };
  cfg['find-process-mode'] = 'off';
  // При debug ядро открывает /debug (pprof) на порту управления без секрета
  // и пишет в журнал каждый посещённый адрес.
  if (cfg['log-level'] == 'debug') cfg['log-level'] = 'info';
  // Пока приложение обкатываем: в журнале видны и ошибки соединений с серверами.
  if (cfg['log-level'] == 'error' || cfg['log-level'] == 'silent') cfg['log-level'] = 'warning';
  cfg['profile'] = {'store-selected': true, 'store-fake-ip': true};

  if (o.desktop == 'proxy') {
    cfg.remove('tun');
  } else if (o.desktop != null) {
    // ПК: адаптер wintun создаёт само ядро, оно же ставит маршруты и выбирает
    // сетевую карту для своих соединений. strict-route закрывает утечку DNS
    // мимо TUN (Windows шлёт запросы во все сети сразу).
    cfg['tun'] = {
      'enable': true,
      'device': 'FixError',
      'stack': o.stack ?? 'mixed',
      'mtu': 9000,
      'auto-route': true,
      'auto-detect-interface': true,
      'strict-route': true,
      'dns-hijack': ['any:53'],
      // Адрес адаптера ядро берёт из dns.fake-ip-range (inet4-address оно не
      // читает), поэтому своих адресов здесь не задаём.
    };
  } else {
    cfg['tun'] = {
      'enable': true,
      'stack': o.stack ?? 'gvisor',
      'file-descriptor': 3,
      'mtu': 9000,
      'auto-route': false,
      'auto-detect-interface': false,
      'dns-hijack': ['any:53'],
      // Те же адреса, что у интерфейса: без них стеки system и mixed не пропускают трафик.
      if (o.tunV4 != null) 'inet4-address': ['${o.tunV4}/30'],
      if (o.tunV6 != null) 'inet6-address': ['${o.tunV6}/126'],
    };
  }

  final dns = cfg['dns'] is Map ? Map<String, Object?>.from(cfg['dns'] as Map) : <String, Object?>{};
  dns['enable'] = true;
  dns.remove('listen');
  dns.putIfAbsent('enhanced-mode', () => 'fake-ip');
  dns.putIfAbsent('fake-ip-range', () => '198.18.0.1/16');
  dns.putIfAbsent('nameserver', () => ['https://1.1.1.1/dns-query', 'https://8.8.8.8/dns-query']);
  if (o.dns != null) dns['nameserver'] = o.dns;
  if (o.ipv6 != null) dns['ipv6'] = o.ipv6;
  cfg['dns'] = dns;

  return const JsonEncoder.withIndent('  ').convert(cfg);
}

/// Конфиг ядра для пинга без VPN (из готового [buildCoreConfig]): без TUN,
/// своих прокси-портов и правил, свой порт управления. Серверы, группы и
/// DNS провайдера остаются, поэтому замер тот же, что и при включённом VPN.
String probeCoreConfig(String built, String controllerSocket) {
  final cfg = Map<String, Object?>.from(jsonDecode(built) as Map);
  for (final k in [
    'tun',
    'listeners',
    'rule-providers',
    'sub-rules',
    'sniffer',
    'skip-auth-prefixes',
    'geo-auto-update',
  ]) {
    cfg.remove(k);
  }
  cfg['rules'] = ['MATCH,DIRECT'];
  cfg['external-controller-unix'] = controllerSocket;
  cfg['profile'] = {'store-selected': false, 'store-fake-ip': false};
  final dns = cfg['dns'] is Map ? Map<String, Object?>.from(cfg['dns'] as Map) : <String, Object?>{};
  dns['enable'] = true;
  dns['enhanced-mode'] = 'redir-host';
  for (final k in ['fake-ip-range', 'fake-ip-filter', 'fake-ip-filter-mode', 'fallback-filter']) {
    dns.remove(k);
  }
  // Правила DNS со ссылками на наборы правил и базы геоданных: их в этом ядре нет.
  final policy = dns['nameserver-policy'];
  if (policy is Map) {
    final kept = {
      for (final e in policy.entries)
        if (!RegExp(r'rule-set:|geosite:|geoip:', caseSensitive: false).hasMatch('${e.key}')) e.key: e.value,
    };
    if (kept.isEmpty) {
      dns.remove('nameserver-policy');
    } else {
      dns['nameserver-policy'] = kept;
    }
  }
  cfg['dns'] = dns;
  return const JsonEncoder.withIndent('  ').convert(cfg);
}

Map<String, String> _user(String auth) {
  final i = auth.indexOf(':');
  return i < 0
      ? {'username': auth, 'password': ''}
      : {'username': auth.substring(0, i), 'password': auth.substring(i + 1)};
}

String? _firstGroup(Map<String, Object?> cfg) {
  final g = cfg['proxy-groups'];
  if (g is! List) return null;
  for (final e in g) {
    if (e is Map && e['name'] is String && e['hidden'] != true) return e['name'] as String;
  }
  return null;
}

Object? _plain(Object? v) {
  if (v is YamlMap) return {for (final e in v.entries) e.key.toString(): _plain(e.value)};
  if (v is YamlList) return [for (final e in v) _plain(e)];
  return v;
}
