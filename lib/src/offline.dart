import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'core.dart';

/// Серверы и группы из сохранённого конфига подписки, когда ядро не
/// запущено: можно заранее посмотреть и выбрать сервер.
class OfflineConfig {
  OfflineConfig._(this.proxies, this.endpoints);

  /// Как ответ ядра на /proxies: имя → узел или группа.
  final Map<String, ProxyNode> proxies;

  /// Адрес сервера для проверки пинга без VPN: имя → (host, port).
  final Map<String, ({String host, int port})> endpoints;

  static const _types = {
    'select': 'Selector',
    'url-test': 'URLTest',
    'fallback': 'Fallback',
    'load-balance': 'LoadBalance',
    'relay': 'Relay',
  };

  /// [selected] — выбор человека: группа → вариант.
  /// [last] — что автоматические группы (url-test, fallback) выбрали при последнем подключении.
  static OfflineConfig parse(
    String text, {
    Map<String, String> selected = const {},
    Map<String, String> last = const {},
  }) {
    final doc = loadYaml(text);
    if (doc is! Map) return OfflineConfig._(const {}, const {});
    final proxies = <String, ProxyNode>{};
    final endpoints = <String, ({String host, int port})>{};
    final names = <String>[];
    for (final p in (doc['proxies'] as List? ?? const [])) {
      if (p is! Map || p['name'] is! String) continue;
      final name = p['name'] as String;
      names.add(name);
      proxies[name] = ProxyNode(name: name, type: _proxyType('${p['type'] ?? ''}'));
      final host = p['server'];
      final port = int.tryParse('${p['port'] ?? ''}');
      if (host is String && host.isNotEmpty && port != null) endpoints[name] = (host: host, port: port);
    }
    final order = <String>[];
    final groups = (doc['proxy-groups'] as List? ?? const []).whereType<Map>().toList();
    final groupNames = {for (final g in groups) '${g['name']}'};
    for (final g in groups) {
      final name = g['name'];
      if (name is! String) continue;
      order.add(name);
      var all = <String>[for (final m in (g['proxies'] as List? ?? const [])) '$m'];
      if (g['include-all'] == true || g['include-all-proxies'] == true) {
        all = [...all, ...names.where((n) => !all.contains(n))];
      }
      // Как в ядре: filter и exclude-filter — несколько выражений через «`»,
      // группы и DIRECT/REJECT они не трогают. Панель Remnawave вставляет в группу
      // все хосты, а лишние отсекает exclude-filter (страны в шаблонах).
      final keep = _patterns(g['filter']);
      final drop = _patterns(g['exclude-filter']);
      if (keep.isNotEmpty || drop.isNotEmpty) {
        all = [
          for (final m in all)
            if (groupNames.contains(m) ||
                _builtin(m) ||
                ((keep.isEmpty || keep.any((r) => r.hasMatch(m))) && !drop.any((r) => r.hasMatch(m))))
              m,
        ];
      }
      for (final m in all) {
        if (_builtin(m)) proxies.putIfAbsent(m, () => ProxyNode(name: m, type: m == 'DIRECT' ? 'Direct' : 'Reject'));
      }
      final pick = [selected[name], last[name]].firstWhere((n) => n != null && all.contains(n), orElse: () => null);
      proxies[name] = ProxyNode(
        name: name,
        type: _types['${g['type']}'] ?? '${g['type']}',
        all: all,
        now: pick ?? (all.isEmpty ? null : all.first),
        hidden: g['hidden'] == true,
        icon: g['icon'] is String ? g['icon'] as String : null,
      );
    }
    proxies['GLOBAL'] = ProxyNode(name: 'GLOBAL', type: 'Selector', all: order, hidden: true);
    return OfflineConfig._(proxies, endpoints);
  }

  static List<RegExp> _patterns(Object? v) {
    if (v is! String || v.isEmpty) return const [];
    final out = <RegExp>[];
    for (final p in v.split('`')) {
      if (p.isEmpty) continue;
      try {
        out.add(RegExp(p));
      } on FormatException {
        // выражение, которое Dart не понимает, просто не применяем
      }
    }
    return out;
  }

  static bool _builtin(String n) => n == 'DIRECT' || n == 'REJECT' || n == 'REJECT-DROP' || n == 'PASS';

  static String _proxyType(String t) => switch (t) {
    'vless' => 'Vless',
    'vmess' => 'Vmess',
    'trojan' => 'Trojan',
    'ss' => 'Shadowsocks',
    'hysteria2' => 'Hysteria2',
    'hysteria' => 'Hysteria',
    'tuic' => 'Tuic',
    'wireguard' => 'WireGuard',
    'anytls' => 'AnyTLS',
    'direct' => 'Direct',
    _ => t,
  };

  /// Время TCP-соединения с сервером, мс; null — недоступен.
  static Future<int?> tcpPing(String host, int port, {Duration timeout = const Duration(seconds: 4)}) async {
    final sw = Stopwatch()..start();
    try {
      final s = await Socket.connect(host, port, timeout: timeout);
      final ms = sw.elapsedMilliseconds;
      s.destroy();
      return ms < 1 ? 1 : ms;
    } on Object {
      return null;
    }
  }
}

/// Выбор серверов по подпискам: `profiles/<id>.selected.json`.
class Selections {
  Selections(this.home);
  final String home;

  File _f(String id) => File('$home/profiles/$id.selected.json');

  Map<String, String> read(String id) {
    try {
      final f = _f(id);
      if (!f.existsSync()) return {};
      return Map<String, String>.from(jsonDecode(f.readAsStringSync()) as Map);
    } on Object {
      return {};
    }
  }

  void save(String id, String group, String name) {
    final m = read(id)..[group] = name;
    _f(id)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(m));
  }

  void remove(String id) {
    for (final f in [_f(id), _last(id)]) {
      if (f.existsSync()) f.deleteSync();
    }
  }

  File _last(String id) => File('$home/profiles/$id.last.json');

  /// Последний выбор автоматических групп, пока VPN был включён: после
  /// отключения на главной остаётся сервер, через который реально шёл трафик.
  Map<String, String> readLast(String id) {
    try {
      final f = _last(id);
      if (!f.existsSync()) return {};
      return Map<String, String>.from(jsonDecode(f.readAsStringSync()) as Map);
    } on Object {
      return {};
    }
  }

  void saveLast(String id, Map<String, String> m) {
    if (m.isEmpty) return;
    final f = _last(id);
    final old = readLast(id);
    if (m.entries.every((e) => old[e.key] == e.value)) return;
    f
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode({...old, ...m}));
  }
}
