import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'desktop.dart';

/// Связь с платформенной частью: VPN и процесс ядра.
/// На Android это VpnService (Kotlin), на Windows ядро запускает [DesktopCore].
class CoreChannel {
  static const _ch = MethodChannel('fixerror/core');
  static bool get _win => Platform.isWindows;

  static Future<({String home, String log, String? device})> paths() async {
    if (_win) return DesktopCore.paths();
    final m = await _ch.invokeMapMethod<String, String>('paths');
    final d = m!['device'];
    return (home: m['home']!, log: m['log']!, device: d == null || d.isEmpty ? null : d);
  }

  static Future<bool> prepare() async =>
      _win ? DesktopCore.prepare() : await _ch.invokeMethod<bool>('prepare') ?? false;
  static Future<void> start() => _win ? DesktopCore.start() : _ch.invokeMethod('start');
  static Future<void> stop() => _win ? DesktopCore.stop() : _ch.invokeMethod('stop');

  /// Ядро для пинга без VPN: pid или 0, если не запустилось.
  static Future<int> probeStart(String home, String config) async => _win
      ? DesktopCore.probeStart(home, config)
      : await _ch.invokeMethod<int>('probeStart', {'home': home, 'config': config}) ?? 0;
  static Future<void> probeStop() => _win ? DesktopCore.probeStop() : _ch.invokeMethod('probeStop');

  /// Ссылка, с которой открыли приложение (fixerror://, clash://), один раз.
  static Future<String?> takeLink() => _win ? DesktopCore.takeLink() : _ch.invokeMethod<String>('takeLink');

  /// Ссылки, пришедшие, пока приложение открыто, и итог установки обновления.
  static void onEvents({
    required void Function(String link) link,
    required void Function(String status, String message) install,
  }) {
    if (_win) return DesktopCore.onLink(link);
    _ch.setMethodCallHandler((call) async {
      final a = call.arguments;
      if (call.method == 'link' && a is String) link(a);
      if (call.method == 'install' && a is Map) install('${a['status']}', '${a['message'] ?? ''}');
    });
  }

  /// Архитектуры устройства, от предпочтительной.
  static Future<List<String>> abis() async =>
      _win ? const ['windows-x64'] : await _ch.invokeListMethod<String>('abis') ?? const [];

  /// Сверить SHA256 и передать APK системному установщику.
  /// ok — установщик открыт; permission — нужно разрешить установку из FixError;
  /// hash — файл не совпал с релизом; иначе текст ошибки.
  /// На Windows — установщик .exe, тихая установка поверх.
  static Future<String> installApk(String path, String sha256) async => _win
      ? DesktopCore.installUpdate(path, sha256)
      : await _ch.invokeMethod<String>('installApk', {'path': path, 'sha256': sha256}) ?? 'error';

  /// Приложения из лаунчера для раздельного туннелирования.
  static Future<List<AppEntry>> apps() async {
    if (_win) return const [];
    final l = await _ch.invokeListMethod<Map<Object?, Object?>>('apps') ?? const [];
    return [for (final m in l) AppEntry(m['package'] as String, m['label'] as String? ?? '', m['system'] == true)];
  }

  static Future<Uint8List?> appIcon(String package) => _ch.invokeMethod<Uint8List>('appIcon', package);

  static Future<({String state, int pid, DateTime? since})> status() async {
    if (_win) return DesktopCore.status();
    final m = await _ch.invokeMapMethod<String, Object?>('status');
    // Служба отдаёт, сколько VPN уже работает (по монотонным часам), а не время
    // начала: иначе перевод часов на телефоне уводил таймер в минус или в ноль.
    final up = (m?['uptime'] as num?)?.toInt() ?? 0;
    return (
      state: m?['state'] as String? ?? 'stopped',
      pid: m?['pid'] as int? ?? 0,
      since: up > 0 ? DateTime.now().subtract(Duration(milliseconds: up)) : null,
    );
  }
}

class StoredProfile {
  const StoredProfile(this.id, this.url, this.info);
  final String id;
  final String url;
  final Map<String, Object?>? info;
}

class AppEntry {
  const AppEntry(this.package, this.label, this.system);
  final String package;
  final String label;
  final bool system;
}

/// Раздельное туннелирование: off — всё через VPN, exclude — кроме выбранных,
/// only — только выбранные.
class SplitTunnel {
  const SplitTunnel(this.mode, this.apps);
  final String mode;
  final Set<String> apps;
  Map<String, Object?> toJson() => {'mode': mode, 'apps': apps.toList()..sort()};
}

/// Постоянные данные приложения в его папке: HWID и секрет управления ядром.
class LocalState {
  LocalState(this.home, {this.deviceId});
  final String home;

  /// Постоянный id устройства от системы (хэш ANDROID_ID); null — нет.
  final String? deviceId;

  String _read(String name, String Function() create) {
    final f = File('$home/$name');
    if (f.existsSync()) {
      final v = f.readAsStringSync().trim();
      if (v.isNotEmpty) return v;
    }
    final v = create();
    f.writeAsStringSync(v);
    return v;
  }

  static String _hex(int bytes) {
    final r = Random.secure();
    return List.generate(bytes, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  /// Идентификатор устройства для лимита устройств у провайдера (x-hwid).
  /// Уже выданный сохраняется (провайдер его знает); новый берётся из системного
  /// id устройства, чтобы переустановка приложения не занимала новое место в лимите.
  String get hwid => _read('hwid', () => deviceId ?? _hex(16));
  String get secret => _read('secret', () => _hex(24));

  /// Адреса TUN «v4 dns v6» (файл tun-net, его же читает служба VPN): свои на
  /// установку. Ядру их нужно передать в конфиге, иначе стеки system и mixed
  /// берут адрес из fake-ip-range, не совпадающий с интерфейсом, и трафик не идёт.
  ({String v4, String v6}) get tunNet {
    final p = _read('tun-net', () {
      final r = Random.secure();
      final a = 16 + r.nextInt(16), b = r.nextInt(256), c = r.nextInt(64) * 4;
      String h() => r.nextInt(0x10000).toRadixString(16).padLeft(4, '0');
      final pre = r.nextInt(256).toRadixString(16).padLeft(2, '0');
      return '172.$a.$b.${c + 1} 172.$a.$b.${c + 2} fd$pre:${h()}:${h()}:${h()}::1';
    }).split(' ');
    return (v4: p[0], v6: p.length > 2 ? p[2] : 'fdfe:dcba:9876::1');
  }

  /// Пароль служебного прокси приложения (внешний IP): отдельный от секрета
  /// управления ядром, чтобы утечка одного не открывала другое.
  String get proxyAuth => _read('proxy-auth', () => 'fx:${_hex(16)}');

  /// Порт служебного прокси приложения: случайный на установку, а не общий
  /// для всех известный (такие порты сканеры VPN проверяют первыми).
  int get proxyPort => int.tryParse(_read('proxy-port', () => '${20000 + Random.secure().nextInt(40000)}')) ?? 17891;

  /// Порт системного прокси на Windows (режим «Системный прокси»).
  int get sysProxyPort =>
      int.tryParse(_read('sys-proxy-port', () => '${20000 + Random.secure().nextInt(40000)}')) ?? 7890;

  /// Логин и пароль прокси для локальной сети (видны в настройках).
  String get lanAuth => _read('lan-auth', () => 'fixerror:${_hex(6)}');

  /// Сокет управления ядром в папке приложения: другим приложениям он
  /// недоступен, и на 127.0.0.1 нет порта, по которому видно ядро.
  String get apiSocket => '$home/$apiSocketName';
  // ───────── Профили (подписки) ─────────
  // profiles.json: {"active": id, "items": [{"id", "url", "info"}]}.
  // Сведения о подписке (название, трафик, срок) хранятся, чтобы показывать
  // их и без сети.

  File get _profilesFile => File('$home/profiles.json');

  Map<String, Object?> _loadProfiles() {
    try {
      if (_profilesFile.existsSync()) {
        return Map<String, Object?>.from(jsonDecode(_profilesFile.readAsStringSync()) as Map);
      }
    } on Exception {
      // испорчен — начнём заново ниже
    }
    // Переход со старой версии: одна подписка в subscription-url.
    final old = File('$home/subscription-url');
    final url = old.existsSync() ? old.readAsStringSync().trim() : '';
    if (url.isEmpty) return {'active': null, 'items': <Object?>[]};
    Object? info;
    try {
      info = jsonDecode(File('$home/subscription-info.json').readAsStringSync());
    } on Exception {
      info = null;
    }
    final id = _hex(4);
    final m = {
      'active': id,
      'items': [
        {'id': id, 'url': url, 'info': info},
      ],
    };
    _profilesFile.writeAsStringSync(jsonEncode(m));
    return m;
  }

  void _saveProfiles(Map<String, Object?> m) => _profilesFile.writeAsStringSync(jsonEncode(m));

  List<StoredProfile> get profiles => [
    for (final e in (_loadProfiles()['items'] as List? ?? const []))
      StoredProfile(
        (e as Map)['id'] as String,
        e['url'] as String,
        e['info'] is Map ? Map<String, Object?>.from(e['info'] as Map) : null,
      ),
  ];

  String? get activeId {
    final m = _loadProfiles();
    final id = m['active'] as String?;
    final items = (m['items'] as List? ?? const []).cast<Map>();
    if (items.any((e) => e['id'] == id)) return id;
    return items.isEmpty ? null : items.first['id'] as String;
  }

  set activeId(String? id) => _saveProfiles({..._loadProfiles(), 'active': id});

  StoredProfile? get active {
    final id = activeId;
    for (final p in profiles) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Добавить подписку (или найти такую же) и вернуть её id.
  String addProfile(String url) {
    final m = _loadProfiles();
    final items = [...(m['items'] as List? ?? const [])];
    for (final e in items) {
      if ((e as Map)['url'] == url) return e['id'] as String;
    }
    final id = _hex(4);
    items.add({'id': id, 'url': url, 'info': null});
    _saveProfiles({...m, 'items': items});
    return id;
  }

  void _updateProfile(String id, Map<String, Object?> Function(Map<String, Object?>) f) {
    final m = _loadProfiles();
    final items = [
      for (final e in (m['items'] as List? ?? const [])) (e as Map)['id'] == id ? f(Map<String, Object?>.from(e)) : e,
    ];
    _saveProfiles({...m, 'items': items});
  }

  void setProfileUrl(String id, String url) => _updateProfile(id, (e) => {...e, 'url': url});
  void setProfileInfo(String id, Map<String, Object?> info) => _updateProfile(id, (e) => {...e, 'info': info});

  void removeProfile(String id) {
    final m = _loadProfiles();
    final items = [
      for (final e in (m['items'] as List? ?? const []))
        if ((e as Map)['id'] != id) e,
    ];
    final active = m['active'] == id ? (items.isEmpty ? null : items.first['id']) : m['active'];
    _saveProfiles({'active': active, 'items': items});
    final f = File(profileConfig(id));
    if (f.existsSync()) f.deleteSync();
  }

  /// Последний полученный конфиг подписки.
  String profileConfig(String id) {
    Directory('$home/profiles').createSync(recursive: true);
    return '$home/profiles/$id.yaml';
  }

  String? get subscriptionUrl => active?.url;
  Map<String, Object?>? get subscriptionInfo => active?.info;

  SplitTunnel? _readSplit(String name) {
    try {
      final f = File('$home/$name');
      if (!f.existsSync()) return null;
      final j = jsonDecode(f.readAsStringSync()) as Map;
      return SplitTunnel(j['mode'] as String? ?? 'off', {
        for (final a in (j['apps'] as List? ?? const [])) a as String,
      });
    } on Exception {
      return null;
    }
  }

  /// Выбор пользователя (null — не менял, действует настройка провайдера).
  SplitTunnel? get userSplit => _readSplit('split-user.json');
  set userSplit(SplitTunnel? v) {
    final f = File('$home/split-user.json');
    if (v == null) {
      if (f.existsSync()) f.deleteSync();
    } else {
      f.writeAsStringSync(jsonEncode(v.toJson()));
    }
  }

  /// Действующее разделение: этот файл читает VPN-служба при подключении.
  set effectiveSplit(SplitTunnel v) => File('$home/split.json').writeAsStringSync(jsonEncode(v.toJson()));

  /// Прочие настройки пользователя: autoConnect, updateHours.
  Map<String, Object?> get prefs {
    try {
      return Map<String, Object?>.from(jsonDecode(File('$home/prefs.json').readAsStringSync()) as Map);
    } on Exception {
      return {};
    }
  }

  set prefs(Map<String, Object?> v) => File('$home/prefs.json').writeAsStringSync(jsonEncode(v));
}

/// Имя unix-сокета управления ядром (в папке ядра, путь задаёт `-d`).
const apiSocketName = 'api.sock';

/// REST API ядра (external-controller-unix): unix-сокет в папке приложения,
/// а не порт на 127.0.0.1, который видят и сканируют другие приложения.
/// Секрет ядро на сокете не проверяет: доступ закрыт правами папки
/// (личная папка приложения, на Android ещё и SELinux).
class CoreApi {
  CoreApi(this.socket, this.secret, {String? testUrl, this.timeoutMs = 5000}) : testUrl = testUrl ?? _testUrl;

  /// Путь к unix-сокету ядра.
  final String socket;
  final String secret;

  /// Тайм-аут проверки задержки, мс.
  final int timeoutMs;

  /// Адрес проверки задержки (провайдер может задать свой).
  final String testUrl;

  Uri _u(String path) => Uri.parse('http://core$path');
  Map<String, String> get _h => {'Authorization': 'Bearer $secret'};

  /// HTTP-клиент, который соединяется с сокетом ядра вместо адреса из URL.
  http.Client _client() {
    // На Windows путь к сокету — только с обратными косыми.
    final path = Platform.isWindows ? socket.replaceAll('/', r'\') : socket;
    final addr = InternetAddress(path, type: InternetAddressType.unix);
    final c = HttpClient()
      ..connectionFactory = ((uri, proxyHost, proxyPort) => Socket.startConnect(addr, 0))
      ..findProxy = ((_) => 'DIRECT');
    return IOClient(c);
  }

  Future<http.Response> _get(Uri u, {Map<String, String>? headers}) => _with((c) => c.get(u, headers: headers));
  Future<http.Response> _put(Uri u, {Map<String, String>? headers, Object? body}) =>
      _with((c) => c.put(u, headers: headers, body: body));
  Future<http.Response> _patch(Uri u, {Map<String, String>? headers, Object? body}) =>
      _with((c) => c.patch(u, headers: headers, body: body));
  Future<http.Response> _post(Uri u, {Map<String, String>? headers, Object? body}) =>
      _with((c) => c.post(u, headers: headers, body: body));
  Future<http.Response> _delete(Uri u, {Map<String, String>? headers}) => _with((c) => c.delete(u, headers: headers));

  Future<T> _with<T>(Future<T> Function(http.Client c) f) async {
    final c = _client();
    try {
      return await f(c);
    } finally {
      c.close();
    }
  }

  Future<String?> version() async {
    try {
      final r = await _get(_u('/version'), headers: _h).timeout(const Duration(seconds: 2));
      return r.statusCode == 200 ? (jsonDecode(r.body) as Map)['version'] as String? : null;
    } on Exception {
      return null;
    }
  }

  /// Все прокси и группы ядра.
  Future<Map<String, ProxyNode>> proxies() async {
    final r = await _get(_u('/proxies'), headers: _h).timeout(const Duration(seconds: 3));
    final m = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['proxies'] as Map;
    return {for (final e in m.entries) e.key as String: ProxyNode.fromJson(e.key as String, e.value as Map)};
  }

  /// Скорость: поток {up, down} байт в секунду раз в секунду.
  Stream<({int up, int down})> traffic() async* {
    final c = _client();
    try {
      final req = http.Request('GET', _u('/traffic'))..headers.addAll(_h);
      final res = await c.send(req);
      await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.trim().isEmpty) continue;
        final m = jsonDecode(line) as Map;
        yield (up: (m['up'] as num).toInt(), down: (m['down'] as num).toInt());
      }
    } on Object {
      // ядро остановилось и оборвало поток — это нормальный конец, не ошибка
    } finally {
      c.close();
    }
  }

  Future<void> select(String group, String proxy) async {
    await _put(
      _u('/proxies/${Uri.encodeComponent(group)}'),
      headers: {..._h, 'Content-Type': 'application/json'},
      body: jsonEncode({'name': proxy}),
    );
  }

  /// Перечитать конфиг с диска без разрыва VPN.
  Future<bool> reload(String path) async {
    final r = await _put(
      _u('/configs?force=true'),
      headers: {..._h, 'Content-Type': 'application/json'},
      body: jsonEncode({'path': path}),
    ).timeout(const Duration(seconds: 15));
    return r.statusCode == 204 || r.statusCode == 200;
  }

  /// Изменить настройки ядра на ходу (mode, ipv6 …), без перезапуска.
  Future<bool> patchConfigs(Map<String, Object?> body) async {
    final r = await _patch(
      _u('/configs'),
      headers: {..._h, 'Content-Type': 'application/json'},
      body: jsonEncode(body),
    ).timeout(const Duration(seconds: 5));
    return r.statusCode == 204 || r.statusCode == 200;
  }

  /// Скачать geo-файлы заново (адреса — из конфига).
  Future<bool> updateGeo() async {
    final r = await _post(
      _u('/configs/geo'),
      headers: {..._h, 'Content-Type': 'application/json'},
      body: '{}',
    ).timeout(const Duration(seconds: 120));
    return r.statusCode == 204 || r.statusCode == 200;
  }

  /// Активные соединения.
  Future<List<Conn>> connections() async => (await snapshot()).conns;

  /// Активные соединения и счётчики ядра с его запуска.
  Future<({List<Conn> conns, int down, int up})> snapshot() async {
    final r = await _get(_u('/connections'), headers: _h).timeout(const Duration(seconds: 3));
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return (
      conns: [for (final c in (m['connections'] as List? ?? const [])) Conn.fromJson(c as Map)],
      down: (m['downloadTotal'] as num?)?.toInt() ?? 0,
      up: (m['uploadTotal'] as num?)?.toInt() ?? 0,
    );
  }

  /// Адреса IPv4 домена по DNS ядра (тот же ответ, что получит соединение).
  Future<List<String>> resolve(String name) async {
    final r = await _get(
      _u('/dns/query?name=${Uri.encodeQueryComponent(name)}&type=A'),
      headers: _h,
    ).timeout(const Duration(seconds: 6));
    if (r.statusCode != 200) return const [];
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return [
      for (final a in (m['Answer'] as List? ?? const []))
        if (a is Map && a['type'] == 1 && a['data'] is String) a['data'] as String,
    ];
  }

  /// Куда пошло бы соединение с адресом: правило и цепочка (правка ядра 0002).
  /// null — ядро без этой правки или ошибка.
  Future<RuleMatch?> matchRule(String host, {int port = 443}) async {
    final r = await _get(
      _u('/rules/match?host=${Uri.encodeQueryComponent(host)}&port=$port'),
      headers: _h,
    ).timeout(const Duration(seconds: 8));
    if (r.statusCode != 200) return null;
    final m = jsonDecode(utf8.decode(r.bodyBytes));
    return m is Map && m['proxy'] is String ? RuleMatch.fromJson(m) : null;
  }

  /// Правила конфига по порядку.
  Future<List<CoreRule>> rules() async {
    final r = await _get(_u('/rules'), headers: _h).timeout(const Duration(seconds: 5));
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return [for (final x in (m['rules'] as List? ?? const [])) CoreRule.fromJson(x as Map)];
  }

  /// Наборы правил (rule-providers).
  Future<List<RuleSet>> ruleSets() async {
    final r = await _get(_u('/providers/rules'), headers: _h).timeout(const Duration(seconds: 5));
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    final p = (m['providers'] as Map?) ?? const {};
    return [for (final v in p.values) RuleSet.fromJson(v as Map)]..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<bool> updateRuleSet(String name) async {
    final r = await _put(
      _u('/providers/rules/${Uri.encodeComponent(name)}'),
      headers: _h,
    ).timeout(const Duration(seconds: 60));
    return r.statusCode == 204 || r.statusCode == 200;
  }

  Future<void> closeConnection(String id) => _delete(_u('/connections/${Uri.encodeComponent(id)}'), headers: _h);

  Future<void> closeAll() => _delete(_u('/connections'), headers: _h);

  Future<int?> delay(String proxy) async {
    final r = await _get(
      _u(
        '/proxies/${Uri.encodeComponent(proxy)}/delay'
        '?url=${Uri.encodeQueryComponent(testUrl)}&timeout=$timeoutMs',
      ),
      headers: _h,
    ).timeout(Duration(milliseconds: timeoutMs + 2000));
    return r.statusCode == 200 ? (jsonDecode(r.body) as Map)['delay'] as int? : null;
  }
}

/// Ответ /rules/match.
class RuleMatch {
  RuleMatch({required this.rule, required this.payload, required this.proxy, required this.chains, this.ip});
  final String rule, payload, proxy;

  /// От цели правила до конечного выхода.
  final List<String> chains;
  final String? ip;
  String get exit => chains.isEmpty ? proxy : chains.last;

  factory RuleMatch.fromJson(Map j) => RuleMatch(
    rule: '${j['rule'] ?? ''}',
    payload: '${j['payload'] ?? ''}',
    proxy: '${j['proxy'] ?? ''}',
    chains: [for (final c in (j['chains'] as List? ?? const [])) '$c'],
    ip: j['ip'] as String?,
  );
}

/// Правило из /rules.
class CoreRule {
  CoreRule({required this.index, required this.type, required this.payload, required this.proxy, this.hits = 0});
  final int index;
  final String type, payload, proxy;
  final int hits;

  factory CoreRule.fromJson(Map j) => CoreRule(
    index: (j['index'] as num?)?.toInt() ?? 0,
    type: '${j['type'] ?? ''}',
    payload: '${j['payload'] ?? ''}',
    proxy: '${j['proxy'] ?? ''}',
    hits: ((j['extra'] as Map?)?['hitCount'] as num?)?.toInt() ?? 0,
  );
}

/// Набор правил из /providers/rules.
class RuleSet {
  RuleSet({required this.name, required this.behavior, required this.count, this.updated, this.vehicle = ''});
  final String name, behavior, vehicle;
  final int count;
  final DateTime? updated;

  factory RuleSet.fromJson(Map j) => RuleSet(
    name: '${j['name'] ?? ''}',
    behavior: '${j['behavior'] ?? ''}',
    vehicle: '${j['vehicleType'] ?? ''}',
    count: (j['ruleCount'] as num?)?.toInt() ?? 0,
    updated: DateTime.tryParse('${j['updatedAt'] ?? ''}'),
  );
}

/// Соединение из /connections.
class Conn {
  Conn({
    required this.id,
    required this.host,
    required this.network,
    required this.chains,
    required this.rule,
    required this.up,
    required this.down,
    required this.start,
    this.process,
    this.ruleName = '',
    this.payload = '',
    this.domain = '',
    this.ip = '',
    this.remote = '',
    this.dnsMode = '',
  });

  /// Адрес, куда ядро реально подключилось: у прямых соединений — сам сайт
  /// (при fake-ip destinationIP ненастоящий), у соединений через VPN — сервер.
  final String remote;

  static String _bareIp(String s) {
    final i = s.lastIndexOf(':');
    return i > 0 && s.indexOf(':') == i ? s.substring(0, i) : s;
  }

  /// Правило без условия (DOMAIN-SUFFIX, GEOSITE, MATCH …) и само условие.
  final String ruleName;
  final String payload;

  /// Короткая подпись правила для чипа: условие или имя правила. У составных
  /// правил (AND/OR/NOT) вместо сырого `((RuleSet,x),(NETWORK,UDP))` — `x · UDP`.
  String get ruleLabel => ruleLabelOf(ruleName, payload);

  /// Домен (без порта) и адрес, куда он разрешился.
  final String domain;
  final String ip;
  final String dnsMode;

  /// Группа, куда отправило правило (последняя в цепочке).
  String get group => chains.isEmpty ? '' : chains.last;

  /// Куда в итоге ушло: от группы к серверу.
  List<String> get route => chains.reversed.toList();

  final String id;
  final String host;
  final String network;
  final List<String> chains;
  final String rule;
  final int up;
  final int down;
  final DateTime? start;
  final String? process;

  factory Conn.fromJson(Map j) {
    final m = (j['metadata'] as Map?) ?? const {};
    final host = (m['host'] as String?)?.isNotEmpty == true
        ? m['host'] as String
        : (m['sniffHost'] as String?)?.isNotEmpty == true
        ? m['sniffHost'] as String
        : '${m['destinationIP'] ?? ''}';
    final port = m['destinationPort'];
    final rp = (j['rulePayload'] as String?) ?? '';
    return Conn(
      id: j['id'] as String,
      host: port == null || '$port'.isEmpty ? host : '$host:$port',
      network: (m['network'] as String? ?? '').toUpperCase(),
      chains: [for (final c in (j['chains'] as List? ?? const [])) '$c'],
      rule: rp.isEmpty ? '${j['rule'] ?? ''}' : '${j['rule']} $rp',
      up: (j['upload'] as num?)?.toInt() ?? 0,
      down: (j['download'] as num?)?.toInt() ?? 0,
      start: DateTime.tryParse('${j['start'] ?? ''}'),
      process: (m['process'] as String?)?.isNotEmpty == true ? m['process'] as String : null,
      ruleName: '${j['rule'] ?? ''}',
      payload: rp,
      domain: host,
      ip: '${m['destinationIP'] ?? ''}',
      remote: _bareIp('${m['remoteDestination'] ?? ''}'),
      dnsMode: '${m['dnsMode'] ?? ''}',
    );
  }
}

const _testUrl = 'https://www.gstatic.com/generate_204';

/// Прокси или группа из /proxies.
class ProxyNode {
  ProxyNode({
    required this.name,
    required this.type,
    this.now,
    this.all = const [],
    this.hidden = false,
    this.icon,
    this.lastDelay,
  });

  final String name;
  final String type;
  final String? now;
  final List<String> all;
  final bool hidden;
  final String? icon;
  final int? lastDelay;

  bool get isGroup => all.isNotEmpty;
  bool get isSelector => type == 'Selector';

  factory ProxyNode.fromJson(String name, Map j) {
    final history = j['history'] as List? ?? const [];
    final last = history.isEmpty ? null : (history.last as Map)['delay'] as num?;
    return ProxyNode(
      name: name,
      type: j['type'] as String? ?? '',
      now: j['now'] as String?,
      all: List<String>.from(j['all'] as List? ?? const []),
      hidden: j['hidden'] as bool? ?? false,
      icon: j['icon'] as String?,
      lastDelay: last == null || last == 0 ? null : last.toInt(),
    );
  }
}

/// Группы, которые показываем человеку: выбор (Selector), не скрытые,
/// в порядке из конфига (его хранит служебная группа GLOBAL).
List<ProxyNode> visibleGroups(Map<String, ProxyNode> proxies) {
  final order = proxies['GLOBAL']?.all ?? proxies.keys.toList();
  final result = <ProxyNode>[];
  for (final name in order) {
    final p = proxies[name];
    if (p != null && p.isSelector && !p.hidden && name != 'GLOBAL') result.add(p);
  }
  return result;
}

/// Конечный сервер группы: идём по `now` вглубь вложенных групп.
List<String> resolvePath(Map<String, ProxyNode> proxies, String name) {
  final path = <String>[];
  var cur = proxies[name];
  while (cur != null && cur.now != null && cur.now!.isNotEmpty && path.length < 8) {
    path.add(cur.now!);
    cur = proxies[cur.now!];
  }
  return path;
}

/// Задержка варианта: у группы — задержка её текущего сервера.
int? delayOf(Map<String, ProxyNode> proxies, String name) {
  final p = proxies[name];
  if (p == null) return null;
  if (p.lastDelay != null) return p.lastDelay;
  final path = resolvePath(proxies, name);
  return path.isEmpty ? null : proxies[path.last]?.lastDelay;
}

/// См. [Conn.ruleLabel].
String ruleLabelOf(String rule, String payload) {
  if (payload.isEmpty) return rule;
  if (!payload.startsWith('(')) return payload;
  final parts = [for (final m in RegExp(r'\(([A-Za-z-]+),([^(),]+)\)').allMatches(payload)) m.group(2)!.trim()];
  if (parts.isEmpty) return rule;
  final r = rule.toUpperCase();
  return '${r == 'NOT' ? 'не ' : ''}${parts.join(r == 'OR' ? ' или ' : ' · ')}';
}
