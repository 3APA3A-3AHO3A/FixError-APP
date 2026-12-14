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

  static Future<({String state, int pid})> status() async {
    final m = await _ch.invokeMapMethod<String, Object?>('status');
    return (state: m?['state'] as String? ?? 'stopped', pid: m?['pid'] as int? ?? 0);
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

  /// Группы выбора: имя → (текущий, варианты).
  Future<List<({String name, String now, List<String> all})>> selectors() async {
    final r = await http.get(_u('/proxies'), headers: _h).timeout(const Duration(seconds: 3));
    final proxies = (jsonDecode(utf8.decode(r.bodyBytes)) as Map)['proxies'] as Map;
    return [
      for (final e in proxies.entries)
        if ((e.value as Map)['type'] == 'Selector')
          (
            name: e.key as String,
            now: (e.value as Map)['now'] as String? ?? '',
            all: List<String>.from((e.value as Map)['all'] as List? ?? const []),
          ),
    ];
  }

  Future<void> select(String group, String proxy) async {
    await http.put(_u('/proxies/${Uri.encodeComponent(group)}'),
        headers: {..._h, 'Content-Type': 'application/json'}, body: jsonEncode({'name': proxy}));
  }

  Future<int?> delay(String proxy) async {
    final r = await http
        .get(
            _u('/proxies/${Uri.encodeComponent(proxy)}/delay'
                '?url=${Uri.encodeQueryComponent('https://www.gstatic.com/generate_204')}&timeout=5000'),
            headers: _h)
        .timeout(const Duration(seconds: 7));
    return r.statusCode == 200 ? (jsonDecode(r.body) as Map)['delay'] as int? : null;
  }
}
