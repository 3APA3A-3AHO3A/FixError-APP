import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

/// Связь с платформенной частью: VPN и процесс ядра.
class CoreChannel {
  static const _ch = MethodChannel('fixerror/core');

  static Future<({String home, String log})> paths() async {
    final m = await _ch.invokeMapMethod<String, String>('paths');
    return (home: m!['home']!, log: m['log']!);
  }

  static Future<bool> prepare() async => await _ch.invokeMethod<bool>('prepare') ?? false;
  static Future<void> start() => _ch.invokeMethod('start');
  static Future<void> stop() => _ch.invokeMethod('stop');

  static Future<({String state, int pid, DateTime? since})> status() async {
    final m = await _ch.invokeMapMethod<String, Object?>('status');
    final since = (m?['since'] as num?)?.toInt() ?? 0;
    return (
      state: m?['state'] as String? ?? 'stopped',
      pid: m?['pid'] as int? ?? 0,
      since: since > 0 ? DateTime.fromMillisecondsSinceEpoch(since) : null,
    );
  }
}

/// Постоянные данные приложения в его папке: HWID и секрет управления ядром.
class LocalState {
  LocalState(this.home);
  final String home;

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
  String get hwid => _read('hwid', () => _hex(16));
  String get secret => _read('secret', () => _hex(24));
  String? get subscriptionUrl {
    final f = File('$home/subscription-url');
    return f.existsSync() ? f.readAsStringSync().trim() : null;
  }

  set subscriptionUrl(String? v) => File('$home/subscription-url').writeAsStringSync(v ?? '');

  /// Последние сведения о подписке (название, трафик, срок), чтобы показывать
  /// их и после перезапуска приложения.
  Map<String, Object?>? get subscriptionInfo {
    final f = File('$home/subscription-info.json');
    if (!f.existsSync()) return null;
    try {
      return Map<String, Object?>.from(jsonDecode(f.readAsStringSync()) as Map);
    } on FormatException {
      return null;
    }
  }

  set subscriptionInfo(Map<String, Object?>? v) =>
      File('$home/subscription-info.json').writeAsStringSync(jsonEncode(v));
}

/// REST API ядра (external-controller) на 127.0.0.1.
class CoreApi {
  CoreApi(this.port, this.secret);
  final int port;
  final String secret;

  Uri _u(String path) => Uri.parse('http://127.0.0.1:$port$path');
  Map<String, String> get _h => {'Authorization': 'Bearer $secret'};

  Future<String?> version() async {
    try {
      final r = await http.get(_u('/version'), headers: _h).timeout(const Duration(seconds: 2));
      return r.statusCode == 200 ? (jsonDecode(r.body) as Map)['version'] as String? : null;
    } on Exception {
      return null;
    }
  }

  /// Все прокси и группы ядра.
  Future<Map<String, ProxyNode>> proxies() async {
    final r = await http.get(_u('/proxies'), headers: _h).timeout(const Duration(seconds: 3));
    final m = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['proxies'] as Map;
    return {for (final e in m.entries) e.key as String: ProxyNode.fromJson(e.key as String, e.value as Map)};
  }

  /// Проверка задержки всех вариантов группы: имя → мс.
  Future<Map<String, int>> groupDelay(String group) async {
    final r = await http
        .get(
            _u('/group/${Uri.encodeComponent(group)}/delay'
                '?url=${Uri.encodeQueryComponent(_testUrl)}&timeout=5000'),
            headers: _h)
        .timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) return const {};
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return {for (final e in m.entries) e.key as String: (e.value as num).toInt()};
  }

  /// Скорость: поток {up, down} байт в секунду раз в секунду.
  Stream<({int up, int down})> traffic() async* {
    final c = http.Client();
    try {
      final req = http.Request('GET', _u('/traffic'))..headers.addAll(_h);
      final res = await c.send(req);
      await for (final line in res.stream.transform(utf8.decoder).transform(const LineSplitter())) {
        if (line.trim().isEmpty) continue;
        final m = jsonDecode(line) as Map;
        yield (up: (m['up'] as num).toInt(), down: (m['down'] as num).toInt());
      }
    } finally {
      c.close();
    }
  }

  Future<void> select(String group, String proxy) async {
    await http.put(_u('/proxies/${Uri.encodeComponent(group)}'),
        headers: {..._h, 'Content-Type': 'application/json'}, body: jsonEncode({'name': proxy}));
  }

  Future<int?> delay(String proxy) async {
    final r = await http
        .get(
            _u('/proxies/${Uri.encodeComponent(proxy)}/delay'
                '?url=${Uri.encodeQueryComponent(_testUrl)}&timeout=5000'),
            headers: _h)
        .timeout(const Duration(seconds: 7));
    return r.statusCode == 200 ? (jsonDecode(r.body) as Map)['delay'] as int? : null;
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
